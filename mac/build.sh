#!/bin/bash
# Builds streamtype.app on this Mac, installs it and opens it.
set -euo pipefail
cd "$(dirname "$0")"

if [ "$(uname)" != Darwin ]; then echo "Run this on a Mac."; exit 1; fi
if ! xcode-select -p >/dev/null 2>&1; then
  echo "Apple's command line tools are needed. Finish the installer that opens, then run this again."
  xcode-select --install || true
  exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app="$work/streamtype.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
clang -fobjc-arc -O2 -mmacosx-version-min=11.0 -framework Cocoa -framework WebKit \
  -framework LocalAuthentication -framework Security \
  main.m -o "$app/Contents/MacOS/streamtype"
cp Info.plist "$app/Contents/"
cp icon.icns ../index.html "$app/Contents/Resources/"
codesign --force --sign - "$app"

dest=/Applications
[ -w "$dest" ] || { dest="$HOME/Applications"; mkdir -p "$dest"; }
target="$dest/streamtype.app"
if [ -e "$target" ]; then
  id=$(defaults read "$target/Contents/Info" CFBundleIdentifier 2>/dev/null || true)
  if [ "$id" != com.lvdagilis.streamtype ]; then
    echo "$target is a different app. Move it away first."; exit 1
  fi
  osascript -e 'if application id "com.lvdagilis.streamtype" is running then tell application id "com.lvdagilis.streamtype" to quit' || true
  for _ in $(seq 25); do
    pgrep -f "$target/Contents/MacOS/streamtype" >/dev/null || break
    sleep 0.2
  done
  if pgrep -f "$target/Contents/MacOS/streamtype" >/dev/null; then
    echo "streamtype is still open. Quit it, then run this again."; exit 1
  fi
  rm -rf "$target"
fi
ditto "$app" "$target"
echo "Installed $target"
open "$target"
