#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git init -q "$tmp/repo"
cat > "$tmp/repo/example.user.js" <<'JS'
// ==UserScript==
// @name Tasks
// @version 1.10
// @url https://example.com/tasks
// @match https://example.com/tasks*
// ==/UserScript==
console.log("hello")
JS
sed 's/console.log.*/const =/' "$tmp/repo/example.user.js" > "$tmp/repo/broken.user.js"
git -C "$tmp/repo" add .
git -C "$tmp/repo" -c user.name=Test -c user.email=test@example.org -c commit.gpgsign=false commit -qm example
git clone -q --bare "$tmp/repo" "$tmp/bare"
bash Packaging/sparkle.sh
swiftc -F build/sparkle -framework Sparkle -Xlinker -rpath -Xlinker "$PWD/build/sparkle" -module-cache-path build/module-cache $(find Sources -name '*.swift' ! -name App.swift) Tests/RepositoryTests.swift -o "$tmp/check"
for cert in one two; do
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$tmp/$cert.key" -outform DER -out "$tmp/$cert" -days 1 -subj /CN=localhost 2>/dev/null
done
SPICYDOG_TEST_CERTS="$tmp" "$tmp/check" "$tmp/bare"
