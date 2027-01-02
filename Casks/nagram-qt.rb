# tap-update: NextAlone/Nagram-Qt
# tap-release-api: https://api.github.com/repos/NextAlone/Nagram-Qt/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: all=Nagram-.*-macos\.dmg
# tap-url-source: GitHub Release asset browser_download_url
# tap-sha256-source: GitHub Release asset digest, checksum files, sidecars, then release notes
# SHA-256 source: GitHub Release API assets[].digest

cask "nagram-qt" do
  version "7.6.0.1-beta"
  sha256 "90ad55eabcd03d1d4ce27adcc9d567c6074a25e3616f3197549f4921cd4ba9f9"

  url "https://github.com/NextAlone/Nagram-Qt/releases/download/v#{version}/Nagram-#{version}-macos.dmg"
  name "Nagram Desktop"
  desc "Unofficial Telegram Desktop client"
  homepage "https://github.com/NextAlone/Nagram-Qt"
  depends_on :macos

  app "Nagram Desktop.app"

  auto_updates true
end
