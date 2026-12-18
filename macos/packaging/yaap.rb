# Homebrew cask for Yaap. Lives in the tap repository cesarvenzac/homebrew-yaap
# as Casks/yaap.rb; see macos/RELEASING.md. Set version and sha256 for each
# release (sha256 from macos/dist/SHA256SUMS).
cask "yaap" do
  version "0.1.0"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"

  url "https://github.com/cesarvenzac/yaap/releases/download/v#{version}/Yaap.dmg"
  name "Yaap"
  desc "Floating panel to approve Claude Code requests and answer its questions"
  homepage "https://github.com/cesarvenzac/yaap"

  # Yaap updates itself through Sparkle, once you allow it.
  auto_updates true
  depends_on macos: ">= :sonoma"

  app "Yaap.app"

  zap trash: [
    "~/Library/Application Support/Yaap",
    "~/Library/Preferences/io.github.cesarvenzac.Yaap.plist",
    "~/Library/Caches/io.github.cesarvenzac.Yaap",
  ]
end
