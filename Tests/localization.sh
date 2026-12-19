#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
app="$tmp/Test.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
cp Info.plist "$app/"
cp -R Resources/*.lproj "$app/Resources/"
cat >"$tmp/main.swift" <<'SWIFT'
import Foundation

let english = CommandLine.arguments[1] == "en"
let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
print(Bundle.main.preferredLocalizations, name ?? "", L("通用"))
precondition(name == (english ? "SpicyDog" : "辣狗"))
precondition(L("通用") == (english ? "General" : "通用"))
precondition(L("加载失败 · %1$@", "100%") == (english ? "Couldn’t load · 100%" : "加载失败 · 100%"))
SWIFT
swiftc -module-cache-path build/module-cache Sources/Localization.swift "$tmp/main.swift" -o "$app/MacOS/SpicyDog"
for lang in en zh-Hans; do
    "$app/MacOS/SpicyDog" "$lang" -AppleLanguages "($lang)"
done
python3 - <<'PY'
import json
import pathlib
import re
import subprocess

source = '\n'.join(path.read_text() for path in pathlib.Path("Sources").glob("*.swift"))
keys = set(map(json.loads, re.findall(r'\bL\(("(?:[^"\\]|\\.)*")', source)))
table = json.loads(subprocess.check_output([
    "plutil", "-convert", "json", "-o", "-", "Resources/en.lproj/Localizable.strings"
]))
assert keys == table.keys(), keys.symmetric_difference(table)
for key, value in table.items():
    assert value and not re.search(r'[\u4e00-\u9fff]', value), key
    assert sorted(re.findall(r'%\d+\$@', key)) == sorted(re.findall(r'%\d+\$@', value)), key
print(f"Verified {len(keys)} translations and format arguments")
PY
