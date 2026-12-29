#!/usr/bin/env python3
"""The Blood engine against the Python engine, on the same audio and the same model.

    BLOOD=blood-src/phonon/build python bench/blood.py MODEL_DIR

$BLOOD holds the two release builds `transcribe` and `replay`. Run it with the
Python that has `fermion`. Needs the LibriSpeech dummy set in the Hugging Face
cache (73 clips, 481 s).

  clips      each clip decoded alone: load time, decode time, errors, memory
  dictation  clips joined into one-minute dictations and played through the live
             decoder in simulated real time (a chunk every 100 ms, a decode takes
             as long as it took): errors, and the wait from release to text.
             "calm" has 0.8 s between sentences, "fast" 0.3 s, so nothing pauses
             long enough for a normal cut.
"""
import glob, json, os, re, statistics, subprocess, sys, tempfile, time, wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
SR, CHUNK = 16000, 1600


def words(text):
    return re.sub(r"[^a-z0-9' ]", " ", text.lower()).split()


def errors(truth, heard):
    a, b = words(truth), words(heard)
    row = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        prev, row[0] = row[0], i
        for j, y in enumerate(b, 1):
            prev, row[j] = row[j], min(row[j] + 1, row[j - 1] + 1, prev + (x != y))
    return row[-1]


def read(path):
    with wave.open(str(path)) as w:
        return np.frombuffer(w.readframes(w.getnframes()), np.int16)


def write(path, pcm):
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1), w.setsampwidth(2), w.setframerate(SR), w.writeframes(pcm.tobytes())


def clips(folder):
    import io
    import pyarrow.parquet as pq
    import soundfile as sf
    found = glob.glob(os.path.expanduser(
        "~/.cache/huggingface/hub/datasets--hf-internal-testing--librispeech_asr_dummy/**/*.parquet"), recursive=True)
    table = pq.read_table(found[0], columns=["text", "audio"]).to_pydict()
    out = []
    for i, (text, audio) in enumerate(zip(table["text"], table["audio"])):
        path = folder / f"{i:03}.wav"
        write(path, sf.read(io.BytesIO(audio["bytes"]), dtype="int16")[0])
        out.append((str(path), text))
    return out


def join(folder, name, parts, gap):
    out, pcm, text = [], [], []
    for i, (path, line) in enumerate(parts):
        pcm += [read(path), np.zeros(int(gap * SR), np.int16)]
        text.append(line)
        if sum(map(len, pcm)) >= 55 * SR or i == len(parts) - 1:
            path = folder / f"{name}{len(out)}.wav"
            write(path, np.concatenate(pcm[:-1]))
            out.append((str(path), " ".join(text)))
            pcm, text = [], []
    return out


class Released(BaseException):
    pass


def python_live(speech, audio):
    """live_decode.LiveDecoder, unchanged, on a simulated clock."""
    sys.path.insert(0, str(ROOT))
    import live_decode

    class Quiet:  # the caller drives the decoder; no second thread
        def __init__(self, **_): pass
        def start(self): pass
    live_decode.threading.Thread = Quiet
    clock = {"now": 0.0, "fed": 0}

    def decode(part):
        start = time.perf_counter()
        r = speech.transcribe_array_detailed(part)
        clock["now"] += time.perf_counter() - start
        return [(w["text"], w["start"], w["end"]) for w in r.words] if r.words else r.text

    class Simulated(live_decode.LiveDecoder):
        def _next_job(self):
            while True:
                while clock["fed"] < len(audio) and (clock["fed"] // CHUNK + 1) * 0.1 <= clock["now"] + 1e-9:
                    self.feed(session, audio[clock["fed"]:clock["fed"] + CHUNK])
                    clock["fed"] += CHUNK
                    if clock["fed"] >= len(audio):
                        self.finish(session)
                job = super()._next_job()
                if job is not None:
                    return job
                clock["now"] = (int(clock["now"] * 10 + 1e-6) + 1) / 10

    def done(session):
        raise Released
    decoder = Simulated(decode, done)
    session = decoder.start()
    try:
        decoder._run()
    except Released:
        pass
    release = -(-len(audio) // CHUNK) * 0.1
    return session.text, max(0.0, clock["now"] - release)


def python_worker(job):
    """Runs in its own process, so its memory is its own."""
    from fermion._speech import engine_phonon2_cpu as engine
    start = time.perf_counter()
    speech = engine.load(Path(job["model"]), profile="five-value-25-en", backend="cpu", quiet=True)
    out = {"load": time.perf_counter() - start, "text": [], "time": []}
    for path in job["files"]:
        audio = read(path).astype(np.float32) / 32768
        if job["live"]:
            text, took = python_live(speech, audio)
        else:
            start = time.perf_counter()
            text = speech.transcribe_array_detailed(audio).text
            took = time.perf_counter() - start
        out["text"].append(text), out["time"].append(took)
    print(json.dumps(out))


def measured(command, stdin=None):
    """(stdout, stderr, peak MB) of one process."""
    with tempfile.TemporaryFile("w+") as o, tempfile.TemporaryFile("w+") as e, tempfile.TemporaryFile("w+") as i:
        i.write(stdin or ""), i.seek(0)
        p = subprocess.Popen(command, stdin=i, stdout=o, stderr=e)
        _, status, usage = os.wait4(p.pid, 0)
        o.seek(0), e.seek(0)
        if status:
            sys.exit(f"{command[0]} failed: {e.read()[-800:]}")
        return o.read(), e.read(), usage.ru_maxrss / 1024


def run(engine, model, files, live):
    if engine == "python":
        out, _, peak = measured([sys.executable, __file__, "--worker"], json.dumps(
            {"model": model, "files": files, "live": live}))
        return dict(json.loads(out.splitlines()[-1]), peak=peak)
    out, err, peak = measured([str(Path(os.environ["BLOOD"]) / ("replay" if live else "transcribe")), model, *files])
    load = re.search(r"load (\d+)", err)
    return {"load": int(load[1]) / 1000 if load else 0, "text": out.splitlines(), "peak": peak,
            "time": [int(x) / 1000 for x in re.findall(r"(?:decode|wait) (\d+)", err)]}


def main(model):
    folder = Path(tempfile.mkdtemp(prefix="phonon-bench-"))
    parts = clips(folder)
    seconds = sum(len(read(p)) for p, _ in parts) / SR
    print(f"{len(parts)} clips, {seconds:.0f} s, {sum(len(words(t)) for _, t in parts)} words")
    sets = {"clips": parts, "calm": join(folder, "calm", parts, 0.8), "fast": join(folder, "fast", parts, 0.3)}
    for name in (sys.argv[2:] or sets):
        items = sets[name]
        for engine in ("blood", "python"):
            r = run(engine, model, [p for p, _ in items], name != "clips")
            assert len(r["text"]) == len(r["time"]) == len(items)
            wrong = sum(errors(t, h) for (_, t), h in zip(items, r["text"]))
            line = f"{name:6} {engine:6} n={len(items):3} errors {wrong:4}  peak {r['peak']:5.0f} MB"
            if name == "clips":
                line += f"  load {r['load']:.2f} s  decode {sum(r['time']):.1f} s ({seconds / sum(r['time']):.0f}x real time)"
            else:
                line += f"  wait median {statistics.median(r['time']):.2f} s  max {max(r['time']):.2f} s"
            print(line, flush=True)


if __name__ == "__main__":
    if sys.argv[1] == "--worker":
        python_worker(json.load(sys.stdin))
    else:
        main(sys.argv[1])
