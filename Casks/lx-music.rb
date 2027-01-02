# tap-update: github-release lyswhut/lx-music-desktop
# tap-release-api: https://api.github.com/repos/lyswhut/lx-music-desktop/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: arm=^lx-music-desktop-.*-arm64\.dmg$|intel=^lx-music-desktop-.*-x64\.dmg$
# tap-url-source: GitHub Release asset browser_download_url (versioned URL template is retained)
# tap-sha256-source: GitHub Release asset digest field (assets[].digest, sha256:<64 hex>)
# SHA-256 source: GitHub Release API assets[].digest

cask "lx-music" do
  arch arm: "arm64", intel: "x64"

  version "2.12.8"
  sha256 arm:   "a4b131a9c26cb24ae05cff02fa69b2134debb7281560c3c96414b6385802915d",
         intel: "e8b3f369ce852ab911e048bd0f3fc463f02965d971610ece5434bbedda3383ca"

  url "https://github.com/lyswhut/lx-music-desktop/releases/download/v#{version}/lx-music-desktop-#{version}-#{arch}.dmg"
  name "LX Music Assistant Desktop Edition"
  name "洛雪音乐助手桌面版"
  desc "Music app based on Electron & Vue"
  homepage "https://github.com/lyswhut/lx-music-desktop/"

  depends_on macos: ">= :big_sur"

  app "lx-music-desktop.app"

  zap trash: [
    "~/Library/Application Support/lx-music-desktop",
    "~/Library/Logs/lx-music-desktop",
  ]

  auto_updates true
end
