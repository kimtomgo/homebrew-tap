# tap-update: github-release RegramDev/Regram-macos
# tap-release-api: https://api.github.com/repos/RegramDev/Regram-macos/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: arm=^Reza-.*-arm64\.dmg$|intel=^Reza-.*-x86_64\.dmg$
# tap-url-source: GitHub Release asset browser_download_url
# tap-sha256-source: GitHub Release asset digest field (assets[].digest, sha256:<64 hex>)
# SHA-256 source: GitHub Release API assets[].digest

cask "reza" do
  version "13.5.0-283730"
  sha256 arm:   "872a305d4afacbe0ba5a983d5d09d4e84d41f672793ca9c62b754904ec8cc751",
         intel: "e72fd4d061d9357781a5a708dc03e025161cace8745c97f2267d1bd8e0f6918b"

  on_arm do
    url "https://github.com/RegramDev/Regram-macos/releases/download/v13.5.0-283730/Reza-13.5.0-283730-arm64.dmg"
  end

  on_intel do
    url "https://github.com/RegramDev/Regram-macos/releases/download/v13.5.0-283730/Reza-13.5.0-283730-x86_64.dmg"
  end

  name "Reza"
  desc "Telegram client for macOS"
  homepage "https://github.com/RegramDev/Regram-macos"
  depends_on :macos

  app "Reza.app"

  auto_updates true
end
