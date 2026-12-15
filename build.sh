#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then echo "This build requires macOS." >&2; exit 1; fi
if ! xcode-select -p >/dev/null 2>&1; then echo "Install Xcode command line tools: xcode-select --install" >&2; exit 1; fi
swift build -c release
BIN="$(swift build -c release --show-bin-path)/MeetHub"
APP="$PWD/dist/MeetHub.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/Info.plist"
cp "$BIN" "$APP/Contents/MacOS/MeetHub"
if [[ "${MEETHUB_WITH_CEF:-1}" == 1 ]]; then
  bash scripts/build-chromium.sh "$APP"
fi
/usr/bin/codesign --force --sign - "$APP"
/usr/bin/codesign --verify --deep --strict "$APP"
if [[ "${MEETHUB_NO_OPEN:-0}" != 1 ]]; then open "$APP"; fi
printf '\nBuilt %s\n' "$APP"
