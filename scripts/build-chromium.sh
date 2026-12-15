#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
APP="$1"
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || { echo "CEF requires Apple Silicon macOS"; exit 1; }
command -v cmake >/dev/null || { echo "CMake required"; exit 1; }
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
ARCHIVE="$(python3 scripts/fetch-cef.py "$WORK")"
tar -xjf "$ARCHIVE" -C "$WORK"
ROOT="$(find "$WORK" -maxdepth 1 -type d -name 'cef_binary_*_macosarm64' -print -quit)"
[[ -n "$ROOT" && -f "$ROOT/CMakeLists.txt" ]]
cp native/MeetHubCEF.mm "$ROOT/"
printf '\n' >> "$ROOT/CMakeLists.txt"
cat native/bridge.cmake >> "$ROOT/CMakeLists.txt"
cmake -S "$ROOT" -B "$WORK/build" -G Xcode -DPROJECT_ARCH=arm64 -DUSE_SANDBOX=ON
cmake --build "$WORK/build" --config Release --target cefsimple MeetHubCEF
SOURCE="$(find "$WORK/build" -type d -name cefsimple.app -print -quit)"
BRIDGE="$(find "$WORK/build" -type f -name libMeetHubCEF.dylib -print -quit)"
[[ -n "$SOURCE" && -n "$BRIDGE" ]]
DEST="$APP/Contents/Frameworks"
mkdir -p "$DEST"
/usr/bin/ditto "$SOURCE/Contents/Frameworks" "$DEST"
cp "$BRIDGE" "$DEST/"
python3 - "$DEST" <<'PY'
import pathlib, plistlib, sys
root = pathlib.Path(sys.argv[1])
for bundle in root.glob("cefsimple Helper*.app"):
    suffix = bundle.stem.removeprefix("cefsimple Helper")
    plist = bundle / "Contents/Info.plist"
    data = plistlib.loads(plist.read_bytes())
    old = data["CFBundleExecutable"]
    new = "MeetHub Helper" + suffix
    binary = bundle / "Contents/MacOS" / old
    binary.rename(binary.with_name(new))
    data["CFBundleExecutable"] = new
    data["CFBundleName"] = new
    data["CFBundleIdentifier"] = "local.meethub.desktop.helper" + "".join(c.lower() for c in suffix if c.isalnum() or c == "-")
    plist.write_bytes(plistlib.dumps(data))
    bundle.rename(root / (new + ".app"))
PY
FRAMEWORK="$DEST/Chromium Embedded Framework.framework"
test -d "$FRAMEWORK"
test -x "$DEST/MeetHub Helper.app/Contents/MacOS/MeetHub Helper"
sign() {
  if /usr/bin/codesign -d "$1" >/dev/null 2>&1; then
    /usr/bin/codesign --force --sign - --preserve-metadata=entitlements "$1"
  else
    /usr/bin/codesign --force --sign - "$1"
  fi
}
while IFS= read -r -d '' item; do
  if file -b "$item" | grep -q 'Mach-O'; then sign "$item"; fi
done < <(find "$FRAMEWORK" -type f -print0)
sign "$FRAMEWORK"
for helper in "$DEST/"*.app; do [[ -d "$helper" ]] || continue; sign "$helper"; done
sign "$DEST/libMeetHubCEF.dylib"
mkdir -p "$APP/Contents/Resources/ThirdPartyNotices"
for notice in "$ROOT"/LICENSE* "$ROOT"/README*; do
  [[ -f "$notice" ]] && cp "$notice" "$APP/Contents/Resources/ThirdPartyNotices/"
done
echo "Built native embedded CEF bridge"
