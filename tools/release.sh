#!/usr/bin/env bash
# Builds the release files into dist/: one archive + one .deb per processor family.
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(sed -nE 's/^ *version: "(.*)"/\1/p' package.blood)"
rm -rf dist && mkdir dist

for pair in avx512:icelake-server avx2:x86-64-v3; do
    arch_flag="${pair%%:*}"
    blood_cpu="${pair##*:}"
    name="bloodtalk-$version-linux-x86_64-$arch_flag"

    # Build binary
    mkdir -p "dist/$name"
    BLOOD_CPU="$blood_cpu" blood build phonon.main -o "dist/$name/bloodtalk" --opt s
    cp -R assets LICENSE README.md "dist/$name/"
    tar -C dist --owner=0 --group=0 -czf "dist/$name.tar.gz" "$name"

    # Build .deb
    deb_dir="dist/deb-$arch_flag"
    mkdir -p "$deb_dir/DEBIAN"
    mkdir -p "$deb_dir/usr/bin"
    mkdir -p "$deb_dir/usr/share/doc/bloodtalk"
    mkdir -p "$deb_dir/usr/share/applications"
    mkdir -p "$deb_dir/usr/share/icons/hicolor/scalable/apps"

    # Copy files
    cp "dist/$name/bloodtalk" "$deb_dir/usr/bin/bloodtalk"
    cp LICENSE README.md "$deb_dir/usr/share/doc/bloodtalk/"
    cp assets/bloodtalk.svg "$deb_dir/usr/share/icons/hicolor/scalable/apps/"

    # Desktop entry
    cat > "$deb_dir/usr/share/applications/bloodtalk.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Bloodtalk
Comment=Fast speech to text, hold a key and talk
Exec=bloodtalk
Icon=bloodtalk
Terminal=false
Categories=Utility;AudioVideo;
Keywords=speech;dictation;voice;
EOF

    # Control file
    cat > "$deb_dir/DEBIAN/control" <<EOF
Package: bloodtalk
Version: $version
Architecture: amd64
Maintainer: Santhosh Kammari <santhoshkammari@users.noreply.github.com>
Description: Fast speech to text for Linux. Hold a key, talk, it types.
 Bloodtalk is a native Linux application for fast, local speech-to-text
 dictation. Hold a configurable key (default F9), speak, and your words
 appear in any application. No cloud, no account, no Python.
Section: utils
Priority: optional
EOF

    # Build deb
    dpkg-deb --build --root-owner-group "$deb_dir" "dist/bloodtalk_${version}_amd64-$arch_flag.deb"
    rm -rf "$deb_dir"
done

# Checksums
cd dist
sha256sum ./*.tar.gz ./*.deb | sed 's# \./# #' > SHA256SUMS
cat SHA256SUMS