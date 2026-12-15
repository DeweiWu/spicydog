#!/bin/bash
set -euo pipefail
key=$1
image=$2
feed="$3/feed"
mkdir "$feed"
sparkle_sign() {
    base64 -i "$key" | build/sparkle/bin/sign_update --ed-key-file - "$@"
}
signature=$(sparkle_sign -p "$image")
sparkle_sign --verify "$image" "$signature"
python3 - "$feed/appcast.xml" "$image" "$signature" <<'PY'
import os, plistlib, sys, xml.etree.ElementTree as ET
from email.utils import formatdate
xml, image, signature = sys.argv[1:]
with open('Info.plist','rb') as f:
    info = plistlib.load(f)
version = info['CFBundleShortVersionString']
base, suffix, rest = info['SUFeedURL'].partition('latest/download/appcast.xml')
if not suffix or rest or not base.startswith('https://'):
    sys.exit('Invalid GitHub feed URL')
url = f'{base}download/v{version}/SpicyDog.dmg'
rss = ET.Element('rss', version='2.0', attrib={'xmlns:sparkle':'http://www.andymatuschak.org/xml-namespaces/sparkle'})
channel = ET.SubElement(rss, 'channel')
ET.SubElement(channel, 'title').text = 'SpicyDog'
ET.SubElement(channel, 'sparkle:bundleIdentifier').text = info['CFBundleIdentifier']
item = ET.SubElement(channel, 'item')
ET.SubElement(item, 'title').text = '辣狗 ' + version
ET.SubElement(item, 'pubDate').text = formatdate(usegmt=True)
ET.SubElement(item, 'sparkle:version').text = info['CFBundleVersion']
ET.SubElement(item, 'sparkle:shortVersionString').text = version
ET.SubElement(item, 'sparkle:minimumSystemVersion').text = info['LSMinimumSystemVersion']
if os.getenv('SPICYDOG_NOTES'):
    ET.SubElement(item, 'description', {'sparkle:format':'markdown'}).text = os.environ['SPICYDOG_NOTES']
ET.SubElement(item, 'enclosure', {'url':url, 'length':str(os.stat(image).st_size),
    'type':'application/octet-stream', 'sparkle:edSignature':signature})
ET.ElementTree(rss).write(xml, encoding='utf-8', xml_declaration=True)
ET.parse(xml)
PY
sparkle_sign "$feed/appcast.xml"
sparkle_sign --verify "$feed/appcast.xml"
swift -module-cache-path build/module-cache Packaging/Verify.swift "$image" "$signature"
