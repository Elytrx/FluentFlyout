#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
configuration="${1:-release}"

case "$configuration" in
    debug|release) ;;
    *) printf 'Usage: %s [debug|release]\n' "$0" >&2; exit 2 ;;
esac

swift build --configuration "$configuration" >&2
binary_directory="$(swift build --configuration "$configuration" --show-bin-path)"
app="$PWD/.build/FluentFlyout.app"
mkdir -p "$app/Contents/MacOS"
install -m 755 "$binary_directory/FluentFlyout" "$app/Contents/MacOS/FluentFlyout"
install -m 644 Packaging/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
