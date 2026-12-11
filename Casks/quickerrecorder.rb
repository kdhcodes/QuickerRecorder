# QuickerRecorder, from this repo's GitHub releases. The release workflow bumps
# `version` and `sha256` after publishing each release.
#
#   brew tap kdhcodes/quickerrecorder https://github.com/kdhcodes/QuickerRecorder
#   brew install --cask quickerrecorder
#
# The app updates itself with Sparkle (`auto_updates true`), so `brew upgrade` leaves
# it alone unless asked with --greedy.
cask "quickerrecorder" do
  version "2.0.0"
  sha256 "3a930fd26378f0c273568d15ee50524985f9bf137d1814c541f97c05146fb8d7"

  url "https://github.com/kdhcodes/QuickerRecorder/releases/download/v#{version}/QuickerRecorder-#{version}.zip"
  name "QuickerRecorder"
  desc "Area-first screen recorder: record, trim, paste"
  homepage "https://github.com/kdhcodes/QuickerRecorder"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: :tahoe

  app "QuickerRecorder.app"

  zap trash: [
    "~/Library/Caches/codes.kdh.QuickerRecorder",
    "~/Library/HTTPStorages/codes.kdh.QuickerRecorder",
    "~/Library/Preferences/codes.kdh.QuickerRecorder.plist",
    "~/Library/Saved Application State/codes.kdh.QuickerRecorder.savedState",
  ]
end
