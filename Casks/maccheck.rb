# tap-update: github-release andyhuo520/MacCheck
# tap-release-api: https://api.github.com/repos/andyhuo520/MacCheck/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: all=^MacCheck-.*\.dmg$
# tap-url-source: GitHub Release asset browser_download_url
# tap-sha256-source: GitHub Release asset digest field (assets[].digest, sha256:<64 hex>)

cask "maccheck" do
  version "1.3"
  sha256 "f8d7ab80567936827d7b626618749dd143eb2697f1cc667b4a836a0dd5a26b19"

  url "https://github.com/andyhuo520/MacCheck/releases/download/v#{version}/MacCheck-#{version}.dmg"
  name "MacCheck"
  desc "MacCheck"
  homepage "https://github.com/andyhuo520/MacCheck"

  depends_on macos: ">= :sonoma"

  app "MacCheck.app"
end
