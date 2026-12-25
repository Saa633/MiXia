#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/MiXia.iconset
if [ Sources/Glass.swift -nt build/MiXia.icns ] || [ Sources/Skin.swift -nt build/MiXia.icns ] || [ ! -f build/MiXia.icns ] || [ Sources/Style.swift -nt build/MiXia.icns ] || [ Tools/Icon.swift -nt build/MiXia.icns ]; then
    swiftc Sources/Skin.swift Sources/Glass.swift Sources/Style.swift Tools/Icon.swift -o build/icon
    build/icon
    iconutil -c icns build/MiXia.iconset -o build/MiXia.icns
fi
dest="密匣.app"
mkdir -p "$dest/Contents/MacOS" "$dest/Contents/Resources"
swiftc -swift-version 6 -target "$(uname -m)-apple-macosx14.0" -O Sources/*.swift -o build/MiXia
cp Info.plist "$dest/Contents/Info.plist"
plutil -lint "$dest/Contents/Info.plist"
cp build/MiXia.icns "$dest/Contents/Resources/MiXia.icns"
ditto Resources/Dials "$dest/Contents/Resources/Dials"
mv build/MiXia "$dest/Contents/MacOS/MiXia"
codesign --force --sign - --options runtime --timestamp=none --entitlements MiXia.entitlements "$dest"
codesign --verify --strict --verbose=2 "$dest"
echo "$dest"
