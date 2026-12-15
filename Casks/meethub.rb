cask "meethub" do
  version "0.4.0"
  sha256 "20c797037bb19895c0523559bdc9dcf6092ab64a7ce08b309da7a7ab9f60c2d1"

  url "https://github.com/AreSayYoo/homebrew-meethub/releases/download/v#{version}/MeetHub-arm64.zip"
  name "MeetHub"
  desc "Personal calendar and meeting launcher"
  homepage "https://github.com/AreSayYoo/homebrew-meethub"

  depends_on macos: ">= :sonoma"
  depends_on arch: :arm64
  app "MeetHub.app"
end
