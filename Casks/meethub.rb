cask "meethub" do
  version "0.2.0"
  sha256 "fab3a1834d522faccfdcae74f359d3236faad40ecdd408c3ca6c8d14dae555cd"

  url "https://github.com/AreSayYoo/homebrew-meethub/releases/download/v#{version}/MeetHub-arm64.zip"
  name "MeetHub"
  desc "Personal calendar and meeting launcher"
  homepage "https://github.com/AreSayYoo/homebrew-meethub"

  depends_on macos: ">= :sonoma"
  depends_on arch: :arm64
  app "MeetHub.app"
end
