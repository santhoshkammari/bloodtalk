# phonon Blood rewrite — worker contract

Goal: reimplement phonon-dictation (Linux X11 push-to-talk dictation) purely in the
Blood language. No Python in the final product. Python source at
/home/ntlpt24/Master/Projects/phonon-dictation is the behavioral reference.

## Ground rules (every worker)

- Package: /home/ntlpt24/Master/Projects/phonon-blood/blood-src/phonon
  (namespace `phonon`, package.blood present). Blood compiler: ~/.blood/bin/blood (v0.0.22).
- ONE module per worker. Only touch your own file(s). Never edit another worker's file,
  package.blood, lib.blood, or CONTRACT.md.
- Read `blood guide`, `blood guide std`, `blood guide ffi`, `blood guide traps` before coding.
- Test rule discovered the hard way: a `test "name"` block in the SAME file as `fn name`
  is a duplicate_definition error. Test names must differ from function names in scope,
  or put tests in a separate module with distinct names.
- Verify before reporting: `blood check` and `blood test` clean in the package dir.
- Commit on your branch only. Never push, never merge. No AI attribution in commits.
- If something is impossible or the compiler refuses, write what you learned into
  NOTES-<yourunit>.md and report it — do not fake success.

## Module layout (agreed names — do not invent others)

- src/ffi/x11.blood        — libX11 FFI: connect, keysym lookup, grab/release key, event read
- src/ffi/audio.blood      — mic capture: arecord subprocess pipe -> Vec<f32> 16k mono
- src/ffi/clipboard.blood  — xclip get/set + xdotool type/key via spawn_io
- src/modules/engine.blood — engine process control (start/stop/status, pid, log tail)
- src/modules/segmenter.blood — pause segmentation + tiered live segmentation (port of live_decode.py)
- src/modules/transcripts.blood — save/load/list/prune/search transcripts (port of transcripts.py)
- src/modules/model_file.blood — reads model.fermion
- src/modules/mel.blood    — audio -> log-mel spectrogram
- src/modules/decode.blood — speech_open / speech_decode: 16k audio -> DecodeResult, in process
- src/modules/{matrix,vector,encoder,token_decoder}.blood — the neural network behind it
- src/transcribe.blood     — command: transcribe MODEL_DIR FILE.wav...
- src/modules/hotkeys.blood — hotkey spec parse/label + X11 grab orchestration (port of hotkey.py + dictate.py grab fns)
- src/modules/hud.blood    — HUD state machine (stages: listening/decoding/idle) — pure logic, no windowing
- src/modules/settings.blood — app settings load/save (port of app_settings.py)
- src/ffi/{draw,window}.blood — drawing and window calls
- src/modules/widgets.blood — colours, fonts, buttons, switches
- src/modules/window.blood — the History / Settings / Engine log / About window
- src/main.blood           — entry: wires everything (LAST, after all modules exist)

## Data contract (shared types — define once, in src/types.blood, owned by worker u01)

```
pub struct Chunk { samples: Vec<f32>, rate: u32 }        // 16k mono float
pub struct Segment { start_ms: u64, end_ms: u64, pcm: Vec<f32> }
pub struct DecodeResult { text: str, words: Vec<WordTiming> }
pub struct WordTiming { word: str, start_ms: u64, end_ms: u64 }
pub enum EngineState { Stopped, Starting, Ready, Failed }
pub struct HotkeySpec { modifiers: Vec<str>, key: str }  // e.g. {["ctrl"], "space"}
```

u01 creates src/types.blood with these; other workers import `phonon.types.*` — never
redefine them.

## Waves

- Wave 1 (now): u01 types+x11-ffi, u02 audio-ffi, u03 clipboard/typing-ffi, u04 engine module.
- Wave 2: u05 segmenter, u06 decode, u07 hotkeys, u08 transcripts+settings.
- Wave 3: u09 hud, u10 main wiring, u11 end-to-end test on real X11.
