# tap-update: disabled
# tap-release-api: https://api.github.com/repos/NextAlone/Nagram-Qt/releases/latest
# tap-url-source: GitHub Release asset browser_download_url
# tap-sha256-source: GitHub Release asset digest field (assets[].digest, sha256:<64 hex>)
# Automatic updates are disabled until the matching macOS DMG exposes an official SHA256 digest.

cask "nagram-qt" do
  version "7.5.1.1-beta"
  sha256 "1e2f70f9ee958d0303a1c88e36acd37c224657e36c6cd27fef9315aec161e74c"

  url "https://github.com/NextAlone/Nagram-Qt/releases/download/v7.5.1.1-beta/Nagram-7.5.1.1-beta-macos.dmg"
  name "Nagram Desktop"
  desc "Unofficial Telegram Desktop client"
  homepage "https://github.com/NextAlone/Nagram-Qt"

  app "Nagram Desktop.app"

  auto_updates true
end
