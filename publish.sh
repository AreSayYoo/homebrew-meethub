#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ "$(uname -s)" == Darwin ]] || { echo 'Run on your Mac.' >&2; exit 1; }
[[ "${1:-}" == --public ]] || { echo 'Run bash publish.sh --public to explicitly publish the source and app publicly.' >&2; exit 1; }
command -v gh >/dev/null || { echo 'Install GitHub CLI: brew install gh' >&2; exit 1; }
gh auth status -h github.com
owner="$(gh api user --jq .login)"
repo="$owner/homebrew-meethub"
tap="$(printf '%s' "$owner" | tr '[:upper:]' '[:lower:]')/meethub"
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Invalid app version' >&2; exit 1; }
arch="$(uname -m)"
case "$arch" in arm64) brew_arch=arm64;; x86_64) brew_arch=intel;; *) echo 'Unsupported architecture' >&2; exit 1;; esac
if [[ ! -d .git ]]; then git init -b main; fi
if [[ "$(git rev-parse --show-toplevel)" != "$PWD" ]]; then echo 'Use a standalone project directory.' >&2; exit 1; fi
if git remote get-url origin >/dev/null 2>&1; then
  remote="$(git remote get-url origin)"
  case "$remote" in "https://github.com/$repo"|"https://github.com/$repo.git"|"git@github.com:$repo.git") ;; *) echo "Unexpected origin: $remote" >&2; exit 1;; esac
else
  if gh repo view "$repo" >/dev/null 2>&1; then echo "Repository already exists: $repo. Clone it and copy any intended changes instead of overwriting it." >&2; exit 1; fi
fi
if gh release view "v$version" -R "$repo" >/dev/null 2>&1; then echo 'Release already exists. Increment CFBundleShortVersionString before publishing again.' >&2; exit 1; fi
swift test
MEETHUB_NO_OPEN=1 bash build.sh
asset="dist/MeetHub-$arch.zip"
rm -f "$asset"
/usr/bin/ditto -c -k --keepParent dist/MeetHub.app "$asset"
checksum="$(shasum -a 256 "$asset" | awk '{print $1}')"
mkdir -p Casks
cat > Casks/meethub.rb <<CASK
cask "meethub" do
  version "$version"
  sha256 "$checksum"

  url "https://github.com/$repo/releases/download/v#{version}/MeetHub-$arch.zip"
  name "MeetHub"
  desc "Personal calendar and meeting launcher"
  homepage "https://github.com/$repo"

  depends_on macos: ">= :sonoma"
  depends_on arch: :$brew_arch

  app "MeetHub.app"
end
CASK
# Stage only project source and packaging files, not user data or arbitrary files.
git add .gitignore Package.swift Info.plist README.md build.sh publish.sh Sources Tests Casks/meethub.rb
if ! git diff --cached --quiet; then git commit -m "Package MeetHub $version for Homebrew"; fi
if ! git remote get-url origin >/dev/null 2>&1; then
  gh repo create "$repo" --public --source=. --remote=origin --push
else
  git push origin HEAD:main
fi
gh release create "v$version" "$asset" -R "$repo" --target main --title "MeetHub $version" --notes "Native macOS meeting launcher, $arch build. Ad-hoc signed; not notarized."
printf '\nPublished: https://github.com/%s\nInstall: brew install --cask %s/meethub\n' "$repo" "$tap"
