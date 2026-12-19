# tap-update: github-release NextAlone/Nagram-macOS
# tap-release-api: https://api.github.com/repos/NextAlone/Nagram-macOS/releases?per_page=100
# tap-version-regex: ^v?(\d+\.\d+\.\d+)-
# tap-build-regex: ^v?\d+\.\d+\.\d+-(\d+)-
# tap-build: 283469
# tap-assets: all=^Nagram(?:-Native)?-.*\.dmg$
# tap-url-source: GitHub Release asset browser_download_url
# tap-sha256-source: GitHub Release asset digest, checksum files, sidecars, then release notes
# SHA-256 source: GitHub Release API assets[].digest

cask "nagram-macos" do
  version "13.2.0"
  sha256 "6fb7af2b30e328bf4ed6fd14a8f8b26fc73b0d7a6f4e646053eab2d5c9530772"

  url "https://github.com/NextAlone/Nagram-macOS/releases/download/v13.2.0-283469-test.2/Nagram-13.2.0-283469-d82cb135.dmg"
  name "Nagram Native"
  desc "Native macOS Telegram client with Nagram enhancements"
  homepage "https://github.com/NextAlone/Nagram-macOS"

  depends_on macos: ">= :monterey"

  app "Nagram Native.app"
end
