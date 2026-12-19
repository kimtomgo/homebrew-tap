#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

ROOT = File.expand_path("..", __dir__)
API_HEADERS = {
  "Accept" => "application/vnd.github+json",
  "X-GitHub-Api-Version" => "2022-11-28",
  "User-Agent" => "kimtomgo-homebrew-tap-updater"
}.freeze
SHA256_RE = /\A[0-9a-f]{64}\z/i

def get_json(url)
  uri = URI(url)
  3.times do |attempt|
    begin
      request = Net::HTTP::Get.new(uri, API_HEADERS)
      request["Authorization"] = "Bearer #{ENV['GITHUB_TOKEN']}" if ENV["GITHUB_TOKEN"]
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                 open_timeout: 10, read_timeout: 30) { |http| http.request(request) }
      unless response.is_a?(Net::HTTPSuccess)
        raise "GitHub API HTTP #{response.code}: #{response.body.to_s[0, 300]}"
      end
      return JSON.parse(response.body)
    rescue StandardError
      raise if attempt == 2
      sleep(2**attempt)
    end
  end
end

def rule(content, name)
  value = content[/^\s*# tap-#{Regexp.escape(name)}: (.+?)\s*$/, 1]
  return nil unless value
  value.sub(/\Agithub-release\s+/, "").strip
end

def parse_assets(raw)
  raw.split("|").to_h do |entry|
    key, pattern = entry.split("=", 2)
    raise "Invalid asset rule: #{entry}" if key.to_s.empty? || pattern.to_s.empty?
    [key, Regexp.new(pattern)]
  end
end

def fetch_text(url)
  uri = URI(url)
  request = Net::HTTP::Get.new(uri, API_HEADERS)
  request["Authorization"] = "Bearer #{ENV['GITHUB_TOKEN']}" if ENV["GITHUB_TOKEN"]
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                             open_timeout: 10, read_timeout: 30) { |http| http.request(request) }
  raise "HTTP #{response.code} fetching checksum source" unless response.is_a?(Net::HTTPSuccess)
  response.body.force_encoding("UTF-8")
end

def checksum_from_text(text, asset_name)
  escaped = Regexp.escape(asset_name)
  line = text.lines.find { |item| item.match?(/\b([0-9a-f]{64})\b.*#{escaped}|#{escaped}.*\b([0-9a-f]{64})\b/i) }
  return unless line
  match = line.match(/\b[0-9a-f]{64}\b/i)
  match && match[0].downcase
end

def upstream_digest(asset, release)
  name = asset.fetch("name")
  digest = asset["digest"].to_s.sub(/\Asha256:/i, "")
  return digest.downcase if SHA256_RE.match?(digest)

  checksum_assets = Array(release["assets"]).select do |item|
    item["name"].match?(/\A(?:SHA256SUMS?(?:\.txt)?|checksums?\.txt|.*\.sha256(?:sum)?)\z/i)
  end
  checksum_assets.each do |source|
    begin
      value = checksum_from_text(fetch_text(source.fetch("browser_download_url")), name)
      return value if value
    rescue StandardError => error
      warn "Checksum source #{source['name']} unavailable: #{error.message}"
    end
  end

  [".sha256", ".sha256sum", ".sha256.txt"].each do |suffix|
    sidecar = Array(release["assets"]).find { |item| item["name"] == "#{name}#{suffix}" }
    next unless sidecar
    begin
      value = fetch_text(sidecar.fetch("browser_download_url"))[/\b[0-9a-f]{64}\b/i, 0]
      return value.downcase if value
    rescue StandardError => error
      warn "Checksum sidecar #{sidecar['name']} unavailable: #{error.message}"
    end
  end

  value = checksum_from_text(release["body"].to_s, name)
  return value if value
  raise "No valid upstream SHA256 found for #{name} (tried asset digest, release checksum files, sidecars, release notes)"
end

def replace_sha(content, selected)
  hashes = selected.transform_values { |asset| upstream_digest(asset, @current_release) }

  if hashes.key?("all")
    pattern = /(^\s*sha256\s+)"([0-9a-f]{64})"/i
    raise "Cannot locate a single SHA256 field" unless content.match?(pattern)
    content.sub!(pattern) { "#{$1}\"#{hashes.fetch('all')}\"" }
  else
    hashes.each do |arch, digest|
      pattern = /(^\s*sha256\s+.*?\b#{Regexp.escape(arch)}:\s*)"([0-9a-f]{64})"/im
      raise "Cannot locate #{arch} SHA256 field" unless content.match?(pattern)
      content.sub!(pattern) { "#{$1}\"#{digest}\"" }
    end
  end
  content
end

def replace_static_urls(content, selected)
  static_lines = content.scan(/^\s*url\s+"([^"]+)"\s*$/).flatten
  return content if static_lines.empty? || static_lines.all? { |url| url.include?('#{') }
  raise "Mixed static and templated URL definitions need manual review" if static_lines.any? { |url| url.include?('#{') }

  ordered = selected.sort_by { |key, _| key == "all" ? 0 : (key == "arm" ? 1 : (key == "intel" ? 2 : 3)) }
  raise "Static URL count (#{static_lines.length}) does not match selected release assets (#{ordered.length})" unless static_lines.length == ordered.length

  index = 0
  content.gsub(/^([ \t]*url\s+")[^"]+(")\s*$/) do
    asset = ordered.fetch(index).last
    index += 1
    "#{$1}#{asset.fetch('browser_download_url')}#{$2}"
  end
end

def process(path)
  content = File.read(path, encoding: "UTF-8")
  repo = rule(content, "update")
  return [:skipped, "no updater rule"] unless repo && repo != "disabled"

  api_source = rule(content, "release-api")
  expected_api = "https://api.github.com/repos/#{repo}/releases/latest"
  raise "Release API source mismatch; expected #{expected_api}" unless api_source == expected_api

  sha_source = rule(content, "sha256-source")
  raise "Missing SHA256 source declaration" unless sha_source
  url_source = rule(content, "url-source")
  unless url_source&.start_with?("GitHub Release asset browser_download_url")
    raise "Unsupported or missing download URL source declaration"
  end

  raw_rules = rule(content, "assets")
  return [:skipped, "no asset selectors"] unless raw_rules

  release = get_json(expected_api)
  return [:skipped, "latest release is draft"] if release["draft"]

  version_pattern = rule(content, "version-regex") || "^v?(.+)$"
  match = release.fetch("tag_name").match(Regexp.new(version_pattern))
  raise "Tag #{release['tag_name']} does not match version rule" unless match && match[1]
  new_version = match[1]

  selectors = parse_assets(raw_rules)
  assets = Array(release["assets"])
  selected = selectors.to_h do |key, pattern|
    matches = assets.select { |item| item.fetch("name").match?(pattern) }
    raise "Expected exactly one release asset for #{key}=#{pattern}; found #{matches.length}" unless matches.length == 1
    [key, matches.first]
  end

  @current_release = release
  updated = content.dup
  old_version = updated[/^\s*version\s+"([^"]+)"/, 1]
  if old_version
    updated.sub!(/(^\s*version\s+")[^"]+(")/, "\\1#{new_version}\\2")
  end
  updated = replace_sha(updated, selected)
  updated = replace_static_urls(updated, selected)

  return [:unchanged, "already at #{new_version}"] if updated == content
  File.write(path, updated)
  detail = old_version ? "#{old_version} -> #{new_version}" : "updated release assets (version inferred from URL)"
  [:updated, detail]
end

requested = ARGV.map(&:strip).reject(&:empty?).uniq
files = Dir.glob(File.join(ROOT, "{Casks,Formula}/*.rb")).sort
available = files.map { |path| File.basename(path, ".rb") }
unknown = requested - available
failed = unknown.map { |token| "unknown package: #{token}" }
files.select! { |path| requested.include?(File.basename(path, ".rb")) } unless requested.empty?

changed = []
files.each do |path|
  token = File.basename(path, ".rb")
  begin
    status, detail = process(path)
    puts "#{status.upcase}: #{token}: #{detail}"
    changed << path if status == :updated
  rescue StandardError => error
    warn "FAILED: #{token}: #{error.message}"
    failed << token
  end
end

changed_output = changed.map { |path| path.delete_prefix(ROOT + "/") }.join(" ")
if ENV["GITHUB_OUTPUT"]
  File.open(ENV.fetch("GITHUB_OUTPUT"), "a") do |file|
    file.puts "changed=#{changed_output}"
    file.puts "failed=#{failed.join(',')}"
  end
end
if ENV["GITHUB_STEP_SUMMARY"]
  File.open(ENV.fetch("GITHUB_STEP_SUMMARY"), "a") do |file|
    file.puts "### Homebrew tap update"
    file.puts "- Updated: #{changed.length}"
    file.puts "- Failed: #{failed.length}"
    file.puts "- Failures: #{failed.join(', ')}" unless failed.empty?
  end
end
puts "Changed files: #{changed.length}; failed: #{failed.length}"
