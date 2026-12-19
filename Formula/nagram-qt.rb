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
  url "https://github.com/NextAlone/Nagram-Qt/releases/download/v7.5.2.3-beta/Nagram-7.5.2.3-beta-linux-x86_64.tar.xz"
  version "7.5.2.3-beta"
  sha256 "0f7b1f4822cc697da2e845a1f2b8f9b40dcacc3eaeed3bb117aba43d50b1cf5f"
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
