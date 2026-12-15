cask "meethub" do
  version "0.1.0"
  sha256 "2dcedf45afe975d4a5b443cd4fe361c8b80df908e8d5edb1e908b0a7c9fd90d7"

  url "https://github.com/AreSayYoo/homebrew-meethub/releases/download/v#{version}/MeetHub-arm64.zip"
  name "MeetHub"
  desc "Personal calendar and meeting launcher"
  homepage "https://github.com/AreSayYoo/homebrew-meethub"

  depends_on macos: ">= :sonoma"
  depends_on arch: :arm64

  app "MeetHub.app"
end
