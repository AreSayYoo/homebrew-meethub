cask "meethub" do
  version "0.3.1"
  sha256 "65602ef9fab4d2119344425b3db6159411b1828d92dc5a940baa5c7908f38175"

  url "https://github.com/AreSayYoo/homebrew-meethub/releases/download/v#{version}/MeetHub-arm64.zip"
  name "MeetHub"
  desc "Personal calendar and meeting launcher"
  homepage "https://github.com/AreSayYoo/homebrew-meethub"

  depends_on macos: ">= :sonoma"
  depends_on arch: :arm64
  app "MeetHub.app"
end
