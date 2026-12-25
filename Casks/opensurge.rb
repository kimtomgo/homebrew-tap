# tap-update: github-release YTwsy/OpenSurge-for-Mac
# tap-release-api: https://api.github.com/repos/YTwsy/OpenSurge-for-Mac/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: arm=^OpenSurge-for-Mac-.*-arm64-unsigned\.pkg$|intel=^OpenSurge-for-Mac-.*-x86_64-unsigned\.pkg$
# tap-url-source: GitHub Release asset browser_download_url (versioned URL template is retained)
# tap-sha256-source: GitHub Release asset digest field (assets[].digest, sha256:<64 hex>)
# SHA-256 source: GitHub Release API assets[].digest

cask "opensurge" do
  arch arm: "arm64", intel: "x86_64"

  version "0.3.5"
  sha256 arm:   "36c88644023923f3464236e4044fd6efa08ba90d9848efc05f989ef59c0b3bb4",
         intel: "0a402959372ca8e0f56fbad0b24f2e8c74c7856a53510da12dcfa6f1da7bab76"

  url "https://github.com/YTwsy/OpenSurge-for-Mac/releases/download/v#{version}/OpenSurge-for-Mac-#{version}-#{arch}-unsigned.pkg"
  name "OpenSurge"
  desc "macOS network gateway and proxy control application"
  homepage "https://github.com/YTwsy/OpenSurge-for-Mac"

  pkg "OpenSurge-for-Mac-#{version}-#{arch}-unsigned.pkg"

  depends_on macos: ">= :ventura"

  auto_updates true
end
