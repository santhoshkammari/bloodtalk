#!/usr/bin/env bash
# Installs Bloodtalk for this user. No sudo, no Python.
#
#   curl -fsSL https://raw.githubusercontent.com/santhoshkammari/bloodtalk/main/install.sh | bash
#
#   ./install.sh --build      build this checkout instead of fetching a release
#   ./install.sh --uninstall  remove the program, icons and model;
#                             settings and dictations stay
set -euo pipefail

REPO=santhoshkammari/bloodtalk
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
BIN="$HOME/.local/bin/bloodtalk"
MODEL="$DATA/bloodtalk/model"
ICONS="$DATA/icons/hicolor"
ENTRY="$DATA/applications/bloodtalk.desktop"
ARCHIVE="https://huggingface.co/FermionResearch/Phonon-2.5-English/resolve/main/phonon-2.5-en.bps.tar.zst"
ARCHIVE_SHA=6bd8119ac5a637e5ece0666f5c1e43dbcd99e1c36b3d0ef3ec5f9b58260a9dd4
MODEL_SHA=c57119c0f04756932acc1d60d90506346e3708d69f00e654084acc7fe507fe27

fail() { echo "bloodtalk: $*" >&2; exit 1; }

refresh_desktop() {
    update-desktop-database "$DATA/applications" >/dev/null 2>&1 || true
    gtk-update-icon-cache -f -t "$ICONS" >/dev/null 2>&1 || true
}

uninstall() {
    if [ -x "$BIN" ]; then "$BIN" stop || true; "$BIN" autostart off || true; fi
    rm -f "$BIN" "$ENTRY" "$ICONS"/*/apps/bloodtalk.png "$ICONS/scalable/apps/bloodtalk.svg"
    rm -f "$MODEL/model.fermion" "$MODEL/config.json"
    rmdir "$MODEL" 2>/dev/null || true
    refresh_desktop
    echo "removed; settings and dictations are still there"
}

has_flags() {
    local have flag
    have=" $(grep -m1 '^flags' /proc/cpuinfo) "
    for flag in "$@"; do [[ "$have" = *" $flag "* ]] || return 1; done
}

# Two builds: one for processors with AVX-512 VNNI, one for the rest.
processor() {
    if has_flags avx512f avx512bw avx512dq avx512vl avx512_vnni avx512vbmi avx512_vbmi2 avx512_bitalg avx512_vpopcntdq avx512ifma gfni vaes vpclmulqdq; then
        echo avx512
    elif has_flags avx2 fma bmi1 bmi2 f16c movbe; then
        echo avx2
    else
        fail "this processor has no AVX2, which Bloodtalk needs"
    fi
}

need_tools() {
    local missing=() tool libraries
    for tool in "$@"; do command -v "$tool" >/dev/null || missing+=("$tool"); done
    libraries="$(PATH="$PATH:/sbin:/usr/sbin" ldconfig -p)"
    [[ "$libraries" = *libXft.so.2* ]] || missing+=(libXft)
    [[ "$libraries" = *libXinerama.so.1* ]] || missing+=(libXinerama)
    [[ "$libraries" = *libXi.so.6* ]] || missing+=(libXi)
    [ ${#missing[@]} -eq 0 ] && return
    echo "bloodtalk: missing ${missing[*]}. Install them first:" >&2
    echo "  Debian, Ubuntu: sudo apt install alsa-utils xclip xdotool x11-utils libxft2 libxinerama1 libxi6 curl zstd" >&2
    echo "  Fedora:         sudo dnf install alsa-utils xclip xdotool xprop libXft libXinerama libXi curl zstd" >&2
    echo "  Arch:           sudo pacman -S alsa-utils xclip xdotool xorg-xprop libxft libxinerama libxi curl zstd" >&2
    exit 1
}

# Leaves the program and assets in $1.
fetch_release() {
    local tag name base
    tag="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$REPO/releases/latest")"
    tag="${tag##*/}"
    [[ "$tag" = v[0-9]* ]] || fail "no release found at github.com/$REPO"
    name="bloodtalk-${tag#v}-linux-x86_64-$(processor).tar.gz"
    base="https://github.com/$REPO/releases/download/$tag"
    echo "fetching $name"
    curl -fsSL -o "$1/$name" "$base/$name"
    curl -fsSL -o "$1/SHA256SUMS" "$base/SHA256SUMS"
    (cd "$1" && grep " $name\$" SHA256SUMS | sha256sum --quiet -c) || fail "wrong checksum, nothing installed"
    tar -xzf "$1/$name" -C "$1" --strip-components=1
}

build_here() {
    local here
    here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    export PATH="$HOME/.blood/bin:$PATH"
    command -v blood >/dev/null || fail "Blood 0.0.22 is needed to build: https://blood-lang.org"
    (cd "$here" && BLOOD_CPU=native blood build phonon.main -o "$1/bloodtalk" --opt s)
    cp -R "$here/assets" "$1/assets"
}

model_is_good() { echo "$MODEL_SHA  $1/model.fermion" | sha256sum --status -c 2>/dev/null; }

fetch_model() {
    if model_is_good "$MODEL"; then return; fi
    echo "fetching the speech model (164 MB)"
    curl -fL --progress-bar -o "$1/model.tar.zst" "$ARCHIVE"
    echo "$ARCHIVE_SHA  $1/model.tar.zst" | sha256sum --quiet -c || fail "wrong checksum for the model"
    mkdir -p "$MODEL"
    tar --zstd -xf "$1/model.tar.zst" -C "$MODEL" model.fermion config.json
    model_is_good "$MODEL" || fail "the model did not unpack properly"
}

install_files() {
    local running=no size
    if [ -x "$BIN" ] && "$BIN" status >/dev/null 2>&1; then running=yes; "$BIN" stop; fi
    install -Dm755 "$1/bloodtalk" "$BIN"
    for size in 16 24 32 48 64 128 256 512; do
        install -Dm644 "$1/assets/bloodtalk-$size.png" "$ICONS/${size}x${size}/apps/bloodtalk.png"
    done
    install -Dm644 "$1/assets/bloodtalk.svg" "$ICONS/scalable/apps/bloodtalk.svg"
    mkdir -p "$(dirname "$ENTRY")"
    cat > "$ENTRY" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=Bloodtalk
GenericName=Voice Dictation
Comment=Hold a key, talk, and it types
Exec="$BIN"
Icon=bloodtalk
Terminal=false
Categories=Utility;
Keywords=dictation;speech;transcription;voice;talk;
StartupNotify=false
StartupWMClass=bloodtalk
Actions=stop;

[Desktop Action stop]
Name=Stop dictation
Exec="$BIN" stop
EOF
    refresh_desktop
    if [ "$running" = yes ]; then "$BIN" start; fi
}

main() {
    [ "$(uname -s)-$(uname -m)" = Linux-x86_64 ] || fail "only Linux on x86-64 is supported"
    if [ "${1:-}" = --uninstall ]; then uninstall; return; fi
    need_tools arecord xclip xdotool xprop curl zstd
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT
    if [ "${1:-}" = --build ]; then build_here "$work"; else fetch_release "$work"; fi
    fetch_model "$work"
    install_files "$work"
    echo "installed $("$BIN" version) in $BIN"
    if [ "${XDG_SESSION_TYPE:-}" = wayland ]; then echo "note: this is a Wayland session; Bloodtalk only works fully on X11"; fi
    echo "open Bloodtalk from the applications menu, then hold F9 and talk"
}

main "$@"
