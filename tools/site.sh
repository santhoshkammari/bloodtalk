#!/usr/bin/env bash
# Puts the website together in dist/site. The moving picture is Blood code,
# compiled to WebAssembly together with the app's own mel.blood.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf dist/site dist/paint
mkdir -p dist/site dist/paint/src/modules
cp site/blood/package.blood dist/paint/
cp site/blood/src/paint.blood dist/paint/src/
cp src/modules/mel.blood dist/paint/src/modules/
cp -R site/public/. dist/site/
cp assets/bloodtalk.svg docs/history.png docs/settings.png dist/site/
(cd dist/paint && blood test && blood build phonon.paint --target wasm32-unknown-unknown --emit cdylib --opt s -o ../site/paint.wasm)
