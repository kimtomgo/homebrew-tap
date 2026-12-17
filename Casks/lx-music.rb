cask "lx-music" do
  version "2.12.7"
  sha256 arm:   "410fd4abd3a2f8fbabfe1dc31ca802b53fca50b65d4e78ce9ca4cbe6b04dad3d",
         intel: "9ce41421b72481a86262cb50b3aefbd4353078f4a0f36956ee86754c92d819c7"

  on_arm do
    url "https://github.com/lyswhut/lx-music-desktop/releases/download/v2.12.7/lx-music-desktop-2.12.7-arm64.dmg"
  end

  on_intel do
    url "https://github.com/lyswhut/lx-music-desktop/releases/download/v2.12.7/lx-music-desktop-2.12.7-x64.dmg"
  end

  name "LX Music"
  desc "Cross-platform music player"
  homepage "https://github.com/lyswhut/lx-music-desktop"

  app "LX Music.app"

  auto_updates true
end
