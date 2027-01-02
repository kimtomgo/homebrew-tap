# tap-update: NextAlone/Nagram-Qt
# tap-release-api: https://api.github.com/repos/NextAlone/Nagram-Qt/releases?per_page=100
# tap-version-regex: ^v?(.+)$
# tap-assets: all=Nagram-.*-linux-x86_64\.tar\.xz
# tap-url-source: GitHub Release asset browser_download_url
# tap-sha256-source: GitHub Release asset digest, checksum files, sidecars, then release notes
# SHA-256 source: GitHub Release API assets[].digest

class NagramQt < Formula
  desc "Unofficial Telegram Desktop client"
  homepage "https://github.com/NextAlone/Nagram-Qt"
  url "https://github.com/NextAlone/Nagram-Qt/releases/download/v7.6.0.1-beta/Nagram-7.6.0.1-beta-linux-x86_64.tar.xz"
  version "7.6.0.1-beta"
  sha256 "159b5d411dcb119de9ddd9a37849aa441c7383a61e593a90c501070f2eb9d380"
  license "GPL-3.0-only"

  depends_on :linux
  depends_on arch: :x86_64

  def install
    libexec.install Dir["*"]
    binary = libexec/"Nagram"/"Nagram"
    odie "Nagram executable was not found in the release archive" unless binary.exist?
    bin.install_symlink binary
  end

  test do
    assert_predicate bin/"Nagram", :executable?
  end
end
