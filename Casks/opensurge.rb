# tap-update: github-release YTwsy/OpenSurge-for-Mac
# tap-release-api: https://api.github.com/repos/YTwsy/OpenSurge-for-Mac/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: arm=^OpenSurge-for-Mac-.*-arm64-unsigned\.pkg$|intel=^OpenSurge-for-Mac-.*-x86_64-unsigned\.pkg$
# tap-url-source: GitHub Release asset browser_download_url (versioned URL template is retained)
# tap-sha256-source: GitHub Release asset digest field (assets[].digest, sha256:<64 hex>)
# SHA-256 source: GitHub Release API assets[].digest

cask "opensurge" do
  arch arm: "arm64", intel: "x86_64"

  version "0.3.6"
  sha256 arm:   "1dd2426f9d71a9bf917468f984b89f7c5d8a5997f879ada18490fdefa3deb308",
         intel: "344d54a234e29a26fc8f5d9fa2fd361e2924deb797d113f8008249bf0fa2f046"

  url "https://github.com/YTwsy/OpenSurge-for-Mac/releases/download/v#{version}/OpenSurge-for-Mac-#{version}-#{arch}-unsigned.pkg"
  name "OpenSurge"
  desc "macOS network gateway and proxy control application"
  homepage "https://github.com/YTwsy/OpenSurge-for-Mac"

  pkg "OpenSurge-for-Mac-#{version}-#{arch}-unsigned.pkg"

  depends_on macos: ">= :ventura"

  auto_updates true
end
