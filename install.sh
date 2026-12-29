#!/usr/bin/env bash
# Build Phonon Blood and install it for this user. No sudo, no Python.
#
#   ./install-blood.sh              build, fetch the speech model, install
#   ./install-blood.sh --uninstall  remove the program, icons and model;
#                                   settings and dictations stay
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
BIN="$HOME/.local/bin/phonon-blood"
MODEL="$DATA/phonon-blood/model"
ICONS="$DATA/icons/hicolor"
ENTRY="$DATA/applications/phonon-blood.desktop"
FERMION="$HOME/.cache/fermion/speech/FermionResearch__Phonon-2.5-English/model_phonon25_en_pen2u1125_int6"
ARCHIVE="https://huggingface.co/FermionResearch/Phonon-2.5-English/resolve/main/phonon-2.5-en.bps.tar.zst"
ARCHIVE_SHA=6bd8119ac5a637e5ece0666f5c1e43dbcd99e1c36b3d0ef3ec5f9b58260a9dd4
MODEL_SHA=c57119c0f04756932acc1d60d90506346e3708d69f00e654084acc7fe507fe27

refresh_desktop() {
    update-desktop-database "$DATA/applications" >/dev/null 2>&1 || true
    gtk-update-icon-cache -f -t "$ICONS" >/dev/null 2>&1 || true
}

if [ "${1:-}" = --uninstall ]; then
    if [ -x "$BIN" ]; then "$BIN" stop; "$BIN" autostart off; fi
    rm -f "$BIN" "$ENTRY" "$ICONS"/*/apps/phonon-blood.png "$ICONS/scalable/apps/phonon-blood.svg"
    rm -f "$MODEL/model.fermion" "$MODEL/config.json"
    rmdir "$MODEL" 2>/dev/null || true
    refresh_desktop
    echo "removed; settings and dictations are still there"
    exit
fi

export PATH="$HOME/.blood/bin:$PATH"
missing=()
for tool in blood arecord xclip xdotool xprop curl zstd; do command -v "$tool" >/dev/null || missing+=("$tool"); done
if [ ${#missing[@]} -gt 0 ]; then
    echo "missing: ${missing[*]}" >&2
    echo "blood: https://blood-lang.org  others: sudo apt install alsa-utils xclip xdotool x11-utils libxft-dev libxinerama-dev zstd curl" >&2
    exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Built for this very processor: the fast instructions are most of the speed.
(cd "$HERE/blood-src/phonon" && BLOOD_CPU=native blood build phonon.main -o "$work/phonon-blood" --opt s)

if ! echo "$MODEL_SHA  $MODEL/model.fermion" | sha256sum --status -c 2>/dev/null; then
    mkdir -p "$MODEL"
    if echo "$MODEL_SHA  $FERMION/model.fermion" | sha256sum --status -c 2>/dev/null; then
        # the same file as the Python app's; a hard link takes no extra space
        for f in model.fermion config.json; do cp -lf "$FERMION/$f" "$MODEL/$f" 2>/dev/null || cp -f "$FERMION/$f" "$MODEL/$f"; done
    else
        echo "fetching the speech model (164 MB)"
        curl -fL --progress-bar -o "$work/model.tar.zst" "$ARCHIVE"
        echo "$ARCHIVE_SHA  $work/model.tar.zst" | sha256sum --quiet -c
        tar --zstd -xf "$work/model.tar.zst" -C "$MODEL" model.fermion config.json
    fi
    echo "$MODEL_SHA  $MODEL/model.fermion" | sha256sum --quiet -c
fi

running=no
if [ -x "$BIN" ] && "$BIN" status 2>/dev/null; then running=yes; "$BIN" stop; fi
install -Dm755 "$work/phonon-blood" "$BIN"

for size in 16 24 32 48 64 128 256 512; do
    install -Dm644 "$HERE/assets/phonon-blood-$size.png" "$ICONS/${size}x${size}/apps/phonon-blood.png"
done
install -Dm644 "$HERE/assets/phonon-blood.svg" "$ICONS/scalable/apps/phonon-blood.svg"

mkdir -p "$(dirname "$ENTRY")"
cat > "$ENTRY" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=Phonon Blood
GenericName=Voice Dictation
Comment=Hold a key, speak, and it types
Exec="$BIN"
Icon=phonon-blood
Terminal=false
Categories=Utility;
Keywords=dictation;speech;transcription;voice;phonon;blood;
StartupNotify=false
StartupWMClass=phonon-blood
Actions=stop;

[Desktop Action stop]
Name=Stop dictation
Exec="$BIN" stop
EOF
refresh_desktop
if [ "$running" = yes ]; then "$BIN" start; fi

echo "installed: $BIN ($(du -h --apparent-size "$BIN" | cut -f1))"
echo "open \"Phonon Blood\" from the applications menu, or run: phonon-blood"
