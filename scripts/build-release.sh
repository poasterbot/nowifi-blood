#!/bin/sh
# Build the release artifacts: one macOS arm64 binary + SHA256SUMS.
set -eu
cd "$(dirname "$0")/.."
mkdir -p dist
cp bin/nowifi dist/nowifi-macos-arm64
chmod +x dist/nowifi-macos-arm64
( cd dist && shasum -a 256 nowifi-macos-arm64 > SHA256SUMS )
ls -la dist
cat dist/SHA256SUMS
