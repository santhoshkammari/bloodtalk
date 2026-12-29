This is a Blood package (`package.blood` + `.blood` files).
Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
Run `blood check` and `blood test` after edits (both auto-sync disk).

The app: `src/main.blood` (`phonon-blood [window|start|stop|restart|status|run|autostart on|off]`). Install or update it with `./install-blood.sh`
at the repo root. `run` is the dictation engine (`dictation`, `live`, `segmenter`, `hud`), `window` the History/Settings window (`window`, `widgets`).
Drawing is `ffi/draw` and `ffi/window`. Give fonts a `pixelsize`: point sizes shrink on screens with a low DPI setting.

Speech engine alone: `BLOOD_CPU=native blood build phonon.transcribe.main --opt s -o transcribe` (no links in here),
then `./transcribe MODEL_DIR FILE.wav...` (16 kHz mono 16-bit; `PHONON_WORDS=1` adds word times in ms).
`BLOOD_CPU=native` matters: the multiply needs AVX-512 VNNI to be fast. A plain build gives the same text on any AVX2 machine, but about
8 times slower, and a native build only runs on processors like the one it was built on.
MODEL_DIR is the folder with `model.fermion` and `config.json` that the Python app downloads. The model is not in this repo.

It is all Blood: `matrix` (packed weights and the multiply), `vector` (small maths), `encoder`, `token_decoder`, `decode` (windows, text, word times).
On the 73 LibriSpeech dummy clips, 481 s of audio, i5-1135G7 (noisy machine, compare only within a row):

| | word errors of 1150 | decode | peak memory |
|---|---|---|---|
| Blood, against the C libraries of before | 45, C 46 | 16.1 s, C 18.1 s | 481 MB, C 793 MB |
| Blood, against Python | 45, Python 46 | 16.1 s, Python 19.4 s | 481 MB, Python 932 MB |

A few texts differ between the three, each by a name or a punctuation mark: noise of 1e-6 on Python's own spectrogram also changes
5 texts. Do not chase identical text; compare word errors.
