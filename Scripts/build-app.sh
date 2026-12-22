#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
swift build --configuration release "$@"
binary_directory=$(swift build --configuration release "$@" --show-bin-path)
app="${CLAREIRA_OUTPUT:-$PWD/dist}/Clareira.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/pt_BR.lproj"
cp LICENSE CREDITOS.md "$app/Contents/Resources/"
swift Scripts/Icon.swift "$app/Contents/Resources/Clareira.icns"
swiftc -target "$(uname -m)-apple-macosx14.0" -O -D FAN_HELPER Sources/Clareira/Thermal.swift Sources/Clareira/FanIPC.swift Scripts/FanHelper.swift -o "$app/Contents/MacOS/ClareiraFan"
codesign --force --options runtime --sign - "$app/Contents/MacOS/ClareiraFan"
install -m 755 "$binary_directory/Clareira" "$app/Contents/MacOS/Clareira"

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Clareira</string>
    <key>CFBundleDisplayName</key><string>Clareira</string>
    <key>CFBundleExecutable</key><string>Clareira</string>
    <key>CFBundleIdentifier</key><string>local.clareira.mac</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.5.1</string>
    <key>CFBundleVersion</key><string>12</string>
    <key>CFBundleIconFile</key><string>Clareira.icns</string>
    <key>CFBundleLocalizations</key><array><string>pt-BR</string></array>
    <key>CFBundleDevelopmentRegion</key><string>pt-BR</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSAppleEventsUsageDescription</key><string>O Clareira usa os Eventos do Sistema para verificar se os aplicativos de início de sessão ainda existem.</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

helper_hash=$(/usr/bin/codesign -dv --verbose=4 "$app/Contents/MacOS/ClareiraFan" 2>&1 | /usr/bin/awk -F= '/^CDHash=/{print $2}')
[[ "$helper_hash" =~ ^[a-f0-9]{40}$ ]]
/usr/bin/plutil -replace ClareiraFanHash -string "$helper_hash" "$app/Contents/Info.plist"
/usr/bin/codesign --force --options runtime --sign - "$app"
printf '%s\n' "$app"
