#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n 's/.*CFBundleShortVersionString<\/key><string>\([^<]*\).*/\1/p' Scripts/build-app.sh)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
export CLAREIRA_OUTPUT="$PWD/dist/$version"
app="$CLAREIRA_OUTPUT/Clareira.app"
if [[ "${1:-}" != "--package-only" ]]; then
    ./Scripts/build-app.sh "$@"
fi
test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = "$version"
codesign --verify --deep --strict "$app"
arch=$(lipo -archs "$app/Contents/MacOS/Clareira")
image="Clareira-$version-$arch.dmg"
stage=$(mktemp -d "$PWD/.build/package.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/content"
ditto "$app" "$stage/content/Clareira.app"
ln -s /Applications "$stage/content/Aplicativos"
cp Scripts/Instalar.txt "$stage/content/Como instalar.txt"
hdiutil create -srcfolder "$stage/content" -volname "Clareira $version" -fs HFS+ -format UDZO "$stage/$image"
hdiutil verify "$stage/$image"
mv "$stage/$image" "dist/$image"
cd dist
shasum -a 256 "$image" > "$image.sha256"
printf '%s\n' "$PWD/$image"
