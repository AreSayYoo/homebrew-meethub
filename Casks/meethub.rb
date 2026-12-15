cask "meethub" do
  version "0.3.0"
  sha256 "1257f47fd19e965c8ea0abf06db5673ca7433c1c294b884adb995775b7e84f55"

  url "https://github.com/AreSayYoo/homebrew-meethub/releases/download/v#{version}/MeetHub-arm64.zip"
  name "MeetHub"
  desc "Personal calendar and meeting launcher"
  homepage "https://github.com/AreSayYoo/homebrew-meethub"

  depends_on macos: ">= :sonoma"
  depends_on arch: :arm64
  app "MeetHub.app"
end
