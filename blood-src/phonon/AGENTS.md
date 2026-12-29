This is a Blood package (`package.blood` + `.blood` files).
Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
Run `blood check` and `blood test` after edits (both auto-sync disk).

Speech engine: `blood build phonon.transcribe.main -o transcribe` (the program looks for `native/` next to itself; no links in here),
then `./transcribe MODEL_DIR FILE.wav...` (16 kHz mono 16-bit; `PHONON_WORDS=1` adds word times in ms).
MODEL_DIR is the folder with `model.fermion` and `config.json` that the Python app downloads. The model is not in this repo.
Compared with Python on the 73 LibriSpeech dummy clips (i5-1135G7, 8 threads): both 46 word errors in 1150, decode 14.8 s
against 18.3 s. 6 texts differ, each by one name or one punctuation mark: the spectrogram is computed in f64 here and f32 there, and
noise of 1e-6 on Python's own spectrogram changes 5 texts. Do not chase identical text.
One decode at a time per process. The bundled encoder needs AVX2.
