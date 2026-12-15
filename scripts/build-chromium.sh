#!/bin/bash
# Build CEF's sandbox-enabled native sample as MeetHub's experimental Chromium host.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="$1"
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || { echo "CEF proof of concept requires Apple Silicon macOS"; exit 1; }
command -v cmake >/dev/null || { echo "CMake is required (brew install cmake)."; exit 1; }
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
ARCHIVE="$(python3 scripts/fetch-cef.py "$WORK")"
tar -xjf "$ARCHIVE" -C "$WORK"
ROOT="$(find "$WORK" -maxdepth 1 -type d -name 'cef_binary_*_macosarm64' -print -quit)"
[[ -n "$ROOT" && -f "$ROOT/tests/cefsimple/cefsimple_mac.mm" ]]
# Adapt the upstream sample rather than disabling Chromium sandbox or inventing a browser engine.
python3 - "$ROOT" <<'PY'
import pathlib, sys
root = pathlib.Path(sys.argv[1])
main = root / "tests/cefsimple/cefsimple_mac.mm"
text = main.read_text()
needle = "    CefSettings settings;"
if text.count(needle) != 1:
    raise SystemExit("Unexpected CEF sample layout")
text = text.replace(needle, needle + '''
    const CefString profile = command_line->GetSwitchValue("meethub-profile");
    if (profile.empty()) { return 1; }
    CefString(&settings.root_cache_path) = profile;
    CefString(&settings.cache_path) = profile;
    settings.persist_session_cookies = true;
#if !defined(CEF_USE_SANDBOX)
#error MeetHub Chromium requires the CEF sandbox
#endif
''')
main.write_text(text)
PY
cmake -S "$ROOT" -B "$WORK/build" -G Xcode -DPROJECT_ARCH=arm64 -DUSE_SANDBOX=ON
cmake --build "$WORK/build" --config Release --target cefsimple
SOURCE="$(find "$WORK/build" -type d -name cefsimple.app -print -quit)"
[[ -n "$SOURCE" && -d "$SOURCE/Contents/Frameworks/Chromium Embedded Framework.framework" ]]
DEST="$APP/Contents/Helpers/cefsimple.app"
mkdir -p "$APP/Contents/Helpers"
/usr/bin/ditto "$SOURCE" "$DEST"
# Keep the upstream bundle/executable/helper names aligned; set a unique display name and identity.
python3 - "$DEST" <<'PY'
import pathlib, plistlib, sys
app = pathlib.Path(sys.argv[1])
main = app / "Contents/Info.plist"
data = plistlib.loads(main.read_bytes())
old = data["CFBundleIdentifier"]
data.update(CFBundleIdentifier="local.meethub.chromium",
            CFBundleDisplayName="MeetHub Chromium",
            NSCameraUsageDescription="Use the camera in meetings you choose to join.",
            NSMicrophoneUsageDescription="Use the microphone in meetings you choose to join.")
main.write_bytes(plistlib.dumps(data))
for helper in (app / "Contents/Frameworks").glob("*.app"):
    path = helper / "Contents/Info.plist"
    data = plistlib.loads(path.read_bytes())
    identifier = data["CFBundleIdentifier"]
    if identifier.startswith(old):
        data["CFBundleIdentifier"] = "local.meethub.chromium" + identifier[len(old):]
        path.write_bytes(plistlib.dumps(data))
PY
FRAMEWORK="$DEST/Contents/Frameworks/Chromium Embedded Framework.framework"
# Sign innermost Mach-O binaries and helpers before their enclosing bundle.
while IFS= read -r -d '' item; do
  if file -b "$item" | grep -q 'Mach-O'; then
    /usr/bin/codesign --force --sign - "$item"
  fi
done < <(find "$FRAMEWORK" -type f -print0)
/usr/bin/codesign --force --sign - "$FRAMEWORK"
for helper in "$DEST/Contents/Frameworks/"*.app; do
  [[ -d "$helper" ]] || continue
  /usr/bin/codesign --force --sign - "$helper"
done
mkdir -p "$DEST/Contents/Resources/ThirdPartyNotices"
for notice in "$ROOT"/LICENSE* "$ROOT"/README*; do
  [[ -f "$notice" ]] && cp "$notice" "$DEST/Contents/Resources/ThirdPartyNotices/"
done
/usr/bin/codesign --force --sign - "$DEST"
/usr/bin/codesign --verify --deep --strict "$DEST"
echo "Built sandbox-enabled MeetHub Chromium host"
