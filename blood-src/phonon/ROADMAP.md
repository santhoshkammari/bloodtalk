# Roadmap

## Now: A. Blood calls Phonon's own C libraries

No Python at run time. Blood does what Python does today: read `model.fermion`,
turn audio into the log-mel spectrogram, call the C encoder and the C word
decoder, turn tokens into text. Python stays only as the reference that each
step is compared with during development.

Order: speech engine, hotkeys, transcripts, HUD state, main program, real X11 test.
The settings and history window (`app.py`, PyQt) comes after that.

## Later: B. Everything in Blood, no C libraries

Replace one C piece at a time, and only keep a replacement that passes both:

- same text as A on the bench clips
- decode time no worse than the C version, same machine and thread count

1. Matrix multiply (packed int8). This decides B: if Blood is slower here, stop.
2. Word decoder (TDT loop).
3. Encoder (24 layers).
