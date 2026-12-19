#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "net/http"
require "uri"
require "fileutils"

ROOT = File.expand_path("..", __dir__)
API_HEADERS = {
  "Accept" => "application/vnd.github+json",
  "X-GitHub-Api-Version" => "2022-11-28",
  "User-Agent" => "kimtomgo-homebrew-tap-updater"
}.freeze

def get_json(url)
  uri = URI(url)
  3.times do |attempt|
    begin
      request = Net::HTTP::Get.new(uri, API_HEADERS)
      request["Authorization"] = "Bearer #{ENV['GITHUB_TOKEN']}" if ENV["GITHUB_TOKEN"]
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 10, read_timeout: 20) do |http|
        http.request(request)
      end
      raise "GitHub API HTTP #{response.code}: #{response.body.to_s[0, 300]}" unless response.is_a?(Net::HTTPSuccess)
      return JSON.parse(response.body)
    rescue StandardError
      raise if attempt == 2
      sleep(2**attempt)
    end
  end
end

def parse_assets(raw)
  raw.split("|").to_h do |entry|
    key, pattern = entry.split("=", 2)
    raise "Invalid asset rule: #{entry}" if key.to_s.empty? || pattern.to_s.empty?
    [key, Regexp.new(pattern)]
  end
end

def replace_sha(content, selected)
  hashes = selected.transform_values do |asset|
    digest = asset["digest"].to_s
    value = digest.sub(/\Asha256:/i, "")
    raise "Missing upstream SHA256 for #{asset['name']}" unless value.match?(/\A[0-9a-f]{64}\z/i)
    value.downcase
  end

  if hashes.key?("all")
    content.sub!(/(sha256\s+)("[0-9a-f]{64}")/i) { "#{$1}\"#{hashes['all']}\"" }
  else
    hashes.each do |arch, digest|
      label = arch == "arm" ? "arm" : arch
      pattern = /(\b#{Regexp.escape(label)}:\s*)("[0-9a-f]{64}")/i
      raise "Cannot locate #{label} SHA256 field" unless content.match?(pattern)
      content.sub!(pattern) { "#{$1}\"#{digest}\"" }
    end
  end
  content
end

def process(path)
  content = File.read(path)
  repo = content[/^\s*# tap-update: github-release ([^\s]+)\s*$/, 1]
  return [:skipped, "no updater rule"] unless repo

  raw_rules = content[/^\s*# tap-assets: (.+)$/, 1]
  return [:skipped, "no asset selectors"] unless raw_rules

  release = get_json("https://api.github.com/repos/#{repo}/releases/latest")
  return [:skipped, "latest release is draft"] if release["draft"]

  version_pattern = content[/^\s*# tap-version-regex: (.+)$/, 1] || "^v?(.+)$"
  match = release.fetch("tag_name").match(Regexp.new(version_pattern))
  raise "Tag #{release['tag_name']} does not match version rule" unless match && match[1]
  new_version = match[1]

  selectors = parse_assets(raw_rules)
  selected = selectors.to_h do |key, pattern|
    asset = Array(release["assets"]).find { |item| item["name"].match?(pattern) }
    raise "No release asset matches #{key}=#{pattern}" unless asset
    [key, asset]
  end

  updated = content.dup
  old_version = updated[/^\s*version\s+"([^"]+)"/, 1]
  raise "Cannot locate version field" unless old_version
  updated.sub!(/(^\s*version\s+")[^"]+(")/, "\\1#{new_version}\\2")
  updated = replace_sha(updated, selected)

  static_urls = selected.sort_by { |key, _| key == "all" ? 0 : (key == "arm" ? 1 : 2) }.map { |_, asset| asset.fetch("browser_download_url") }
  url_index = 0
  updated = updated.gsub(/(^\s*url\s+")([^"]+)(")/) do |line|
    if Regexp.last_match(2).include?("#" + "{")
      line
    else
      url = static_urls[url_index]
      url_index += 1
      raise "Not enough selected assets for static URL entries" unless url
      "#{Regexp.last_match(1)}#{url}#{Regexp.last_match(3)}"
    end
  end

  return [:unchanged, "already at #{new_version}"] if updated == content
  File.write(path, updated)
  [:updated, "#{old_version} -> #{new_version}"]
end

requested = ARGV.map(&:strip).reject(&:empty?)
files = Dir.glob(File.join(ROOT, "{Casks,Formula}/*.rb")).sort
files.select! { |path| requested.include?(File.basename(path, ".rb")) } unless requested.empty?
changed = []
failed = []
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

File.write(ENV.fetch("GITHUB_OUTPUT"), "changed=#{changed.map { |p| p.delete_prefix(ROOT + "/") }.join(" ")}\n") if ENV["GITHUB_OUTPUT"]
puts "Changed files: #{changed.length}; failed: #{failed.length}"
