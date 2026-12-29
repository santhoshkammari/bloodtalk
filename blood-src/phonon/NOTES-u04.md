# NOTES — u04 (engine control)

Deliverable: `src/modules/engine.blood` (namespace `phonon.modules`) — port of
phonon-dictation `engine_control.py`. `blood check` clean. 18 tests, all pass
(see §4 for why they were verified outside the real package).

---

## 1. API surface

Types:

- `EngineLaunch { model: str, tap_sec: f64, pause_sec: f64, fine_pause_sec: f64,
  insert: str, hud: bool, device: Option<i64>, hotkey: str }` — mirrors
  `app_settings.AppSettings` fields that `dictate.py` understands. TODO(u04):
  local until u07's settings module owns the canonical struct; fields match
  AppSettings exactly, so switching later is a type rename.
- State uses `phonon.types.EngineState` (u01) directly — no local enum.

pub fns (deviations from the brief's signatures marked **D**):

- `engine_status(repo_dir) -> EngineState` — Stopped / Starting / Ready / Failed.
- `engine_start(repo_dir, python, launch) -> (bool, str)` **D: +repo_dir, +launch**
- `engine_stop(repo_dir, python) -> (bool, str)` **D: +repo_dir**
- `engine_restart(repo_dir, python, launch) -> (bool, str)` **D: +repo_dir, +launch**
- `engine_is_ready() -> bool`
- `engine_startup_error() -> Option<str>` — Python returns `""`; Blood returns
  `.None` (brief asked for Option).
- `engine_tail_log(lines: u32) -> str`
- `engine_autostart_write(repo_dir, python, launch, hotkey_label) -> (bool, str)`
  **D: +repo_dir, +launch, +hotkey_label** — the label is u07's `hotkey.label`
  result, passed in so this module stays independent of u07.
- `engine_autostart_remove() -> (bool, str)`
- `engine_running_pid(repo_dir) -> Option<u64>` — extra; the pid file + /proc
  scan both need repo context.

Why repo_dir everywhere: the brief wrote `engine_stop()` / `engine_is_ready()`
without it, but the port needs the repo path for `dictate.py` resolution (the
stale-pid cmdline check) and `start.sh`/`stop.sh` locations. Python keeps it on
the EngineController instance; Blood has no instance, so it is a parameter.

## 2. Behavior parity notes

- Stale-pid detection identical: pid file pid is used only when
  `/proc/<pid>/cmdline` contains the resolved `<repo>/dictate.py`; else a
  `/proc` scan for a manual run.
- Messages identical: "engine is already running", "engine is already stopped",
  "engine started"/"engine stopped", "missing launcher: <path>".
- start.sh is invoked as `start.sh start <engine_args…>` (the "start" verb is
  part of the argv, per Python `start()`); stop.sh with no args.
- Nonzero exit message: last line of trimmed stderr-or-stdout, else
  "engine action failed (exit N)" (signal → negative number, like Python's
  negative returncode).
- `PHONON_PYTHON=<python>` added to a copy of the environment, cwd=repo,
  20 s timeout — per Python `_run`.
- autostart `.desktop`: exact 8-line body; `_desktop_quote` parity (bare when
  non-empty and free of ` \t\n"\\$`, else escape `\ " $` and quote; empty →
  `""`).
- Floats: `std.text.show(f64)` minus a trailing `.0` in place of Python `%g`.
  show is shortest-round-trip vs %g's 6 sig digits; the engine parses both the
  same way (`float()`), so no behavioral difference in the 0.1–5.0 range.
- Log tail: last-96-KiB window, lossy decode, last N lines joined with `\n`;
  `""` when missing. `is_ready` = `"ready:"` in tail(20); `startup_error` =
  last ANSI-stripped trimmed line starting "cannot grab"/"cannot use hotkey"
  in tail(120).
- wait-for-exit after stop: 100 × 100 ms, same condition as Python
  (`/proc/<pid>` gone AND no engine pid findable).

## 3. Deviations

1. **No chmod 0600 on the autostart file.** Python does `os.chmod(path, 0o600)`.
   Blood's public `Fs` API has no chmod (`fchmod` needs `std.os.Libc`, which
   test hosts lack and which would make the test unsafe). File keeps default
   umask perms. If parity matters, u11 can add it behind an extern.
2. **`_run` error detail.** Python embeds the OSError text
   (`could not run <prog>: <error>`). `std.sys.IoError` fields are private, so
   the message is `could not run <prog>: io error`.
3. `EngineLaunch` is local (see §1) until u07 lands the settings struct.
4. `engine_startup_error` returns `Option<str>` instead of Python's `""`.

## 4. Verification (raw)

`blood check` on the real package: `ok: check`.

`blood test` on the real package is currently **refused package-wide** by the
known blocker (NOTES-u01 §2): `src/ffi/x11.blood` names `XOpenDisplay` but
`package.blood` lacks the `ffi: Ffi { … }` capability field. u01 committed
(e84cc77) with the exact fix documented for the coordinator; workers are
forbidden to edit `package.blood`, so u04 could not clear it.

Until that lands, u04's tests were verified in an isolated copy
(`/tmp/opencode/u04-verify`: same `package.blood` + `src/types.blood` +
`src/modules/engine.blood`, no x11.blood):

```
ok listed=0 picked=21 executed=17 passed=21 failed=0 skipped=0 refused=0 cached=4
```

21 = u04's 18 + types.blood/lib version tests. No real engine is ever started:
Process.Test (fake exit 0), MemFs, Env.Fixed/Empty, Tasks.Deterministic.

One test bug found and fixed during verification: expected arg count for
`--no-hud` + `--device 3` was 14, correct is 15 (12 base + 3).

Self-review caught one parity bug before commit: `engine_start` originally
passed only the engine args to start.sh; Python passes `start` as the first
argv element (`[start.sh, "start", *engine_args()]`). Fixed.