#!/bin/bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
mkdir -p .build
station_target="$(uname -m)-apple-macosx13.0"
xcrun swiftc -O -whole-module-optimization -target "$station_target" -module-cache-path "$PWD/.build/ModuleCache" \
    Sources/TideStation/{Project,Synthesis,WaveFile,LiveAudio,Studio}.swift Tests/Checks.swift \
    -o .build/TideStationChecks
.build/TideStationChecks
