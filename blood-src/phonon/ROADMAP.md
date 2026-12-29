# Roadmap

## Done: the speech engine, all in Blood

Reads `model.fermion` itself: spectrogram, encoder, word decoder, text and word
times. It first ran on Phonon's own C libraries (commit 2ac3d57); those are gone.
It is at least as fast as they were, with the same word errors (see AGENTS.md).

## Now: the program around it

Hotkeys, transcripts, HUD state, main program, real X11 test. `engine.blood`
still starts the Python app until then.

## Later

- The settings and history window (`app.py`, PyQt).
- A fast multiply for processors without AVX-512 VNNI, chosen at run time.
