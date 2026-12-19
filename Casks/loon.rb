# tap-update: github-release Loon0x00/Loon4Mac
# tap-release-api: https://api.github.com/repos/Loon0x00/Loon4Mac/releases?per_page=100
# tap-version-regex: ^(\d+\.\d+\.\d+)
# tap-build-regex: ^\d+\.\d+\.\d+\((\d+)\)
# tap-build: 1030
# tap-sha256-source: GitHub Release asset digest field (assets[].digest, sha256:<64 hex>)
# tap-assets: all=^Loon-.*\.dmg$
# tap-url-source: GitHub Release asset browser_download_url
cask "loon" do
  version "0.6.0"
  sha256 "8af2267210e31ce86ffe4eff321f19a83819bc8b76014000975d6209873426c7"
  url "https://github.com/Loon0x00/Loon4Mac/releases/download/0.6.0(1030)/Loon-0.6.0-beta-1030.dmg"
  name "Loon"
  desc "Network proxy client for macOS"
  homepage "https://github.com/Loon0x00/Loon4Mac"
  depends_on :macos
  app "Loon.app"
  auto_updates true
end
