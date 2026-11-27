#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "$0")/.." && pwd)"
build="$project/build"
name="本地文档转换.app"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
mkdir -p "$build"
stage="$(mktemp -d "$build/.app-stage.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT

bundle="$stage/$name"
contents="$bundle/Contents"
converter="$contents/Resources/Converter"
mkdir -p "$contents/MacOS" "$converter/core" "$converter/engines" "$converter/templates" "$stage/module-cache"
cp "$project/app/Info.plist" "$contents/Info.plist"
cp "$project/1.py" "$converter/"
cp "$project/"core/*.py "$converter/core/"
cp "$project/"engines/*.py "$project/"engines/*.lua "$converter/engines/"
cp "$project/templates/default_homework.docx" "$converter/templates/"

for architecture in arm64 x86_64; do
    xcrun --sdk macosx swiftc -O -sdk "$sdk" -target "$architecture-apple-macosx13.0" \
        -module-cache-path "$stage/module-cache" "$project/"app/*.swift \
        -o "$stage/DocumentConverter-$architecture"
done
xcrun lipo -create "$stage/DocumentConverter-arm64" "$stage/DocumentConverter-x86_64" \
    -output "$contents/MacOS/DocumentConverter"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"

if [[ -e "$build/$name" ]]; then
    mv "$build/$name" "$stage/previous.app"
fi
if ! mv "$bundle" "$build/$name"; then
    if [[ -e "$stage/previous.app" ]]; then
        mv "$stage/previous.app" "$build/$name"
    fi
    exit 1
fi
printf '%s\n' "$build/$name"
