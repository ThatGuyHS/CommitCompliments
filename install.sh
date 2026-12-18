#!/bin/sh
set -e
cd "$(dirname "$0")"

ROOT="$(pwd)"
APP_SRC="$ROOT/build/CommitCompliments.app"
SUPPORT="$HOME/Library/Application Support/CommitCompliments"
APPS_DIR="/Applications"

if [ ! -d "$APP_SRC" ]; then
    echo "Build first: ./build.sh"
    exit 1
fi

# Try /Applications, fall back to ~/Applications
if ! touch "$APPS_DIR/.cc_write_test" 2>/dev/null; then
    APPS_DIR="$HOME/Applications"
    mkdir -p "$APPS_DIR"
else
    rm -f "$APPS_DIR/.cc_write_test"
fi
APP_DEST="$APPS_DIR/CommitCompliments.app"

echo "Installing app to $APP_DEST"
rm -rf "$APP_DEST"
cp -R "$APP_SRC" "$APP_DEST"

# Set up support dir
mkdir -p "$SUPPORT/bin" "$SUPPORT/hooks"

# Copy CLI binary
cp -f "$ROOT/build/git-compliment" "$SUPPORT/bin/git-compliment"
chmod +x "$SUPPORT/bin/git-compliment"

# Copy default compliments if not present
if [ ! -f "$SUPPORT/compliments.json" ]; then
    cp "$ROOT/Resources/compliments.json" "$SUPPORT/compliments.json"
fi

# Default config
if [ ! -f "$SUPPORT/config.json" ]; then
    cat > "$SUPPORT/config.json" <<'EOF'
{
  "notificationEnabled" : true,
  "voiceEnabled" : false,
  "voiceName" : "Samantha"
}
EOF
fi

# Write the post-commit hook (chains to local repo hook if present)
cat > "$SUPPORT/hooks/post-commit" <<'EOF'
#!/bin/sh
# CommitCompliments post-commit hook
GIT_DIR=$(git rev-parse --git-dir 2>/dev/null)
if [ -n "$GIT_DIR" ] && [ -x "$GIT_DIR/hooks/post-commit" ]; then
    "$GIT_DIR/hooks/post-commit" "$@"
fi
BIN="$HOME/Library/Application Support/CommitCompliments/bin/git-compliment"
if [ -x "$BIN" ]; then
    COMMIT=$(git rev-parse HEAD 2>/dev/null)
    MSG=$(git log -1 --pretty=%s 2>/dev/null)
    REPO=$(basename "$(git rev-parse --show-toplevel 2>/dev/null)")
    "$BIN" "$COMMIT" "$MSG" "$REPO" >/dev/null 2>&1 &
fi
exit 0
EOF
chmod +x "$SUPPORT/hooks/post-commit"

# Set global core.hooksPath (warn if overwriting a custom one)
EXISTING=$(git config --global --get core.hooksPath 2>/dev/null || true)
if [ -n "$EXISTING" ] && [ "$EXISTING" != "$SUPPORT/hooks" ]; then
    echo "warning: replacing existing global core.hooksPath ($EXISTING)"
fi
git config --global core.hooksPath "$SUPPORT/hooks"

echo ""
echo "Installed:"
echo "  App:       $APP_DEST"
echo "  Hook dir:  $SUPPORT/hooks"
echo "  CLI:       $SUPPORT/bin/git-compliment"
echo ""
echo "Open the app:  open \"$APP_DEST\""
echo "Test it:       cd /tmp && mkdir cc-test && cd cc-test && git init -q && touch f && git add f && git commit -m 'first'"
