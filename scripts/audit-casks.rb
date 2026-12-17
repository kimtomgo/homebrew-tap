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

def sha256_declarations(source, cask)
  arch = {}
  if (match = source.match(/^\s*sha256\s+arm:\s*"([0-9a-f]{64})"\s*,\s*intel:\s*"([0-9a-f]{64})"/im))
    arch = { "arm" => match[1], "intel" => match[2] }
  elsif (match = source.match(/^\s*sha256\s+"([0-9a-f]{64})"/i))
    arch = { "default" => match[1] }
  else
    fail!("#{cask}: missing or unsupported SHA-256 declaration")
  end
  arch
end

def expand_url(template, version, arch, cask)
  value = template.gsub("\#{version}", version.to_s)
                  .gsub("\#{arch}", arch.to_s)
  fail!("#{cask}: unresolved URL interpolation in #{value}") if value.include?("\#{")
  value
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
    fail!("#{cask}: asset download failed: #{stderr.strip} #{stdout.strip}") unless status.success?
    actual = Digest::SHA256.file(file).hexdigest
    fail!("#{cask}: SHA-256 mismatch (expected #{expected}, got #{actual})") unless actual == expected.downcase
    puts "PASS #{cask}: SHA-256 #{actual}"
  end
end

def audit_cask(path)
  name = File.basename(path, ".rb")
  source = File.read(path)
  version = source.match(/^\s*version\s+"([^"]+)"/)&.captures&.first
  fail!("#{name}: missing literal version") unless version

  hashes = sha256_declarations(source, name)
  blocks = {}
  source.scan(/^\s*on_(arm|intel) do\s*$(.*?)^\s*end\s*$/m) do |arch, body|
    urls = body.scan(/^\s*url\s+"([^"]+)"/).flatten
    fail!("#{name}: expected exactly one URL in on_#{arch} block") unless urls.length == 1
    blocks[arch] = urls.first
  end

  without_arch_blocks = source.gsub(/^\s*on_(?:arm|intel) do\s*$(.*?)^\s*end\s*$/m, "")
  top_urls = without_arch_blocks.scan(/^\s*url\s+"([^"]+)"/).flatten

  if !blocks.empty?
    fail!("#{name}: cannot mix architecture URL blocks with a top-level URL") unless top_urls.empty?
    fail!("#{name}: architecture URL blocks and SHA declarations do not match") unless blocks.keys.sort == hashes.keys.sort
    blocks.each do |arch, template|
      verify_asset!("#{name} (#{arch})", expand_url(template, version, nil, name), hashes.fetch(arch))
    end
  elsif hashes.key?("default") && top_urls.length == 1
    verify_asset!(name, expand_url(top_urls.first, version, nil, name), hashes.fetch("default"))
  elsif hashes.keys.sort == %w[arm intel] && top_urls.length == 1 && top_urls.first.include?("\#{arch}")
    { "arm" => "arm64", "intel" => "x64" }.each do |arch, asset_arch|
      verify_asset!("#{name} (#{arch})", expand_url(top_urls.first, version, asset_arch, name), hashes.fetch(arch))
    end
  else
    fail!("#{name}: unsupported or ambiguous URL/SHA-256 layout; use one URL+SHA, matching on_arm/on_intel blocks, or an arch-interpolated URL with ARM/Intel SHA values")
  end
end

cask_paths = Dir[File.join(ROOT, "Casks", "*.rb")].sort
fail!("No Casks/*.rb files found") if cask_paths.empty?

cask_paths.each { |path| audit_cask(path) }
puts "All #{cask_paths.length} Casks passed GitHub release URL and SHA-256 verification."
