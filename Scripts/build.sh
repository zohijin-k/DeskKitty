#!/bin/bash
# Build an isolated bundle. No writes to Applications, login items or system settings.
set -euo pipefail
cd "$(dirname "$0")/.."
mode="$1"
flags=(-swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path .build/modules)
sources=(Sources/*.swift)
case "$mode" in
  build)
    app=.build/DeskKitty.app
    flags+=(-O)
    ;;
  test|check-build)
    app=.build/DeskKittyChecks.app
    flags+=(-D DESKKITTY_TESTS)
    sources+=(Tests/*.swift)
    ;;
  *) echo "usage: bash Scripts/build.sh build|test|check-build" >&2; exit 2 ;;
esac
mkdir -p .build/modules "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp LICENSE Resources/ARTWORK.md Resources/DeskCats.icns "$app/Contents/Resources/"
if [[ $mode != build ]]; then
  plutil -replace CFBundleIdentifier -string org.deskkitty.checks "$app/Contents/Info.plist"
fi
plutil -lint "$app/Contents/Info.plist"
swiftc "${flags[@]}" -file-prefix-map "$PWD=." "${sources[@]}" -o "$app/Contents/MacOS/DeskKitty"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [[ $mode = test ]]; then
  cd .build
  ./DeskKittyChecks.app/Contents/MacOS/DeskKitty
fi
