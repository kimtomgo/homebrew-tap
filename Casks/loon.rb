# tap-update: github-release Loon0x00/Loon4Mac
# tap-version-regex: ^(\d+\.\d+\.\d+)
# tap-assets: all=^Loon-.*\.dmg$

cask "loon" do
  version "0.6.0"
  sha256 "8af2267210e31ce86ffe4eff321f19a83819bc8b76014000975d6209873426c7"

  url "https://github.com/Loon0x00/Loon4Mac/releases/download/0.6.0(1030)/Loon-0.6.0-beta-1030.dmg"
  name "Loon"
  desc "Network proxy client for macOS"
  homepage "https://github.com/Loon0x00/Loon4Mac"

  app "Loon.app"

  auto_updates true
end
