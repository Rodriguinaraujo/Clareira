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
mv "$feed" "dist/$version/appcast.xml"
echo "Release v$version: dist/$image, dist/$image.sha256, dist/$version/appcast.xml"
