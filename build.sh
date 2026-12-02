#!/bin/bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
mkdir -p .build dist
station_stage=$(mktemp -d "$PWD/.build/package.XXXXXX")
station_app="$station_stage/潮序.app"
station_destination="$PWD/dist/潮序.app"
station_cache="$PWD/.build/ModuleCache"
station_target="$(uname -m)-apple-macosx13.0"

finish() {
    if [[ -d "$station_stage/previous.app" && ! -e "$station_destination" ]]; then
        mv -- "$station_stage/previous.app" "$station_destination"
    fi
    rm -rf -- "$station_stage"
}
trap finish EXIT

mkdir -p "$station_app/Contents/MacOS" "$station_app/Contents/Resources"
xcrun swiftc -O -whole-module-optimization -module-name TideStation -target "$station_target" \
    -module-cache-path "$station_cache" Sources/TideStation/*.swift \
    -o "$station_app/Contents/MacOS/TideStation"

xcrun swiftc -O -target "$station_target" -module-cache-path "$station_cache" \
    Tools/DrawIcon.swift -o "$station_stage/draw-icon"
"$station_stage/draw-icon" "$station_stage/Tidewheel.icns" "$station_stage/Tidewheel.png"
cp -- "$station_stage/Tidewheel.icns" "$station_app/Contents/Resources/Tidewheel.icns"
cp -- Tools/Info.plist "$station_app/Contents/Info.plist"
codesign --force --sign - "$station_app"
codesign --verify --strict "$station_app"

if [[ -e "$station_destination" ]]; then
    mv -- "$station_destination" "$station_stage/previous.app"
fi
mv -- "$station_app" "$station_destination"
mv -- "$station_stage/Tidewheel.icns" "$station_stage/Tidewheel.png" "$PWD/dist/"
printf '%s\n' "$station_destination"
