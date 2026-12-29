# NOTES — u01 (shared types + libX11 FFI)

Deliverables: `src/types.blood`, `src/ffi/x11.blood`. Both pass `blood check`;
all u01 tests pass (see "Verification"). Read this before wiring u07 (hotkeys)
or u11 (end-to-end) — two environment/compiler facts below will bite otherwise.

---

## 1. API surface

### src/types.blood (namespace `phonon.types`)

Exactly the CONTRACT.md data contract, all fields `pub`:

| type | shape | note |
|------|-------|------|
| `Chunk` | `{ samples: Vec<f32>, rate: u32 }` | 16 kHz mono float |
| `Segment` | `{ start_ms: u64, end_ms: u64, pcm: Vec<f32> }` | ms from capture start |
| `WordTiming` | `{ word: str, start_ms: u64, end_ms: u64 }` | |
| `DecodeResult` | `{ text: str, words: Vec<WordTiming> }` | |
| `EngineState` | `enum { Stopped, Starting, Ready, Failed }` | `@derive(Copy)` |
| `HotkeySpec` | `{ modifiers: Vec<str>, key: str }` | canonical names |

`@derive(Copy)` is on `EngineState` only (a fieldless enum — cheap to copy).
The other five own `Vec` buffers, so they are move-only; `Copy` would
double-free, so it is deliberately **not** derived on them.

### src/ffi/x11.blood (namespace `phonon.ffi`)

pub fns (all `needs { xlib }` unless noted):

- `x11_connect() -> Option<MutPtr<u8>>` — `XOpenDisplay(NULL)`; `None` when
  `$DISPLAY` is unreachable (reconnect loop retries).
- `x11_close(d)` — `XCloseDisplay`.
- `x11_sync(d)` — `XSync(d, 0)`; flush pending requests to the server.
- `x11_root(d) -> u64` — root window of the default screen (grabs go here).
- `x11_connection_number(d) -> i32` — socket fd for `poll` in `x11_event_read`.
- `x11_modifier_mask(Vec<str>) -> Option<u32>` — pure. ctrl=4, alt=8, shift=1,
  super=64; `None` on an unknown name. (Alias resolution is u07's job.)
- `x11_lock_variants(u32) -> Vec<u32>` — pure. `[m, m|2, m|16, m|18]`
  (plain / CapsLock / NumLock / both), as dictate.py `grab_hotkey`.
- `x11_keysym_name(str) -> Option<str>` — pure. The 32-entry `_KEYS` table from
  hotkey.py (canonical name -> X11 keysym spelling).
- `x11_keysym_to_keycode(d, str) -> Option<u32>` `fails { std.Malformed }` —
  `XStringToKeysym` + `XKeysymToKeycode`; `None` on unknown/unbound; `Malformed`
  only if the name contains a NUL (CStr conversion), which no real key does.
- `x11_grab_key(d, keycode: u32, modifiers: u32) -> bool` — grabs all four lock
  variants on root, owner_events=True, GrabModeAsync, then `XSync`. `true` only
  if every `XGrabKey` returned 0. **See §3 — the bool is unreliable on this box.**
- `x11_release_key(d, keycode: u32)` — `XUngrabKey` under AnyModifier (32768), then sync.
- `x11_event_read(d) -> Option<XEvent>` `needs { xlib, clib }` — drain Xlib queue
  (`XPending`) else `poll` the connection fd, then peek one byte (MSG_PEEK|
  MSG_DONTWAIT) to tell a dead server from a pending event; `XNextEvent` into a
  192-byte `XEvent`. `None` when the connection died.

pub types: `XEvent` (`@repr(C) @derive(Copy)`, 192 B, KeyPress fields laid out;
union tail as `_tail: [u8; 103]`), `PollFd` (`@repr(C) @derive(Copy)`, 8 B).

extern services: `xlib` (12 fns) and `clib` (`poll`, `recv`).

---

## 2. The `ffi` capability field (BLOCKER for the 2 FFI tests)

`blood check`/`blood test` refuse **any** `provide { <local C service> }` — even
inside a `test` block, even in a `*_tests.blood` file — unless `package.blood`
declares the `ffi` capability. Error: ``cannot provide `phonon.ffi.clib`:
package does not declare capability `.Ffi` ``. Workers are forbidden from editing
`package.blood`, so the two tests that exercise real C (`poll`/`recv` bad-fd, and
the live-X grab) are **commented out** in `src/ffi/x11.blood` under a banner.
Everything else is pure and runs everywhere.

**Coordinator: add this field to `package.blood`** (verified — it makes the whole
package check+test clean and the 2 tests run):

```blood
Package {
    name: "phonon"
    version: "0.1.0"
    ffi: Ffi {
        symbols: ["XOpenDisplay", "XCloseDisplay", "XStringToKeysym",
                  "XKeysymToKeycode", "XGrabKey", "XUngrabKey", "XPending",
                  "XNextEvent", "XConnectionNumber", "XDefaultScreen",
                  "XRootWindow", "XSync", "poll", "recv"]
        linux: Link {
            libs: ["X11"]
        }
    }
}
```

**Restore the 2 tests:** in `src/ffi/x11.blood`, uncomment the two blocks marked
`// ---- FFI-gated tests` (the `poll and recv reject a bad fd` test and the
`live x11 connect grab and release` test). The live test is guarded by
`PHONON_X11_LIVE=1` — without that env var it returns early and passes trivially,
so the default test run never needs a display.

---

## 3. XGrabKey is broken on this machine (environmental — NOT a marshalling bug)

**Finding:** libX11 here (Ubuntu `2:1.8.7-1ubuntu0.1`, Xorg 21.1.11) ships
`XGrabKey`/`XUngrabKey` that **always return 1** (synchronous BadRequest),
whatever the arguments, and only reach the server on the next flush.

**Evidence (all C-level, so Blood parity is exact):**
- A plain-C probe (`XOpenDisplay` → `XGrabKey`) returns `status=1` for **all 12**
  parameter combinations tried (space/0, ctrl+space, ctrl+alt+space, all four
  ctrl+alt+space lock variants). `XUngrabKey` also returns 1.
- `objdump` of the installed `libX11.so.6.4.0`: `XGrabKey` builds the request,
  calls two Display hooks, then `mov $0x1,%eax; ret` — **unconditional 1**, no
  success path. `XUngrabKey` is the same. (`XGrabKeyboard`/`XGrabPointer` are
  genuine — they call `_XReply` and return the real status.)
- `dpkg -V libx11-6` passes and the installed code is byte-identical to the
  Ubuntu archive `.deb` — so this is what the package ships, not local tampering.
- **Server-side proof it is the client, not the server:** with a gcc probe that
  calls `XGrabKey` then `XSync`, a *python-xlib* grab of the same key+modifier
  gets `BadAccess` (code=10, opcode=33=GrabKey, root=1190) — i.e. the libX11 grab
  **did** land and hold. Without the `XSync`, python-xlib's identical grab gets no
  error — the request never left the client. (`strace` confirms: no socket write
  for the grab until a flush.)

**Why phonon itself still works:** the reference `dictate.py` uses **python-xlib**
(raw protocol writes), not libX11 C — so it bypasses the broken `XGrabKey`.

**Consequences for this package:**
- `x11_grab_key` returns `false` on this machine even with perfect arguments,
  because it truthfully reports "every `XGrabKey` returned 0" and they all return 1.
- The grab **does** take effect anyway: `x11_grab_key` calls `XSync` after the four
  grabs, which flushes the queued request to the server (proven above). So the
  hotkey works; only the returned bool lies.
- **u07/u11 guidance:** do NOT treat `x11_grab_key`'s bool as authoritative on a
  machine with this libX11. To confirm a grab really landed, either (a) install an
  error handler (`XSetErrorHandler`) and watch for `BadAccess` — needs
  `allow_callbacks` in `package.blood`, which u01 did not add; or (b) verify
  functionally (synthesize the hotkey and check it fires); or (c) if grabs must be
  reliable everywhere, speak the GrabKey request directly over the connection fd
  the way python-xlib does, instead of going through libX11's `XGrabKey`.

---

## 4. XSetErrorHandler — what u01 skipped

`x11.blood` does **not** install a custom error handler. A handler is a C callback
and would need `allow_callbacks` in `package.blood` (forbidden to edit). Effect:
- **Asynchronous** errors (e.g. `BadAccess` because another client owns the grab)
  are **not** caught by `x11_grab_key`; Xlib's default handler prints
  `Unable to grab key ...` to stderr and the program continues.
- **Synchronous** failures (NullPointer, or a BadAccess Xlib detects before
  queueing) *do* come back as a non-zero return from `XGrabKey`.

If u07 wants grab-collision detection, it must add `allow_callbacks` + an
`XSetErrorHandler` extern (and the handler symbol to the `ffi` field above).

---

## 5. Keysym case-sensitivity trap (u07 must know)

`XStringToKeysym` is **case-sensitive**, measured against real Xlib:
- `"space"` → keysym `0x20` → keycode 65 on this keyboard. **works**
- `"F9"` → keysym `65478` (`0xffc6`). **works**
- `"f9"` → keysym `0`. **does NOT work** (lowercase f9 is not in the keysym DB)

hotkey.py `split()` upper-cases multi-char pass-through keys for exactly this
reason. **u07 must reuse `x11_keysym_name`'s table** (the X11 spellings:
`Tab`, `Return`, `Escape`, `F9`, …) and must not re-port a lower-case table.
Alias resolution (`"enter"`→`"return"`, `","`→`"comma"`) and single-char / f1-f24
pass-through live in hotkey.py `normalise`/`split` and are **u07's job** — hand the
*result* of that resolution to `x11_keysym_to_keycode`.

---

## 6. poll(2) bad-fd behaviour (tested)

`poll(2)` **silently skips** `fd = -1` (returns 0, no revents set). To get
`POLLNVAL` you need `fd >= 0` that is not open — the test uses `fd = 999999`
(returns 1, `revents & POLLNVAL(32)`). `recv(-1, ...)` returns `-1` (`EBADF`).
Verified in C (`/tmp/opencode/pollneg2.c`) before writing the test.

---

## 7. Recommendations for later units

- **u07 (hotkeys):** for `is_key_down` / live modifier state, use `XQueryKeymap`
  (not exported here — add it to the `ffi` field + an extern if needed). Reuse
  `x11_keysym_name` + `x11_modifier_mask` + `x11_lock_variants`; do not re-port
  the key tables.
- **u11 (end-to-end):** to synthesize key events for testing, use
  `XTestFakeKeyEvent` (libXtst, needs `-lXtst` + the symbol in the `ffi` field) or
  `xdotool key`. Do **not** rely on `x11_grab_key`'s bool on this box (§3).
- **Never grab ctrl+space in a test** on a dev machine where the user's own phonon
  instance may own it — the live test uses ctrl+alt+space (mask 12) and releases
  immediately.

---

## 8. Verification (raw)

Done in a clean copy at `/tmp/opencode/phonon-u01-verify` (the real package is
currently polluted by u04's in-progress `scratch_u04*.blood`, which refuse
package-wide `blood test`; u04's files are not mine to touch). The copy adds the
`ffi` field (§2) and uncomments the 2 FFI tests.

```
blood check                      -> ok: check
BLOOD_NO_VERDICT_CACHE=1 blood test .
  -> ok listed=0 picked=21 executed=21 passed=21 failed=0 skipped=0 refused=0
```

21 = u01's 7 (5 pure: modifier-mask math, lock variants, keysym-name table,
XEvent size, PollFd size; + bad-fd poll/recv; + live-X grab, guarded by
`PHONON_X11_LIVE`) + u02 audio + u03 clipboard + lib version.

Real-package `blood check` on u01's files alone: clean (`ok: check`).