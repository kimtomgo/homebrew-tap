#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "json"
require "open3"
require "tmpdir"
require "uri"

ROOT = File.expand_path("..", __dir__)
ARCHITECTURES_PATH = File.join(ROOT, "metadata", "architectures.json")
MAX_ASSET_SIZE = 1_073_741_824
REDIRECT_HOSTS = %w[github.com release-assets.githubusercontent.com objects.githubusercontent.com github-releases.githubusercontent.com].freeze

def architecture_mapping(cask)
  config = JSON.parse(File.read(ARCHITECTURES_PATH))
  mapping = config.fetch("default").merge(config.fetch("casks", {}).fetch(cask, {}))
  unless mapping.keys.sort == %w[arm intel] && mapping.values.all? { |value| value.is_a?(String) && value.match?(/\A[a-zA-Z0-9._-]+\z/) } && mapping.values.uniq.length == 2
    fail!("#{cask}: invalid architecture mapping in metadata/architectures.json")
  end
  mapping
rescue JSON::ParserError, KeyError => e
  fail!("Invalid architecture mapping: #{e.message}")
end

def fail!(message)
  raise ArgumentError, message
end

# A deliberately small parser for the URL/SHA subset used by this tap.
# It is not a general Homebrew Cask DSL parser. Unknown URL-bearing blocks
# and unsupported declarations are rejected rather than guessed.
def parse_cask(source, cask, arch_mapping = architecture_mapping(cask))
  lines = source.lines
  stack = []
  version_values = []
  sha_lines = []
  top_urls = []
  arch_urls = {}
  url_count = 0
  arch_blocks = []

  lines.each_with_index do |line, index|
    stripped = line.strip
    next if stripped.empty? || stripped.start_with?("#")

    if stripped.match?(/\Aurl\b/)
      url_count += 1
      match = line.match(/\A\s*url\s+"([^"]+)"\s*\z/)
      fail!("#{cask}: unsupported or dynamic URL declaration on line #{index + 1}") unless match

      case stack
      when [:cask]
        top_urls << match[1]
      when [:cask, :arm], [:cask, :intel]
        arch = stack.last
        fail!("#{cask}: duplicate URL in on_#{arch} block") if arch_urls.key?(arch)
        arch_urls[arch] = match[1]
      else
        fail!("#{cask}: URL inside an unsupported or nested block on line #{index + 1}")
      end
      next
    end

    if stack == [:cask] && stripped.match?(/\Aversion\b/)
      version_values << line
    elsif stack == [:cask] && stripped.match?(/\Asha256\b/)
      sha_lines << [line, index]
    elsif stripped.match?(/\A(?:version|sha256)\b/) && stack != [:cask]
      fail!("#{cask}: version/SHA declarations must be at Cask top level")
    end

    if (match = stripped.match(/\Aon_(arm|intel)\s+do\s*\z/))
      arch = match[1].to_sym
      fail!("#{cask}: architecture block must be directly inside the Cask") unless stack == [:cask]
      fail!("#{cask}: duplicate on_#{arch} block") if arch_blocks.include?(arch)
      arch_blocks << arch
      stack << arch
    elsif stripped.match?(/\A.*\bdo(?:\s*\|.*\|)?\s*\z/)
      if stack.empty?
        fail!("#{cask}: expected a Cask block before nested blocks") unless stripped.match?(/\Acask\s+"[^"]+"\s+do\s*\z/)
        stack << :cask
      else
        stack << :unknown
      end
    elsif stripped == "end"
      fail!("#{cask}: unexpected end on line #{index + 1}") if stack.empty?
      stack.pop
    end
  end

  fail!("#{cask}: unterminated Cask or conditional block") unless stack.empty?
  fail!("#{cask}: expected exactly one literal version declaration") unless version_values.length == 1
  version = version_values.first.match(/\A\s*version\s+"([^"]+)"\s*\z/)&.captures&.first
  fail!("#{cask}: unsupported version syntax") unless version
  fail!("#{cask}: expected exactly one SHA-256 declaration") unless sha_lines.length == 1

  sha_index = sha_lines.first[1]
  sha_source = lines[sha_index..].take_while.with_index do |line, offset|
    offset.zero? || line.match?(/\A\s+(?:intel:|arm:)/)
  end.join
  hashes = if (match = sha_source.match(/\A\s*sha256\s+"([0-9a-f]{64})"\s*\z/i))
    { "default" => match[1].downcase }
  elsif (match = sha_source.match(/\A\s*sha256\s+arm:\s*"([0-9a-f]{64})"[ \t]*,[ \t]*\n[ \t]*intel:\s*"([0-9a-f]{64})"\s*\z/i))
    { "arm" => match[1].downcase, "intel" => match[2].downcase }
  else
    fail!("#{cask}: unsupported SHA syntax; use one literal SHA or an ARM/Intel pair")
  end

  plans = []
  if !arch_urls.empty?
    fail!("#{cask}: cannot mix architecture URL blocks with a top-level URL") unless top_urls.empty?
    actual_arches = arch_urls.keys.map(&:to_s).sort
    if hashes.key?("default")
      fail!("#{cask}: a single SHA is valid only with exactly one architecture URL block") unless actual_arches.length == 1
      arch = actual_arches.first
      template = arch_urls.fetch(arch.to_sym)
      fail!("#{cask}: dynamic URL interpolation is unsupported in architecture blocks") if template.include?("\#{")
      plans << [arch, expand_url(template, version, nil, cask), hashes.fetch("default")]
    else
      fail!("#{cask}: URL architecture blocks must exactly match declared architecture SHA values") unless actual_arches == hashes.keys.sort
      arch_urls.each do |arch, template|
        fail!("#{cask}: dynamic URL interpolation is unsupported in architecture blocks") if template.include?("\#{")
        plans << [arch.to_s, expand_url(template, version, nil, cask), hashes.fetch(arch.to_s)]
      end
    end
  elsif top_urls.length == 1 && hashes.key?("default")
    fail!("#{cask}: dynamic URL interpolation is unsupported for a single SHA") if top_urls.first.include?("\#{")
    plans << [nil, expand_url(top_urls.first, version, nil, cask), hashes.fetch("default")]
  elsif top_urls.length == 1 && hashes.keys.sort == %w[arm intel] &&
        top_urls.first.include?("\#{version}") && top_urls.first.include?("\#{arch}")
    arch_mapping.each do |arch, asset_arch|
      plans << [arch, expand_url(top_urls.first, version, asset_arch, cask), hashes.fetch(arch)]
    end
  else
    fail!("#{cask}: unsupported or ambiguous URL/SHA layout")
  end

  fail!("#{cask}: parsed URL count does not match declared URL count") unless top_urls.length + arch_urls.length == url_count
  plans
end

def expand_url(template, version, arch, cask)
  value = template.gsub("\#{version}", version.to_s)
                  .gsub("\#{arch}", arch.to_s)
  fail!("#{cask}: unresolved URL interpolation in #{value}") if value.include?("\#{")
  value
end

def github_release_url!(url, cask)
  uri = URI(url)
  unless uri.scheme == "https" && uri.host == "github.com" && uri.port == 443 &&
         uri.userinfo.nil? && uri.query.nil? && uri.fragment.nil? &&
         URI::DEFAULT_PARSER.unescape(uri.path).match?(%r{\A/[A-Za-z0-9_.()-]+/[A-Za-z0-9_.()-]+/releases/download/[A-Za-z0-9_.()-]+/[A-Za-z0-9_.()+-]+\z})
    fail!("#{cask}: asset URL must be a clean HTTPS GitHub Releases URL without credentials, custom ports, query, or fragment")
  end
rescue URI::InvalidURIError => e
  fail!("#{cask}: invalid asset URL: #{e.message}")
end

def validate_redirect_url!(url, cask)
  uri = URI(url)
  unless uri.scheme == "https" && REDIRECT_HOSTS.include?(uri.host) &&
         uri.userinfo.nil? && uri.fragment.nil? && uri.port == 443
    fail!("#{cask}: unsafe redirect destination: #{url}")
  end
  uri
rescue URI::InvalidURIError => e
  fail!("#{cask}: invalid redirect URL: #{e.message}")
end

def verify_asset!(cask, url, expected)
  fail!("#{cask}: invalid SHA-256: #{expected}") unless expected.match?(/\A[0-9a-f]{64}\z/i)

  github_release_url!(url, cask)
  Dir.mktmpdir("tap-audit") do |dir|
    file = File.join(dir, "asset")
    stdout, stderr, status = Open3.capture3(
      "curl", "--fail", "--location", "--silent", "--show-error",
      "--proto", "=https", "--proto-redir", "=https", "--max-redirs", "5",
      "--retry", "3", "--retry-all-errors", "--connect-timeout", "20",
      "--max-time", "900", "--max-filesize", MAX_ASSET_SIZE.to_s,
      "--output", file, "--write-out", "%{url_effective}", url
    )
    fail!("#{cask}: asset download failed: #{stderr.strip}") unless status.success?
    validate_redirect_url!(stdout.strip, cask)
    size = File.size(file)
    fail!("#{cask}: asset exceeds #{MAX_ASSET_SIZE} bytes") if size > MAX_ASSET_SIZE
    actual = Digest::SHA256.file(file).hexdigest
    fail!("#{cask}: SHA-256 mismatch (expected #{expected}, got #{actual})") unless actual == expected.downcase
    puts "PASS #{cask}: SHA-256 #{actual}"
  end
end

def audit_cask(path)
  name = File.basename(path, ".rb")
  parse_cask(File.read(path), name).each do |arch, url, expected|
    label = arch ? "#{name} (#{arch})" : name
    verify_asset!(label, url, expected)
  end
end

if $PROGRAM_NAME == __FILE__
  cask_paths = Dir[File.join(ROOT, "Casks", "*.rb")].sort
  fail!("No Casks/*.rb files found") if cask_paths.empty?

  cask_paths.each { |path| audit_cask(path) }
  puts "All #{cask_paths.length} Casks passed supported URL/SHA syntax and GitHub release checksum verification."
end
