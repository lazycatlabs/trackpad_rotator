#!/bin/zsh
# Packs an app into a styled DMG: background, app on the left, Applications shortcut on the right.
# Usage: Scripts/make-dmg.sh <path/to/Trackpad Rotator.app> <output.dmg>
# Finder lays the window out, so the first run asks to let Terminal control Finder.
set -euo pipefail

# Resolve the paths against the caller's directory before moving to the repository root.
APP=${1:A}
DMG=${2:A}
cd "$(dirname "$0")/.."

VOLUME="Trackpad Rotator"
WORK=$(mktemp -d)
trap 'hdiutil detach "/Volumes/$VOLUME" -quiet 2>/dev/null || true; rm -rf "$WORK"' EXIT

mkdir -p "$WORK/src/.background"
cp -R "$APP" "$WORK/src/"
ln -s /Applications "$WORK/src/Applications"
xcrun swift Scripts/make-dmg-background.swift Resources/AppIcon-1024.png "$WORK/bg.png" 1
xcrun swift Scripts/make-dmg-background.swift Resources/AppIcon-1024.png "$WORK/bg@2x.png" 2
tiffutil -cathidpicheck "$WORK/bg.png" "$WORK/bg@2x.png" -out "$WORK/src/.background/background.tiff" 2>/dev/null

hdiutil detach "/Volumes/$VOLUME" -quiet 2>/dev/null || true
hdiutil create -volname "$VOLUME" -srcfolder "$WORK/src" -fs HFS+ -format UDRW -ov "$WORK/rw.dmg" -quiet
hdiutil attach "$WORK/rw.dmg" -readwrite -noverify -noautoopen -quiet

# Window is 660×460 of content; bounds include the 28 pt title bar.
osascript <<EOF
tell application "Finder"
    tell disk "$VOLUME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set bounds of container window to {200, 120, 860, 608}
        set opts to icon view options of container window
        set arrangement of opts to not arranged
        set icon size of opts to 112
        set text size of opts to 13
        set background picture of opts to file ".background:background.tiff"
        set position of item "$(basename "$APP")" to {180, 250}
        set position of item "Applications" to {480, 250}
        -- Park hidden items off-window for people who show hidden files.
        repeat with dotItem in {".background", ".fseventsd"}
            try
                set position of item dotItem to {900, 900}
            end try
        end repeat
        close
        open
        set pathbar visible of container window to false
        set bounds of container window to {200, 120, 860, 608}
        update without registering applications
        delay 2
        close
    end tell
end tell
EOF

chmod -Rf go-w "/Volumes/$VOLUME" || true
sync
hdiutil detach "/Volumes/$VOLUME" -quiet
hdiutil convert "$WORK/rw.dmg" -format UDZO -imagekey zlib-level=9 -ov -o "$DMG" -quiet
