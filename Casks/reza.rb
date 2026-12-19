# tap-update: github-release RegramDev/Regram-macos
# tap-release-api: https://api.github.com/repos/RegramDev/Regram-macos/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: arm=^Reza-.*-arm64\.dmg$|intel=^Reza-.*-x86_64\.dmg$
# tap-url-source: GitHub Release asset browser_download_url
# tap-sha256-source: GitHub Release asset digest field (assets[].digest, sha256:<64 hex>)
# SHA-256 source: GitHub Release API assets[].digest

cask "reza" do
  version "13.5.0-283729"
  sha256 arm:   "3b335f675086fffd5a204788d28dd2e481d739d7c37e2d81acc0585b8180ed7e",
         intel: "190de87b453f297ab45ddc1fa77e4035ed1df62fb1b4d89c15710eeacc6bb7e9"

  on_arm do
    url "https://github.com/RegramDev/Regram-macos/releases/download/v13.5.0-283729/Reza-13.5.0-283729-arm64.dmg"
  end

  on_intel do
    url "https://github.com/RegramDev/Regram-macos/releases/download/v13.5.0-283729/Reza-13.5.0-283729-x86_64.dmg"
  end

  name "Reza"
  desc "Telegram client for macOS"
  homepage "https://github.com/RegramDev/Regram-macos"
  depends_on :macos

  app "Reza.app"

  auto_updates true
end
