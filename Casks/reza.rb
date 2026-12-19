# tap-update: github-release RegramDev/Regram-macos
# tap-release-api: https://api.github.com/repos/RegramDev/Regram-macos/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: arm=^Reza-.*-arm64\.dmg$|intel=^Reza-.*-x86_64\.dmg$
# tap-url-source: GitHub Release asset browser_download_url
# tap-sha256-source: GitHub Release asset digest field (assets[].digest, sha256:<64 hex>)

cask "reza" do
  version "13.5.0-283728"
  sha256 arm:   "ab0cc0c80f07a1a4a0e4a28262b50120b6daaeb4f2ab740d98e8b950c7e813b1",
         intel: "8cce5b3a9431f5e7268129d3586fd81a12187e55e6370138f68f5d45ca74c5ee"

  on_arm do
    url "https://github.com/RegramDev/Regram-macos/releases/download/v13.5.0-283728/Reza-13.5.0-283728-arm64.dmg"
  end

  on_intel do
    url "https://github.com/RegramDev/Regram-macos/releases/download/v13.5.0-283728/Reza-13.5.0-283728-x86_64.dmg"
  end

  name "Reza"
  desc "Telegram client for macOS"
  homepage "https://github.com/RegramDev/Regram-macos"

  app "Reza.app"

  auto_updates true
end
