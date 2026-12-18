#!/bin/sh
set -e
SUPPORT="$HOME/Library/Application Support/CommitCompliments"

# Unset hooks path if it points at us
EXISTING=$(git config --global --get core.hooksPath 2>/dev/null || true)
if [ "$EXISTING" = "$SUPPORT/hooks" ]; then
    git config --global --unset core.hooksPath
    echo "Removed global core.hooksPath."
fi

rm -f "/Applications/CommitCompliments.app" 2>/dev/null || true
rm -rf "/Applications/CommitCompliments.app" 2>/dev/null || true
rm -rf "$HOME/Applications/CommitCompliments.app"

echo "App removed. Support files left in $SUPPORT (delete manually if desired)."
