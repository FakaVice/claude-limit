#!/bin/sh
# Compila, instala en ~/Applications, copia los scripts y reinicia la app.
set -e
cd "$(dirname "$0")"
# Se compila fuera de iCloud: sus metadatos hacen fallar la firma.
BUILD="$(mktemp -d)"
APP="$BUILD/Claude Limit.app"
SUPPORT="$HOME/Library/Application Support/ClaudeUsage"
PLIST="$HOME/Library/LaunchAgents/local.claude-usage-menubar.plist"

mkdir -p "$APP/Contents/MacOS" "$SUPPORT"
cp Info.plist "$APP/Contents/"
swiftc -O -swift-version 5 *.swift -o "$APP/Contents/MacOS/ClaudeLimit"
mkdir -p "$APP/Contents/Resources"
"$APP/Contents/MacOS/ClaudeLimit" --icon "$BUILD/AppIcon.iconset"
iconutil -c icns "$BUILD/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"

cp hooks/*.py "$SUPPORT/"

# El arranque automático no debe abrir el dashboard.
[ -f "$PLIST" ] && plutil -replace ProgramArguments -json "[\"$HOME/Applications/Claude Limit.app/Contents/MacOS/ClaudeLimit\",\"--background\"]" "$PLIST"

launchctl bootout "gui/$(id -u)/local.claude-usage-menubar" 2>/dev/null || true
rm -rf "$HOME/Applications/ClaudeUsage.app" "$HOME/Applications/Claude Limit.app"
mkdir -p "$HOME/Applications"
cp -R "$APP" "$HOME/Applications/"
sleep 1
if [ -f "$PLIST" ]; then
    launchctl bootstrap "gui/$(id -u)" "$PLIST"
else
    open "$HOME/Applications/Claude Limit.app"
fi
