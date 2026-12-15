cask "meethub" do
  version "0.4.1"
  sha256 "e8a7f8f57eda1549d70e41c5138ff43b6c9bc14b40c4ee058c241165de06f2e4"

  url "https://github.com/AreSayYoo/homebrew-meethub/releases/download/v#{version}/MeetHub-arm64.zip"
  name "MeetHub"
  desc "Personal calendar and meeting launcher"
  homepage "https://github.com/AreSayYoo/homebrew-meethub"

  depends_on macos: ">= :sonoma"
  depends_on arch: :arm64
  app "MeetHub.app"
end
