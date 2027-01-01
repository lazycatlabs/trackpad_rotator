#!/bin/zsh
# Compiles the app's sources (minus its @main) with check-edge-sliders.swift and runs the checks. Ticks have their own.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
xcrun clang -Wall -Wextra Scripts/check-ticks.c -framework CoreFoundation -framework IOKit -o "$OUT/check-ticks"
"$OUT/check-ticks"
xcrun clang -c Sources/Engine/MTBridge.c -o "$OUT/MTBridge.o" -fobjc-arc
xcrun swiftc -swift-version 6 -parse-as-library -import-objc-header Sources/Engine/MTBridge.h \
    Sources/*/*.swift Scripts/check-edge-sliders.swift "$OUT/MTBridge.o" -o "$OUT/check"
"$OUT/check"
