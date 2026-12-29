#!/usr/bin/env bash
# Builds the release files into dist/: one archive per processor family.
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(sed -nE 's/^ *version: "(.*)"/\1/p' package.blood)"
rm -rf dist && mkdir dist
for pair in avx512:icelake-server avx2:x86-64-v3; do
    name="bloodtalk-$version-linux-x86_64-${pair%%:*}"
    mkdir "dist/$name"
    BLOOD_CPU="${pair##*:}" blood build phonon.main -o "dist/$name/bloodtalk" --opt s
    cp -R assets LICENSE README.md "dist/$name/"
    tar -C dist --owner=0 --group=0 -czf "dist/$name.tar.gz" "$name"
done
(cd dist && sha256sum ./*.tar.gz | sed 's# \./# #' > SHA256SUMS && cat SHA256SUMS)
