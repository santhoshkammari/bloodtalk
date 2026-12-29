# Roadmap

## Done: the speech engine, all in Blood

Reads `model.fermion` itself: spectrogram, encoder, word decoder, text and word
times. It first ran on Phonon's own C libraries (commit 2ac3d57); those are gone.
It is at least as fast as they were, with the same word errors (see AGENTS.md).

## Done: the program around it

Shortcut, live dictation, transcripts, status pill, the window (history,
settings, engine log), icon and installer. No Python is started any more.

## Later

- A fast multiply for processors without AVX-512 VNNI, chosen at run time.
