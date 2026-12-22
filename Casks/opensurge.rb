# tap-update: github-release YTwsy/OpenSurge-for-Mac
# tap-release-api: https://api.github.com/repos/YTwsy/OpenSurge-for-Mac/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: arm=^OpenSurge-for-Mac-.*-arm64-unsigned\.pkg$|intel=^OpenSurge-for-Mac-.*-x86_64-unsigned\.pkg$
# tap-url-source: GitHub Release asset browser_download_url (versioned URL template is retained)
# tap-sha256-source: GitHub Release asset digest field (assets[].digest, sha256:<64 hex>)
# SHA-256 source: GitHub Release API assets[].digest

cask "opensurge" do
  arch arm: "arm64", intel: "x86_64"

  version "0.3.5-rc.1"
  sha256 arm:   "44d0476dd815c363a21049345045efeba432dae7eb5f9f84905bc6f40dd84611",
         intel: "85010072f1eca53b33942a9476315bbe6ee96aeac12f0ad95b36020b0ff873ec"

  url "https://github.com/YTwsy/OpenSurge-for-Mac/releases/download/v#{version}/OpenSurge-for-Mac-#{version}-#{arch}-unsigned.pkg"
  name "OpenSurge"
  desc "macOS network gateway and proxy control application"
  homepage "https://github.com/YTwsy/OpenSurge-for-Mac"

  pkg "OpenSurge-for-Mac-#{version}-#{arch}-unsigned.pkg"

  depends_on macos: ">= :ventura"

  auto_updates true
end
