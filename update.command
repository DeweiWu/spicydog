#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bash build.sh

app_name=$(plutil -extract CFBundleDisplayName raw Info.plist)
executable=$(plutil -extract CFBundleExecutable raw Info.plist)
bundle_id=$(plutil -extract CFBundleIdentifier raw Info.plist)
target="/Applications/$app_name.app"
legacy=/Applications/MacNotchTools.app
pattern="^${target%.app}[.]app/Contents/MacOS/$executable( |$)"

previous="$target"
previous_pattern="$pattern"
if [[ -e "$legacy" || -L "$legacy" ]]; then
    if [[ -e "$target" || -L "$target" ]]; then
        echo '「应用程序」中同时存在辣狗和旧版，请先移走旧版再更新。' >&2
        exit 1
    fi
    previous="$legacy"
    previous_pattern='^/Applications/MacNotchTools[.]app/Contents/MacOS/MacNotchTools( |$)'
fi

if [[ -e "$previous" || -L "$previous" ]]; then
    if [[ -L "$previous" || "$(plutil -extract CFBundleIdentifier raw "$previous/Contents/Info.plist")" != "$bundle_id" ]]; then
        echo "无法确认现有应用的身份，已停止更新：$previous" >&2
        exit 1
    fi
fi

stage=$(mktemp -d "/Applications/.$executable.XXXXXX")
new="$stage/$app_name.app"
old="$stage/previous.app"
installed=false
stopped=false
running() {
    pgrep -u "$(id -u)" -f "$1" >/dev/null
}
finish() {
    result=$?
    trap - EXIT
    if (( result != 0 )); then
        if $installed; then mv "$target" "$stage/failed.app"; fi
        if [[ -d "$old" ]]; then mv "$old" "$previous"; fi
        if $stopped; then open "$previous"; fi
    fi
    rm -rf -- "$stage"
    exit "$result"
}
trap finish EXIT

ditto "build/$app_name.app" "$new"
codesign --verify --strict "$new"
if [[ -d "$previous" ]]; then
    if running "$previous_pattern"; then
        pkill -TERM -u "$(id -u)" -f "$previous_pattern"
        for attempt in {1..50}; do
            if ! running "$previous_pattern"; then break; fi
            sleep 0.1
        done
        if running "$previous_pattern"; then echo '旧进程未退出，已停止更新'; exit 1; fi
        stopped=true
    fi
    mv "$previous" "$old"
fi
mv "$new" "$target"
installed=true
open "$target"
for attempt in {1..50}; do
    if running "$pattern"; then
        echo "$app_name 已更新并启动"
        exit 0
    fi
    sleep 0.1
done
echo "$app_name 启动失败，正在恢复旧版。" >&2
exit 1
