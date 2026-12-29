#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="build/QingYi.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
xcrun swiftc "$@" -target arm64-apple-macosx15.0 -module-cache-path "$PWD/build/cache" -parse-as-library Float.swift -o "$app/Contents/MacOS/Float"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$PWD/$app"
