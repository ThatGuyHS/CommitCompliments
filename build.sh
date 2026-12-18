#!/bin/sh
set -e
cd "$(dirname "$0")"

ROOT="$(pwd)"
BUILD="$ROOT/build"
APP="$BUILD/CommitCompliments.app"

rm -rf "$BUILD"
mkdir -p "$BUILD" "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "Compiling CLI (git-compliment)..."
swiftc -O -o "$BUILD/git-compliment" "$ROOT/Sources/CLI/main.swift"

echo "Compiling SwiftUI app..."
swiftc -O \
    -parse-as-library \
    -framework AppKit \
    -framework SwiftUI \
    -framework Foundation \
    -o "$APP/Contents/MacOS/CommitCompliments" \
    "$ROOT/Sources/App/main.swift"

echo "Assembling .app bundle..."
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/compliments.json" "$APP/Contents/Resources/compliments.json"
cp "$BUILD/git-compliment" "$APP/Contents/Resources/git-compliment"
chmod +x "$APP/Contents/Resources/git-compliment"
chmod +x "$APP/Contents/MacOS/CommitCompliments"

# Ad-hoc codesign so SwiftUI / AppKit are happy
codesign --force --deep --sign - "$APP" 2>/dev/null || true

echo ""
echo "Built: $APP"
echo "CLI:   $BUILD/git-compliment"
