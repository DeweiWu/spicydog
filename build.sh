#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
app_name=$(plutil -extract CFBundleDisplayName raw Info.plist)
executable=$(plutil -extract CFBundleExecutable raw Info.plist)
app="build/$app_name.app"
release_dir=$(cd .. && pwd)
dmg="$release_dir/$executable.dmg"
stage="build/package"
staged_dmg="$stage/$executable.dmg"
mkdir -p build
if ! mkdir "$stage"; then
    echo "无法创建打包目录 $stage，请检查是否有其他构建正在运行。" >&2
    exit 1
fi
trap 'rm -rf -- "$stage"' EXIT

bash Packaging/sparkle.sh
icon_file=$(plutil -extract CFBundleIconFile raw Info.plist)
[[ "$app_name" != */* && -n "$app_name" ]] || exit 1
rm -rf -- "$app"
mkdir -p "$app/Contents/MacOS"
mkdir -p "$app/Contents/Resources"
cp -X "Resources/$icon_file" Resources/SpicyDogMark.png "$app/Contents/Resources/"
cp -RX Resources/en.lproj Resources/zh-Hans.lproj "$app/Contents/Resources/"
cp -X plugins/HN.user.js Resources/HN-preview.webp "$app/Contents/Resources/"
cp -X Info.plist "$app/Contents/Info.plist"
mkdir -p "$app/Contents/Frameworks"
ditto --noextattr build/sparkle/Sparkle.framework "$app/Contents/Frameworks/Sparkle.framework"
cp -X LICENSE "$app/Contents/Resources/SpicyDog-LICENSE.txt"
cp -X BRAND.md "$app/Contents/Resources/SpicyDog-BRAND.md"
cp -X build/sparkle/LICENSE "$app/Contents/Resources/Sparkle-LICENSE.txt"
swiftc -F build/sparkle -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks -target "$(uname -m)-apple-macosx13.0" -module-cache-path build/module-cache -O -parse-as-library Sources/*.swift -o "$app/Contents/MacOS/$executable"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"

mkdir "$stage/volume"
ditto "$app" "$stage/volume/$app_name.app"
# Finder custom icons require FinderInfo. Keep the strictly verified build
# pristine and decorate only the drag-and-drop copy in the image.
display_app="$stage/volume/$app_name.app"
codesign --verify --strict "$display_app"
swift -module-cache-path build/module-cache Packaging/FinderIcon.swift "$display_app" "Resources/$icon_file"
GetFileInfo -a "$display_app" | grep -q C
test -s "$display_app/"$'Icon\r/..namedfork/rsrc'
diff -qr --no-dereference "$app/Contents" "$display_app/Contents"
codesign --verify "$display_app"
ln -s /Applications "$stage/volume/Applications"
# Embed the mounted volume icon and preserve the Finder custom-icon bit.
cp -X "Resources/$icon_file" "$stage/volume/.VolumeIcon.icns"
SetFile -a C "$stage/volume"
hdiutil makehybrid -quiet -hfs -hfs-volume-name "$app_name" \
    -hfs-openfolder "$stage/volume" -o "$stage/volume.dmg" "$stage/volume"
# Check the HFS+ root folder record before compressing the raw image.
python3 - "$stage/volume.dmg" "$app_name" "Resources/$icon_file" <<'CHECK'
import sys, unicodedata
from pathlib import Path
volume = Path(sys.argv[1]).read_bytes()
name = unicodedata.normalize("NFD", sys.argv[2]).encode("utf-16-be")
key = (6 + len(name)).to_bytes(2, "big") + (1).to_bytes(4, "big") + (len(name)//2).to_bytes(2, "big") + name
pos = volume.find(key + b"\x00\x01")
record = pos + len(key)
if pos < 0 or int.from_bytes(volume[record+8:record+12], "big") != 2 or not (volume[record+56] & 4):
    sys.exit("磁盘卷自定义图标标志校验失败")
if ".VolumeIcon.icns".encode("utf-16-be") not in volume or Path(sys.argv[3]).read_bytes() not in volume:
    sys.exit("磁盘卷图标资源校验失败")
CHECK
hdiutil convert -quiet "$stage/volume.dmg" -format UDZO -o "$staged_dmg"
# The Finder icon on the outer file is independent of the volume icon.
swift -module-cache-path build/module-cache Packaging/FinderIcon.swift "$staged_dmg" "Resources/$icon_file"
GetFileInfo -a "$staged_dmg" | grep -q C
test -s "$staged_dmg/..namedfork/rsrc"
hdiutil verify -quiet "$staged_dmg"
key="${SPICYDOG_SIGNING_KEY:-$release_dir/.spicydog-signing/release.key}"
if [[ -f "$key" ]]; then
    bash Packaging/appcast.sh "$key" "$staged_dmg" "$stage"
    mv -f "$stage/feed/appcast.xml" build/appcast.xml
else
    rm -f build/appcast.xml
    echo '未提供发布密钥，仅生成本地安装包。' >&2
fi
mv -f "$staged_dmg" "$dmg"
printf '%s\n' "$dmg"
