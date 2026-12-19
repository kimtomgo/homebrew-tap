# tap-update: NextAlone/Nagram-Qt
# tap-release-api: https://api.github.com/repos/NextAlone/Nagram-Qt/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: all=Nagram-.*-macos\.dmg
# tap-url-source: GitHub Release asset browser_download_url
# tap-sha256-source: GitHub Release asset digest, checksum files, sidecars, then release notes

cask "nagram-qt" do
  version "7.5.1.1-beta"
  sha256 "1e2f70f9ee958d0303a1c88e36acd37c224657e36c6cd27fef9315aec161e74c"

  url "https://github.com/NextAlone/Nagram-Qt/releases/download/v#{version}/Nagram-#{version}-macos.dmg"
  name "Nagram Desktop"
  desc "Unofficial Telegram Desktop client"
  homepage "https://github.com/NextAlone/Nagram-Qt"
  depends_on :macos

  app "Nagram Desktop.app"

  auto_updates true
end
