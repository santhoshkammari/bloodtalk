<p align="center"><img src="assets/bloodtalk.svg" width="112" alt="Bloodtalk icon: a red drop with a sound wave cut out of it"></p>
<h1 align="center">Bloodtalk</h1>
<p align="center">
  <a href="https://github.com/santhoshkammari/bloodtalk/stargazers"><img src="https://img.shields.io/github/stars/santhoshkammari/bloodtalk?style=flat" alt="Stars"></a>
  <a href="https://hits.sh/github.com/santhoshkammari/bloodtalk/"><img src="https://hits.sh/github.com/santhoshkammari/bloodtalk.svg?label=visits&color=dc1f3a" alt="Visits"></a>
  <a href="https://github.com/santhoshkammari/bloodtalk/actions/workflows/ci.yml"><img src="https://github.com/santhoshkammari/bloodtalk/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/santhoshkammari/bloodtalk/releases/latest"><img src="https://img.shields.io/github/v/release/santhoshkammari/bloodtalk?color=dc1f3a" alt="Release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/santhoshkammari/bloodtalk?color=dc1f3a" alt="License"></a>
</p>
<p align="center"><b>Fast speech to text on your CPU, for Linux.</b> Hold a key, talk, it types.<br>
<a href="https://santhoshkammari.github.io/bloodtalk/">See it and hear it on the website</a></p>

<p align="center"><img src="docs/demo.gif" width="880" alt="F9 is held while a voice speaks; when it is let go, the sentence appears in a text window"></p>

<p align="center"><b>0.14 s</b> usual wait (with AVX-512; about 1 s without) · <b>1 MB</b> program · no GPU, no cloud, no account, no Python</p>

```bash
curl -fsSL https://raw.githubusercontent.com/santhoshkammari/bloodtalk/main/install.sh | bash
```

Then open Bloodtalk from your applications menu, hold **F9** and talk. The speech engine, the window and everything between are
written in [Blood](https://blood-lang.org).

<p align="center"><img src="docs/speed.svg" width="880" alt="Longest wait after letting go: Bloodtalk 0.32 s, Python 1.06 s. Peak memory: Bloodtalk 456 MB, Python 1,015 MB"></p>

<p align="center">
  <img src="docs/history.png" width="49%" alt="History: every dictation, searchable, with copy, delete and export">
  <img src="docs/settings.png" width="49%" alt="Settings: shortcut, pauses, paste or type, status pill, microphone, start at login">
</p>

## Use it

Hold **F9**, talk, let go. Or tap it once, talk hands-free, and tap again to stop. **Ctrl+Alt+V** puts the latest text in again.
Closing the window leaves dictation running.

**Settings → Shortcut** takes any key or combination, also **Ctrl, Alt, Shift or Super alone**, left or right. Ctrl+C, Alt+Tab, Ctrl+click
and the like keep working: another key or a click within the first second makes it an ordinary combination, and nothing is recorded. To tell
the two apart, Bloodtalk sees which keys go down while such a shortcut is set; it stores none of them. With **Type** instead of Paste, wait
until the text is there before you press Ctrl again.

```bash
bloodtalk                        # the window: history, settings, engine log
bloodtalk start | stop | restart | status
bloodtalk autostart on           # ready as soon as you log in
```

Remove it with the install line, ending in `| bash -s -- --uninstall`. Your settings and dictations stay.

## What it needs

- Linux with X11 on an x86-64 processor with AVX2. On Wayland, the shortcut and typing only reach X11 apps.
- English speech. The model knows no other language.
- 460 MB of memory while dictation is on, and 180 MB of disk for the model.
- A few small tools (`arecord`, `xclip`, `xdotool`, `xprop`). The installer tells you which are missing and how to get them.

Your voice never leaves the computer. The program has no network code; only the installer goes online.

## The numbers

Bloodtalk replaced a Python app that runs the same Phonon-2.5 model. Same audio for both: 73 LibriSpeech clips, 481 s, 1,150 words,
on a laptop i5-1135G7 with 8 threads, December 2026.

| | Bloodtalk | Python |
|---|---|---|
| wait after you let go, usual / longest | **0.14 s / 0.32 s** | 0.21 s / 1.06 s |
| the same, fast speech with few pauses | **0.20 s / 0.31 s** | 0.31 s / 1.01 s |
| wrong words, live dictation | 49 of 1,150 | 49 of 1,150 |
| wrong words, clip by clip | 45 | 46 |
| decoding all 481 s | **15.5 s** (31× real time) | 18.4 s (26×) |
| loading the model | **0.40 s** | 1.43 s |
| peak memory, live dictation | **456 MB** | 1,015 MB |
| installed size, without the model | **1 MB** | 1.8 GB |

- The waits come from 10 recordings (9 for fast speech) played in real time. Trust the size of the gap, not the last digit.
- Decoding itself is only about 1.2× faster, because Python already used well-tuned C for the heavy maths.
- These need AVX-512 VNNI (Intel since 2019 in many laptops, AMD since Zen 4). With only AVX2 the text is the same and decoding takes about
  three times as long, roughly 8× real time: expect to wait 0.7 to 1.5 s after you let go.

## How it works

Sound goes from the microphone into a segmenter. A 0.3 s pause starts decoding in the background and a 1 s pause makes the text final, so
only the last moment is left when you let go. The neural network, its integer maths, the X11 window and the status pill are all in
[`src`](src). [AGENTS.md](AGENTS.md) says what each file does.

To build it for your own processor, install Blood 0.0.22 and run `./install.sh --build`.
[Contributions](CONTRIBUTING.md) are welcome; [ROADMAP.md](ROADMAP.md) has ideas. The older Python app is on the
[`python`](https://github.com/santhoshkammari/bloodtalk/tree/python) branch.

MIT licence. The [speech model](https://huggingface.co/FermionResearch/Phonon-2.5-English) is by Fermion Research, CC BY 4.0.
The voice on the website and in the film is from [LibriSpeech](https://www.openslr.org/12), CC BY 4.0.
