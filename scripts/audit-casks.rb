#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "open3"
require "tmpdir"
require "uri"

ROOT = File.expand_path("..", __dir__)

def fail!(message)
  warn "ERROR: #{message}"
  exit 1
end

def read_cask(name)
  path = File.join(ROOT, "Casks", "#{name}.rb")
  fail!("Missing #{path}") unless File.file?(path)

  File.read(path)
end

def github_release_url!(url, cask)
  uri = URI(url)
  unless uri.scheme == "https" && uri.host == "github.com" &&
         uri.path.match?(%r{\A/[^/]+/[^/]+/releases/download/[^/]+/[^/]+\z})
    fail!("#{cask}: asset URL is not a GitHub Releases download URL: #{url}")
  end
end

def verify_asset!(cask, url, expected)
  fail!("#{cask}: invalid SHA-256: #{expected}") unless expected.match?(/\A[0-9a-f]{64}\z/i)

  github_release_url!(url, cask)
  Dir.mktmpdir("tap-audit") do |dir|
    file = File.join(dir, "asset")
    stdout, stderr, status = Open3.capture3(
      "curl", "--fail", "--location", "--silent", "--show-error",
      "--retry", "3", "--retry-all-errors", "--connect-timeout", "20",
      "--max-time", "900", "--output", file, url
    )
    fail!("#{cask}: GitHub asset download failed: #{stderr.strip} #{stdout.strip}") unless status.success?
    actual = Digest::SHA256.file(file).hexdigest
    fail!("#{cask}: SHA-256 mismatch (expected #{expected}, got #{actual})") unless actual == expected.downcase
    puts "PASS #{cask}: GitHub asset downloaded; SHA-256 #{actual}"
  end
end

reza = read_cask("reza")
arm_sha = reza.match(/sha256 arm:\s*"([0-9a-f]{64})"/i)&.captures&.first
intel_sha = reza.match(/intel:\s*"([0-9a-f]{64})"/i)&.captures&.first
arm_url = reza.match(/on_arm do\s+url "([^"]+)"/m)&.captures&.first
intel_url = reza.match(/on_intel do\s+url "([^"]+)"/m)&.captures&.first
fail!("reza: missing ARM/Intel URL or SHA-256 stanza") unless [arm_sha, intel_sha, arm_url, intel_url].all?
verify_asset!("reza (ARM64)", arm_url, arm_sha)
verify_asset!("reza (Intel)", intel_url, intel_sha)

lx_music = read_cask("lx-music")
lx_version = lx_music.match(/^\s*version "([^"]+)"/)&.captures&.first
lx_arm_sha = lx_music.match(/sha256 arm:\s*"([0-9a-f]{64})"/i)&.captures&.first
lx_intel_sha = lx_music.match(/intel:\s*"([0-9a-f]{64})"/i)&.captures&.first
lx_url_template = lx_music.match(/^\s*url "([^"]+)"/)&.captures&.first
fail!("lx-music: missing version, URL template, or ARM/Intel SHA-256 stanza") unless [lx_version, lx_arm_sha, lx_intel_sha, lx_url_template].all?
lx_arm_url = lx_url_template.gsub("\#{version}", lx_version).gsub("\#{arch}", "arm64")
lx_intel_url = lx_url_template.gsub("\#{version}", lx_version).gsub("\#{arch}", "x64")
verify_asset!("lx-music (ARM64)", lx_arm_url, lx_arm_sha)
verify_asset!("lx-music (Intel)", lx_intel_url, lx_intel_sha)


%w[loon nagram-qt].each do |name|
  source = read_cask(name)
  sha = source.match(/sha256\s+"([0-9a-f]{64})"/i)&.captures&.first
  url = source.match(/^\s*url "([^"]+)"/)&.captures&.first
  fail!("#{name}: missing URL or SHA-256 stanza") unless sha && url
  verify_asset!(name, url, sha)
end

puts "All GitHub release assets and SHA-256 checks passed."
