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
app="$PWD/.build/Flow.app"
resources="Flow_Flow.bundle"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$binary_directory/Flow" "$app/Contents/MacOS/Flow"
install -m 644 Packaging/Info.plist "$app/Contents/Info.plist"
ditto "$binary_directory/$resources" "$app/Contents/Resources/$resources"

icon_work=$(mktemp -d "$PWD/.build/flow-icon.XXXXXXXX")
trap 'rm -rf "$icon_work"' EXIT
iconset="$icon_work/Flow.iconset"
mkdir "$iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Packaging/FlowLogo.png --out "$iconset/icon_${size}x${size}.png" >/dev/null
    retina_size=$((size * 2))
    sips -z "$retina_size" "$retina_size" Packaging/FlowLogo.png \
        --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns -o "$app/Contents/Resources/Flow.icns" "$iconset"

codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
