#!/bin/zsh
# Compiles the app's sources (minus its @main) with check-edge-sliders.swift and runs the checks.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
xcrun clang -c Sources/Engine/MTBridge.c -o "$OUT/MTBridge.o" -fobjc-arc
xcrun swiftc -swift-version 6 -parse-as-library -import-objc-header Sources/Engine/MTBridge.h \
    Sources/*/*.swift Scripts/check-edge-sliders.swift "$OUT/MTBridge.o" -o "$OUT/check"
"$OUT/check"
