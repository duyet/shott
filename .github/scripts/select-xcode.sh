#!/bin/sh
# Selects the newest released Xcode 27 or later on the runner. Betas and release candidates are
# skipped, including the version-named symlinks that point at them (Xcode_27.3.app is the 27.3 RC).
set -eu
xcode=$(for app in /Applications/Xcode_*.app; do
  [ -L "$app" ] && continue
  printf '%s\n' "$app"
done | grep -E 'Xcode_(2[7-9]|[3-9][0-9])(\.[0-9]+)*\.app$' | sort -V | tail -1)
if [ -z "$xcode" ]; then
  echo "::error::No released Xcode 27 or later on this runner"
  ls -d /Applications/Xcode*.app
  exit 1
fi
sudo xcode-select -s "$xcode/Contents/Developer"
xcodebuild -version
if [ -n "${GITHUB_ENV:-}" ]; then echo "XCODE_VER=$(basename "$xcode" .app)" >> "$GITHUB_ENV"; fi
