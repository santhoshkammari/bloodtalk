This is a Blood package (`package.blood` + `.blood` files).
Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
Run `blood check` and `blood test` after edits (both auto-sync disk).

The app: `src/main.blood` (`bloodtalk [window|start|stop|restart|status|run|autostart on|off|version]`). Build and install this checkout with `./install.sh --build`;
without `--build` it fetches the latest release. `run` is the dictation engine (`dictation`, `live`, `segmenter`, `hud`), `window` the History/Settings window (`window`, `widgets`).
Drawing is `ffi/draw` and `ffi/window`. Give fonts a `pixelsize`: point sizes shrink on screens with a low DPI setting.

Speech engine alone: `BLOOD_CPU=native blood build phonon.transcribe.main --opt s -o transcribe` (no links in here),
then `./transcribe MODEL_DIR FILE.wav...` (16 kHz mono 16-bit; `BLOODTALK_WORDS=1` adds word times in ms).
`BLOOD_CPU` picks the processor: `native`, `icelake-server` (AVX-512 VNNI) or `x86-64-v3` (AVX2). A binary has one kind of code, so
`tools/release.sh` builds two and `install.sh` picks one. `matrix` has two ways to multiply, with the same sums, and times both at start.
All 481 s take about 19 s with AVX-512 VNNI and 62 s with AVX2; the text is the same.
MODEL_DIR is the folder with `model.fermion` and `config.json` that the installer downloads. The model is not in this repo.

It is all Blood: `matrix` (packed weights and the multiply), `vector` (small maths), `encoder`, `token_decoder`, `decode` (windows, text, word times).
On the 73 LibriSpeech dummy clips, 481 s of audio, i5-1135G7 (noisy machine, compare only within a row):

| | word errors of 1150 | decode | peak memory |
|---|---|---|---|
| Blood, against the C libraries of before | 45, C 46 | 16.1 s, C 18.1 s | 481 MB, C 793 MB |
| Blood, against Python | 45, Python 46 | 16.1 s, Python 19.4 s | 481 MB, Python 932 MB |

A few texts differ between the three, each by a name or a punctuation mark: noise of 1e-6 on Python's own spectrogram also changes
5 texts. Do not chase identical text; compare word errors.

The Python app is on the branch `python`. The version is in `package.blood` and `lib.blood`. To release: raise it, `tools/release.sh`, then
`gh release create vX.Y.Z dist/*.tar.gz dist/SHA256SUMS`.

Website: `site/`, put together by `tools/site.sh` into `dist/site` and published by `.github/workflows/pages.yml`. Its picture is
`site/blood/src/paint.blood` plus the app's `mel.blood`, compiled to WebAssembly.
