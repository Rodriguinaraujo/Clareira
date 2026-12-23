#!/bin/bash
# Run after build-dmg.sh on the maintainer's Mac only.
set -euo pipefail
cd "$(dirname "$0")/.."
tools="$PWD/.build/artifacts/sparkle/Sparkle/bin"
version=$(sed -n 's/.*CFBundleShortVersionString<\/key><string>\([^<]*\).*/\1/p' Scripts/build-app.sh)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
image="Clareira-$version-arm64.dmg"
account=local.clareira.mac
plist="dist/$version/Clareira.app/Contents/Info.plist"
[[ "$("$tools/generate_keys" --account "$account" -p)" == "$(plutil -extract SUPublicEDKey raw "$plist")" ]]
(cd dist && shasum -a 256 -c "$image.sha256")
stage=$(mktemp -d "$PWD/.build/feed.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
cp "dist/$image" "$stage/"
prefix="https://github.com/Rodriguinaraujo/Clareira/releases/download/v$version/"
"$tools/generate_appcast" --account "$account" --maximum-deltas 0 --download-url-prefix "$prefix" "$stage"
feed="$stage/appcast.xml"
grep -Fq "$prefix$image" "$feed"
grep -Fq '<sparkle:bundleIdentifier>local.clareira.mac</sparkle:bundleIdentifier>' "$feed"
"$tools/sign_update" --account "$account" --verify "$feed"
signature=$(xmllint --xpath 'string(//enclosure/@*[local-name()="edSignature"])' "$feed")
"$tools/sign_update" --account "$account" --verify "dist/$image" "$signature"
# Sign the actual packaged app, not an unrelated copy in the build directory.
mkdir "$stage/mount"
hdiutil attach -readonly -nobrowse -mountpoint "$stage/mount" "$stage/$image" >/dev/null
trap 'hdiutil detach "$stage/mount" && rm -rf "$stage"' EXIT
app="$stage/mount/Clareira.app"
codesign --verify --deep --strict "$app"
[[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == local.clareira.mac ]]
[[ "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" == "$version" ]]
client=$(codesign -dv --verbose=4 "$app" 2>&1 | awk -F= '/^CDHash=/{print $2}')
[[ "$client" == "$(codesign -dv --verbose=4 "dist/$version/Clareira.app" 2>&1 | awk -F= '/^CDHash=/{print $2}')" ]]
hdiutil detach "$stage/mount" >/dev/null
trap 'rm -rf "$stage"' EXIT
swiftc -module-cache-path .build/module-cache Sources/Clareira/FanTrust.swift Scripts/FanSignature.swift -o "$stage/fan-signature"
"$stage/fan-signature" "$client" --message > "$stage/message"
"$tools/sign_update" --account "$account" -p "$stage/message" > "$stage/ClareiraFan.sig"
"$stage/fan-signature" "$client" "$stage/ClareiraFan.sig"
mv "$stage/ClareiraFan.sig" "dist/$version/ClareiraFan.sig"
mv "$feed" "dist/$version/appcast.xml"
echo "Release v$version: dist/$image, dist/$image.sha256, dist/$version/appcast.xml, dist/$version/ClareiraFan.sig"
