# MeetHub 0.4

A native SwiftUI meeting launcher for macOS 14+. No API keys or backend. The optional experimental Chromium build uses the official CEF distribution and CMake.

## Run on your Mac

1. Install Xcode or its command-line tools (`xcode-select --install`), if necessary. If Xcode is installed, open it once and complete its setup.
2. Open Terminal in this project directory and run `./build.sh` (or `bash build.sh`).
3. The script builds and opens `dist/MeetHub.app`. You may drag that app into Applications after building. Quit an existing instance before rebuilding.
4. Click Allow calendar access in the dashboard. If access is denied, use System Settings > Privacy & Security > Calendars. The system grants EventKit full access (read/write capability); the app only reads.
5. Add approved accounts under System Settings > Internet Accounts, enable Calendars, and check that events appear in Apple Calendar first.

## Features

- Overview, daily/weekly/monthly calendar, clickable dates, event counts, date navigation and upcoming-meeting countdown.
- Optional meeting reminders (1, 5, 10, 15, or 30 minutes before a linked meeting). Enable notifications in Settings; titles hidden by default. Reminders cover the next seven days, up to 32 requests; keep the app running to refresh the schedule.
- Menu bar quick access; calendar changes and periodic refresh.
- Extracts recognizable HTTPS meeting links from event location, notes and URL fields. Unrecognized links are accepted through Quick Join or the explicit event URL field. Some invite formats, link wrappers and private provider metadata may not be detected.
- Dedicated Chrome/Edge app-mode windows launch through an installed browser using its existing profile. Automatic chooses Chrome/Edge for Meet and Teams when available, otherwise the macOS default. Configure a preference per provider, or override from any join menu. Explicit browser choices never fall back to the system default; missing browsers show a diagnostic. If dedicated launch fails, MeetHub attempts a normal window in the same selected browser. Settings shows Chrome/Edge detection. Provider-specific errors after launch still require manual fallback. Chrome/Edge are optional and not bundled. App mode is a separate browser window, not embedded in MeetHub; sign-in, call and screen-sharing behavior depend on the provider and browser. URLs may be visible to local process inspection when launching app mode.
- Optional local launch history, searchable notes and action items, and individual/all history deletion. Enable in Settings. History records accepted launch requests, not attendance or duration; embedded-browser opens are not logged. Command-Shift-M joins the next meeting while MeetHub is active.
- Paste a link manually, save a room, copy or delete it. Only HTTPS URLs are accepted.
- Experimental browser uses WKWebView and a nonpersistent website data store. Provider sign-in, popups, screen sharing and calling may fail; choose Open externally or Chrome, Safari or Edge from the join menu. The experimental browser offers reload and navigation error reporting. Camera/microphone requests prompt the user. No recording.

## Privacy

No telemetry or uploads by MeetHub itself. Meeting providers receive normal network traffic when opened. Calendar events are not persisted wholesale by the app. Opt-in history stores titles, providers, launch timestamps/modes and manually entered notes in history.json alongside rooms.json, with owner-only permissions (not encryption). Avoid storing confidential notes on an unauthorized device. Browser profile data is controlled by Chrome or Edge. Saved rooms (including potentially sensitive meeting passcodes) are stored in `~/Library/Application Support/MeetHub/rooms.json` with owner-only file permissions, not encrypted. Delete saved rooms when no longer needed. Do not connect work accounts or save confidential links on a personal device without permission. If your calendar exists only on a remote Windows machine, this app cannot read it directly; account sync to macOS is necessary.

## Development

Open `Package.swift` in Xcode or the folder in your preferred editor. Build using the script for a proper app bundle and macOS permission prompts. `swift test` exercises the portable link parser and calendar/reminder date calculations. The local ad-hoc signature is not a distribution signature; permissions may need to be reapproved after rebuilding. This starter intentionally does not use App Sandbox and is not notarized. Native macOS UI, permissions and provider call flows need testing on a Mac.

- `Sources/MeetHub/MeetHubApp.swift`: dashboard, EventKit, menu bar, experimental WebKit browser.
- `Sources/MeetHubCore/MeetingLink.swift`: provider detection and link extraction.
- `Tests/MeetHubTests`: parser tests.

Future work: calendar filtering, Keychain-backed saved links, global shortcut and preflight audio/video checks.

## Publish to GitHub and Homebrew

This project doubles as a Homebrew tap (`homebrew-meethub`). On your Mac, install GitHub CLI (`brew install gh`), authenticate (`gh auth login`), and run `gh auth setup-git`. Then run `bash publish.sh --public` from this folder. The flag explicitly authorizes public source and app distribution. The script tests and builds on your Mac, creates a release archive and checksum, commits source and the cask, creates/pushes the repository and publishes the release. It does not upload calendar data or saved rooms. It builds only for the architecture of the publishing Mac. Configure Git author name/email if needed. No existing unrelated repository is overwritten. If publication stops after repository creation, check the remote and release status before retrying.

Install using `brew install --cask YOUR_GITHUB_USERNAME/meethub/meethub`. The build is ad-hoc signed, not notarized. macOS may require you to explicitly approve opening your own build via System Settings > Privacy & Security. No security protections are disabled by the script. To publish a new version, increment the app version in Info.plist, commit intended changes and rerun the publishing script. Do not change a published release archive in place.

## Upgrade

Once the v0.3 release is published, use `brew update` and `brew upgrade --cask meethub`. The bundle identifier and local room storage have not changed.

GitHub Actions automatically runs tests, builds the Apple Silicon application, publishes the release ZIP and commits the matching Homebrew cask when a new version is pushed to main. See the Actions tab before upgrading.

### 0.3.1
Fixed silent default-browser fallback on explicit Chrome/Edge/Safari launches. Dedicated-window startup errors now attempt the same browser normally. Browser detection checks the registered application, running applications and standard installation locations, verifying the bundle identifier and executable. Live browser behavior still needs testing on macOS.

## v0.4: Bundled Chromium experiment

Choose **Join in MeetHub Chromium (experimental)** from a meeting's join menu. This is a CEF-powered window hosted by a nested MeetHub-owned app, not a Chrome/Dia launch and not yet a view within the SwiftUI dashboard. The host uses the sandbox-enabled upstream cefsimple native sample, pinned to CEF 158.0.6, and a separate persistent profile in ~/Library/Application Support/MeetHub/ChromiumProfile. Close its window before joining another meeting. The browser profile is not encrypted by MeetHub and is not shared with Dia; remove the profile while the host is closed to reset it. Links are passed as process arguments, which can be visible to local process inspection. Experimental launches are not recorded in meeting history. No user-agent spoofing, cookie imports or sandbox bypasses are used. Google sign-in, conferencing, permissions and screen sharing are not guaranteed; do not enter credentials if the provider rejects the browser. Use a supported external browser instead. Test first with a non-sensitive guest meeting. The app is ad-hoc signed and not notarized.

The CI build downloads and verifies the pinned vendor archive, builds the native host with USE_SANDBOX=ON, and packages it inside MeetHub.app. CMake is required for local builds; set MEETHUB_WITH_CEF=0 to build only the SwiftUI app. The packaged app is significantly larger than earlier releases. Keep CEF patched before relying on it for regular browsing.

### 0.4.1: Chromium startup repair

CEF defaults to the outermost application bundle when locating its main bundle, framework and subprocess executable. This update supplies explicit nested bundle paths, retains the upstream cefsimple.app file name while displaying MeetHub Chromium, and checks that the framework and helper exist. The sandbox remains enabled. Chromium error logs are written locally to ~/Library/Application Support/MeetHub/ChromiumProfile/chromium-startup.log; they may contain private URLs or other sensitive information, so redact before sharing. This addresses a suspected startup issue; local runtime validation is still required.

## v0.5 experimental integrated workspace

The new native CEF bridge embeds a browser as an AppKit child view in the SwiftUI dashboard. It uses the top-level app's Frameworks directory and a separate local EmbeddedChromiumProfile. Choose **Join inside MeetHub (experimental)** or select that launch mode per provider. External browsers remain the default for this preview. Switch sidebar sections without recreating the browser; closing the main window can end the call. One embedded meeting at a time. Notes are in memory until explicitly saved to local history. The provider page supplies its own controls. Popups and screen sharing are intentionally blocked in this preview; camera and microphone requests require a user prompt. Some providers may reject embedded sign-in. Do not try to bypass their restrictions. If the app has trouble launching, use MEETHUB_DISABLE_EMBEDDED=1 to skip the bridge.

The feature branch runs a macOS CEF native-view smoke test (create, load about:blank, close, shut down) before promotion. No credentials or meeting URLs are used in CI. A successful smoke test does not prove real meeting compatibility. The existing v0.4.1 cask remains unchanged until the feature is promoted and release CI succeeds.
