#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
bash Packaging/sparkle.sh
swiftc -F build/sparkle -framework Sparkle -Xlinker -rpath -Xlinker "$PWD/build/sparkle" -module-cache-path build/module-cache $(find Sources -name '*.swift' ! -name App.swift) Tests/WebSessionTests.swift -o "$tmp/check"
"$tmp/check"
