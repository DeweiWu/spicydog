#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.11.0
name="Sparkle-$version.tar.xz"
digest=34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e
mkdir -p build
archive="build/$name"
if [[ -z "${SPARKLE_ARCHIVE:-}" && -f "../$name" ]]; then SPARKLE_ARCHIVE="../$name"; fi
tmp=$(mktemp -d build/sdk.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
if [[ ! -f "$archive" ]]; then
    if [[ -f "${SPARKLE_ARCHIVE:-$HOME/Downloads/$name}" ]]; then
        cp -X "${SPARKLE_ARCHIVE:-$HOME/Downloads/$name}" "$tmp/$name"
    else
        curl --proto '=https' --proto-redir '=https' -fsSL --retry 2 \
            "https://github.com/sparkle-project/Sparkle/releases/download/$version/$name" -o "$tmp/$name"
    fi
    echo "$digest  $tmp/$name" | shasum -a 256 -c - >&2
    mv "$tmp/$name" "$archive"
fi
echo "$digest  $archive" | shasum -a 256 -c - >&2
mkdir "$tmp/sdk"
python3 -W ignore::DeprecationWarning -m tarfile -e "$archive" "$tmp/sdk"
test -x "$tmp/sdk/bin/generate_appcast"
codesign --verify --deep --strict "$tmp/sdk/Sparkle.framework"
rm -rf build/sparkle
mv "$tmp/sdk" build/sparkle
