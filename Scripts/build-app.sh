#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
swift build --configuration release "$@"
binary_directory=$(swift build --configuration release "$@" --show-bin-path)
app="${CLAREIRA_OUTPUT:-$PWD/dist}/Clareira.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/pt.lproj" "$app/Contents/Resources/en.lproj"
printf '%s\n' '"NSAppleEventsUsageDescription" = "O Clareira usa os Eventos do Sistema para verificar se os aplicativos de início de sessão ainda existem.";' > "$app/Contents/Resources/pt.lproj/InfoPlist.strings"
printf '%s\n' '"NSAppleEventsUsageDescription" = "Clareira uses System Events to check whether login items still exist.";' > "$app/Contents/Resources/en.lproj/InfoPlist.strings"
cp Sources/Clareira/English.strings LICENSE CREDITOS.md "$app/Contents/Resources/"
ditto "$binary_directory/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
cp .build/artifacts/sparkle/Sparkle/LICENSE "$app/Contents/Resources/Sparkle-LICENSE"
agent="$app/Contents/Helpers/ClareiraUpdate.app"
mkdir -p "$agent/Contents/MacOS"
install -m 755 "$binary_directory/ClareiraUpdate" "$agent/Contents/MacOS/ClareiraUpdate"
cat > "$agent/Contents/Info.plist" <<'AGENT'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.clareira.mac.update</string>
<key>CFBundleName</key><string>Clareira Update</string>
<key>CFBundleExecutable</key><string>ClareiraUpdate</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleLocalizations</key><array><string>pt-BR</string><string>en</string></array>
<key>LSUIElement</key><true/>
</dict></plist>
AGENT
codesign --force --sign - "$agent"
swift Scripts/Icon.swift "$app/Contents/Resources/Clareira.icns"
swiftc -target "$(uname -m)-apple-macosx14.0" -O -D FAN_HELPER Sources/Clareira/Thermal.swift Sources/Clareira/FanIPC.swift Sources/Clareira/FanTrust.swift Scripts/FanBroker.swift Scripts/FanHelper.swift -o "$app/Contents/MacOS/ClareiraFan"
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
    <key>CFBundleShortVersionString</key><string>0.5.4</string>
    <key>CFBundleVersion</key><string>15</string>
    <key>SUFeedURL</key><string>https://github.com/Rodriguinaraujo/Clareira/releases/latest/download/appcast.xml</string>
    <key>SUPublicEDKey</key><string>g6iB8EtpuPKRrKDQO+1pLyu6beH1kyxjx6XVjegqBJ4=</string>
    <key>SUEnableAutomaticChecks</key><false/>
    <key>SUAllowsAutomaticUpdates</key><false/>
    <key>SURequireSignedFeed</key><true/>
    <key>SURequireFeedBundleIdentifier</key><true/>
    <key>SUVerifyUpdateBeforeExtraction</key><true/>
    <key>SUAllowsPackageUpdates</key><false/>
    <key>CFBundleIconFile</key><string>Clareira.icns</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>pt</string></array>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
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
