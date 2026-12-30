# tap-update: github-release RegramDev/Regram-macos
# tap-release-api: https://api.github.com/repos/RegramDev/Regram-macos/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: arm=^Reza-.*-arm64\.dmg$|intel=^Reza-.*-x86_64\.dmg$
# tap-url-source: GitHub Release asset browser_download_url
# tap-sha256-source: GitHub Release asset digest field (assets[].digest, sha256:<64 hex>)
# SHA-256 source: GitHub Release API assets[].digest

cask "reza" do
  version "13.5.0-283731"
  sha256 arm:   "2c717ed3f3caf850de47ca7847ccdc75dd14b976987c52fdc2979c2e58f8bbb9",
         intel: "48f43ad816cbb7c380d0b378cb8c6f0993dbde5c3982ec6c2d0f2578528f4e79"

  on_arm do
    url "https://github.com/RegramDev/Regram-macos/releases/download/v13.5.0-283731/Reza-13.5.0-283731-arm64.dmg"
  end

  on_intel do
    url "https://github.com/RegramDev/Regram-macos/releases/download/v13.5.0-283731/Reza-13.5.0-283731-x86_64.dmg"
  end

  name "Reza"
  desc "Telegram client for macOS"
  homepage "https://github.com/RegramDev/Regram-macos"
  depends_on :macos

  app "Reza.app"

  auto_updates true
end
