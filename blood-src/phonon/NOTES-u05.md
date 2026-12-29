# NOTES — u05 (segmenter)

Deliverable: `src/modules/segmenter.blood` (namespace `phonon.modules`) — port of
the segmentation half of phonon-dictation `live_decode.py`. Pure logic, no I/O:
audio in, segments out. `blood check` clean; 13 new tests, full package suite
green (53 picked, 53 passed — u01's package-wide test blocker is gone: this
worktree's `package.blood` carries the `ffi` field u04 was missing).

---

## 1. API surface

Constants:

- `SR: u64 = 16000`, `MIN_DECODE_SAMPLES: u64 = SR / 2` (Python `SR`,
  `MIN_DECODE_SAMPLES`).

Helpers:

- `chunk_level(chunk: phonon.types.Chunk) -> f64` — RMS of one chunk; 0.0 when
  empty (Python `feed`'s inline level).
- `pad_short(move audio: Vec<f32>) -> Vec<f32>` — zero-pad to
  `MIN_DECODE_SAMPLES` (Python `pad_short`). Takes ownership; long clips pass
  through without a copy.

Types:

- `Segmenter` — pause-cut segmenter. `Segmenter.new(pause_sec, min_segment_sec,
  max_segment_sec, noise_floor, gate_ratio)`, `Segmenter.with_defaults()`
  (0.6 / 4.0 / 30.0 / 0.004 / 0.18 — Python defaults).
  - `feed(mut s, chunk) -> Option<phonon.types.Segment>` **D: Segment, not
    ndarray** — cut audio as a contract Segment (pcm + start_ms/end_ms).
  - `flush(mut s) -> Option<phonon.types.Segment>` — buffered tail or None.
- `TieredSegmenter` — `new(pause_sec, fine_pause_sec, min_segment_sec,
  fine_min_sec, max_segment_sec, noise_floor, gate_ratio)`,
  `with_defaults()` (1.0 / 0.3 / 4.0 / 2.0 / 30.0 / 0.004 / 0.18).
  - `feed(mut t, chunk) -> (Option<Segment>, Option<Segment>)` **D: Segments in
    place of Python's raw sample offsets**; None stays None.
  - `final_offset(t) -> u64`, `fine_offset(t) -> u64` — the exact Python
    `_final_end` / `_fine_end` cumulative sample offsets.
- `Window` — `start`, `end: Option<u64>`, `covered` (starts at `start`, per
  `__post_init__`), `text`, `wanted: Option<u64>`, `words:
  Option<Vec<phonon.types.WordTiming>>` **D: WordTiming (ms), not Python's
  float seconds**; `Window.new(start)`.
- `Session` — `audio_path: Option<str>`, `samples`, `released_at`, `windows`
  (starts `[Window(0)]`), `errors`, `discarded`, `finished`; private
  `chunks`/`offsets`.
  - `Session.new(move audio_path)`, `add(mut s, chunk)`, `audio(s, start, end)
    -> Vec<f32>`, `seconds(s) -> f64`, `texts(s) -> Vec<str>`, `text(s) -> str`,
    `delete_audio(s) needs { std.sys.Fs }`.

## 2. Behavior parity notes

- Cut rules identical to Python `Segmenter.feed`: quiet = RMS <
  `max(noise_floor, gate_ratio * loudest)`; cut when speech seen
  (`loudest >= noise_floor`) and `samples >= min_samples` and quiet run
  `>= pause_samples`; else cut at `max_samples` after the quietest chunk of
  the second half (`levels.len() / 2` start, first minimum wins — strict `<`
  scan matches `np.argmin`).
- `cut` resets like Python `_cut` + `_reset`: samples re-summed over kept
  chunks, loudest re-maxed over kept levels, quiet run zeroed.
- `TieredSegmenter.feed` feeds both inner segmenters the same chunk from
  sample 0, exactly like Python; offsets accumulate cut lengths.
- `Session.audio` uses the same bisect_right/bisect_left first/last-chunk
  search (implemented locally — std has no bisect), then copies only the
  overlapping spans with the same clamping.
- `flush` returns the buffered tail even without speech (Python parity);
  None only when the buffer is empty.
- Levels are computed in f64 where numpy keeps f32; gate thresholds live at
  the 0.004 scale, nowhere near the rounding difference.
- RMS needs sqrt and std has none: `sqrt_f64` is Newton iteration from
  `max(x, 1.0)`, 60 rounds — verified against known values (4→2, 2→1.4142…,
  1e-4→0.01, 1e-12→1e-6).

## 3. Deviations

1. **`Segmenter.feed`/`flush` return `phonon.types.Segment`** (CONTRACT.md),
   not raw arrays: pcm carries the same samples, `start_ms`/`end_ms` the cut
   position Python reports as a sample offset (ms = samples / SR * 1000).
   Segmenter tracks a `base` counter so post-cut segments keep true timeline
   positions (Python gets these for free from TieredSegmenter's offsets).
2. **`TieredSegmenter.feed` returns cut Segments**, not bare offsets;
   `final_offset`/`fine_offset` expose the exact Python numbers.
3. **`Session.add` clones the chunk samples.** Python aliases the caller's
   ndarray; Blood has no shared references, and the segmenter must keep the
   audio after the capture loop moves on.
4. **`delete_audio` swallows every `IoError`**, not just "missing" — Python
   passes `missing_ok=True`; `std.sys.Fs.remove` exposes no errno detail worth
   branching on, and any other failure is equally non-fatal here.
5. **Not ported (out of scope, u10 wiring):** `LiveDecoder`, `_result`,
   `_to_pcm16`, `read_pcm16`, the `.pcm` file writing, and the decode thread.
   This module is audio-in/segments-out; `Session.audio_path` is kept as
   metadata only.
6. Test tones are constant-amplitude bursts, not sines (std has no sin);
   gating only ever sees RMS, which is exact for both.

## 4. Verification (raw)

`blood check` (package dir):

```
ok: check
```

`blood test` (package dir, full suite — segmenter + engine + ffi):

```
ok listed=0 picked=53 executed=53 passed=53 failed=0 skipped=0 refused=0
```

13 segmenter tests cover: RMS exactness, pad_short bounds, silence-never-cuts,
pause cut landing exactly at `pause_samples`, min-segment guard delaying the
cut to `min_samples`, max-segment cut at the quietest second-half chunk (with
a planted quieter chunk at a known index), tiered silence during speech, fine
cut at 0.3 s with final waiting, final cut at 1.0 s, Window defaults, Session
slicing across chunk boundaries (+ empty/out-of-range), texts joining, and
delete_audio on MemFs (existing file removed, missing path and None safe).

Two bugs found by the tests and fixed before commit:

1. `Session.audio` seeded its chunk counter at `first` while `for c in
   s.chunks` iterates from 0 — chunks and `offsets[i]` misaligned for any
   slice starting past chunk 0 (mid-slice asserts passed by luck: `first=0`).
   Counter now starts at 0 and the window guard does the skipping.
2. The silence test first asserted `flush() == None`; Python `flush` returns
   the buffered tail regardless of speech. Test corrected to expect the tail
   (160000 samples, 10000 ms).

Test-name hygiene per the known trap: test blocks are strings, helpers are
`mk_tone`/`mk_silence` — no collision with any fn in scope.