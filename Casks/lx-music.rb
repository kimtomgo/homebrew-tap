# tap-update: github-release lyswhut/lx-music-desktop
# tap-release-api: https://api.github.com/repos/lyswhut/lx-music-desktop/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: arm=^lx-music-desktop-.*-arm64\.dmg$|intel=^lx-music-desktop-.*-x64\.dmg$
# tap-url-source: GitHub Release asset browser_download_url (versioned URL template is retained)
# tap-sha256-source: GitHub Release asset digest field (assets[].digest, sha256:<64 hex>)

cask "lx-music" do
  arch arm: "arm64", intel: "x64"

  version "2.12.7"
  sha256 arm:   "410fd4abd3a2f8fbabfe1dc31ca802b53fca50b65d4e78ce9ca4cbe6b04dad3d",
         intel: "9ce41421b72481a86262cb50b3aefbd4353078f4a0f36956ee86754c92d819c7"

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
