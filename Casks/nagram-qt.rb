# tap-update: NextAlone/Nagram-Qt
# tap-release-api: https://api.github.com/repos/NextAlone/Nagram-Qt/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: all=Nagram-.*-macos\.dmg
# tap-url-source: GitHub Release asset browser_download_url
# tap-sha256-source: GitHub Release asset digest, checksum files, sidecars, then release notes
# SHA-256 source: GitHub Release API assets[].digest

cask "nagram-qt" do
  version "7.5.2.3-beta"
  sha256 "4240930b5a3ed02e63b06905b04e9ad5793ba58aeb58867fcc44ae4a9c724729"

  url "https://github.com/NextAlone/Nagram-Qt/releases/download/v#{version}/Nagram-#{version}-macos.dmg"
  name "Nagram Desktop"
  desc "Unofficial Telegram Desktop client"
  homepage "https://github.com/NextAlone/Nagram-Qt"
  depends_on :macos

  app "Nagram Desktop.app"

  auto_updates true
end
