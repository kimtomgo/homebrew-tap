# tap-update: github-release YTwsy/OpenSurge-for-Mac
# tap-version-regex: ^v?(.+)$
# tap-assets: arm=^OpenSurge-for-Mac-.*-arm64-unsigned\.pkg$|intel=^OpenSurge-for-Mac-.*-x86_64-unsigned\.pkg$

cask "opensurge" do
  arch arm: "arm64", intel: "x86_64"

  version "0.3.3"
  sha256 arm:   "f7a2d2dd7f215dbb0e7ed7cbce3d10f0db99d5b27b7dfa441fc05e1c3d1da9d3",
         intel: "1c6aebf737b89400d33c8eea846575535cd85579a3e76eac622850a8e9d2c0ea"

  url "https://github.com/YTwsy/OpenSurge-for-Mac/releases/download/v#{version}/OpenSurge-for-Mac-#{version}-#{arch}-unsigned.pkg"
  name "OpenSurge"
  desc "macOS network gateway and proxy control application"
  homepage "https://github.com/YTwsy/OpenSurge-for-Mac"

  pkg "OpenSurge-for-Mac-#{version}-#{arch}-unsigned.pkg"

  depends_on macos: ">= :ventura"

  auto_updates true
end
