<p align="center"><img src="assets/phonon-blood.svg" width="112" alt="Phonon Blood icon: a red drop with a sound wave cut out of it"></p>
<h1 align="center">Phonon Blood</h1>
<p align="center">
  <a href="https://github.com/santhoshkammari/phonon-dictation/stargazers"><img src="https://img.shields.io/github/stars/santhoshkammari/phonon-dictation?color=dc1f3a" alt="Stars"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/santhoshkammari/phonon-dictation?color=dc1f3a" alt="License"></a>
</p>
<p align="center">Hold a key, speak, let go: the words land at your cursor. Speech model, window and all, in one 1 MB <a href="https://blood-lang.org">Blood</a> program on your CPU</p>

<p align="center"><img src="docs/blood-speed.svg" width="880" alt="Longest wait after letting go: Blood 0.32 s, Python 1.06 s. Peak memory: Blood 456 MB, Python 1,015 MB"></p>

<p align="center"><b>0.14 s</b> typical wait · <b>31×</b> real time · ready <b>0.5 s</b> after start · <b>1 MB</b> program + 177 MB model · no GPU, no cloud, no Python</p>

```bash
git clone https://github.com/santhoshkammari/phonon-dictation.git && cd phonon-dictation && ./install-blood.sh
```

<p align="center">
  <img src="docs/blood-history.png" width="49%" alt="History: every dictation, searchable, with copy, delete and export">
  <img src="docs/blood-settings.png" width="49%" alt="Settings: shortcut, pauses, paste or type, status pill, microphone, start at login">
</p>

## The numbers

Both apps run the same Phonon-2.5 English model on the same audio: 73 LibriSpeech clips, 481 s, 1,150 words.
Intel i5-1135G7, 8 threads, December 2026.

| | Blood | Python |
|---|---|---|
| wait after you let go, typical / longest | **0.14 s / 0.32 s** | 0.21 s / 1.06 s |
| the same, fast speech with few pauses | **0.20 s / 0.31 s** | 0.31 s / 1.01 s |
| wrong words, live dictation | 49 of 1,150 | 49 of 1,150 |
| wrong words, clip by clip | 45 | 46 |
| decoding all 481 s | **15.5 s** (31× real time) | 18.4 s (26×) |
| loading the model | **0.40 s** | 1.43 s |
| peak memory, live dictation | **456 MB** | 1,015 MB |
| installed size, without the model | **1.0 MB** | 1.8 GB |

The waits come from 10 recordings (9 for fast speech) played in real time, so they show the size of the
difference, not its last digit. The decoding itself is only about 1.2× faster: Python already used
well-tuned C for the heavy maths.

## Use it

Hold **F9**, speak, let go (change the key in Settings). A quick tap starts hands-free; the next tap ends it. **Ctrl+Alt+V** puts the
latest text in again. Closing the window leaves dictation running.

```bash
phonon-blood                    # the window
phonon-blood start | stop | restart | status
phonon-blood autostart on       # ready as soon as you log in
./install-blood.sh --uninstall  # settings and dictations stay
```

## What it needs

- Linux with X11 and a microphone. English only.
- `sudo apt install alsa-utils xclip xdotool x11-utils libxft-dev libxinerama-dev zstd curl`, and [Blood](https://blood-lang.org) 0.0.22 to build it.
- A processor with AVX-512 VNNI for this speed. On other AVX2 processors it works, but decoding is about 8× slower.
- The installer builds for the processor it runs on, so build it on each machine rather than copying the program.

## How it works

Sound goes from `arecord` into a segmenter. A 0.3 s pause starts decoding in the background, a 1 s pause makes
the text final, so only the last moment is left when you let go. The neural network, the X11 window and the
status pill are all in [`blood-src/phonon`](blood-src/phonon); run `blood test` there (80 tests).

The older Python app is still here (`app.py`, `install.sh`); its last release is [v2.1.1](https://github.com/santhoshkammari/phonon-dictation/releases/tag/v2.1.1).

MIT licence. The [speech model](https://huggingface.co/FermionResearch/Phonon-2.5-English) is by Fermion Research, CC BY 4.0.
