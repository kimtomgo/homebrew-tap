#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "net/http"
require "uri"
require "socket"
require "timeout"
require "openssl"

ROOT = File.expand_path("..", __dir__)
API_HEADERS = {
  "Accept" => "application/vnd.github+json",
  "X-GitHub-Api-Version" => "2022-11-28",
  "User-Agent" => "kimtomgo-homebrew-tap-updater"
}.freeze
SHA256_RE = /\A[0-9a-f]{64}\z/i # strict upstream SHA-256 validation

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

def fetch_text(url, http_request: nil, sleeper: ->(seconds) { sleep(seconds) })
  uri = URI(url)
  http_request ||= lambda do |request_uri, request|
    Net::HTTP.start(request_uri.host, request_uri.port, use_ssl: request_uri.scheme == "https",
                    open_timeout: 10, read_timeout: 30) { |http| http.request(request) }
  end

  6.times do |redirect|
    raise "Unsupported checksum URL scheme: #{uri.scheme}" unless %w[http https].include?(uri.scheme)
    request = Net::HTTP::Get.new(uri)
    request["Accept"] = "application/octet-stream, text/plain, */*"
    request["User-Agent"] = API_HEADERS.fetch("User-Agent")
    request["Authorization"] = "Bearer #{ENV['GITHUB_TOKEN']}" if uri.host == "api.github.com" && ENV["GITHUB_TOKEN"]

    response = nil
    3.times do |attempt|
      begin
        response = http_request.call(uri, request)
      rescue IOError, EOFError, SocketError, SystemCallError, Timeout::Error, Net::HTTPBadResponse,
             Net::ProtocolError, OpenSSL::SSL::SSLError => error
        raise "Checksum request failed after 3 attempts: #{error.class}: #{error.message}" if attempt == 2
        sleeper.call(2**attempt)
        next
      end

      retryable = response.code.to_i == 429 || response.code.to_i.between?(500, 599)
      break unless retryable
      if attempt == 2
        raise "HTTP #{response.code} fetching checksum source after 3 attempts"
      end
      retry_after = response["retry-after"].to_s
      delay = retry_after.match?(/\\A\\d+\\z/) ? [retry_after.to_i, 30].min : 2**attempt
      sleeper.call(delay)
    end

    if response.is_a?(Net::HTTPRedirection)
      raise "Too many redirects fetching checksum source" if redirect == 5
      location = response["location"]
      raise "Redirect without Location fetching checksum source" unless location
      uri = URI.join(uri.to_s, location)
      next
    end
    raise "HTTP #{response.code} fetching checksum source" unless response.is_a?(Net::HTTPSuccess)
    return response.body.to_s.dup.force_encoding("UTF-8")
  end
end

def checksum_from_text(text, asset_name)
  target = File.basename(asset_name).sub(/\A\*/, "")
  escaped = Regexp.escape(target)
  matches = []

  text.each_line do |line|
    hashes = line.scan(/(?<![0-9a-f])[0-9a-f]{64}(?![0-9a-f])/i).map(&:downcase)
    next if hashes.empty?

    if (match = line.match(/\A\s*([0-9a-f]{64})\s+[* ]?(.+?)\s*\z/i))
      filename = match[2].strip.gsub(%r{\A\./}, "")
      matches << match[1].downcase if File.basename(filename) == target
      next
    end

    if (match = line.match(/SHA-?256\s*\(\s*(.+?)\s*\)\s*[:=]\s*([0-9a-f]{64})/i))
      matches << match[2].downcase if File.basename(match[1].strip) == target
      next
    end

    next unless line.match?(/(?<![A-Za-z0-9._-])#{escaped}(?![A-Za-z0-9._-])/i)
    before, after = line.split(/#{escaped}/i, 2)
    right = after.to_s.scan(/(?<![0-9a-f])[0-9a-f]{64}(?![0-9a-f])/i)
    left = before.to_s.scan(/(?<![0-9a-f])[0-9a-f]{64}(?![0-9a-f])/i)
    nearest = right.first || left.last
    matches << nearest.downcase if nearest
  end

  matches.uniq!
  raise "Conflicting SHA256 entries for #{target}" if matches.length > 1
  matches.first
end

def upstream_digest(asset, release)
  name = asset.fetch("name")
  digest = asset["digest"].to_s.sub(/\Asha256:/i, "")
  return [digest.downcase, "GitHub Release API assets[].digest"] if SHA256_RE.match?(digest)

  checksum_assets = Array(release["assets"]).select do |item|
    filename = item["name"].to_s
    filename.match?(/\A(?:sha-?256(?:sum)?s?(?:[._-].*)?|checksums?(?:[._-].*)?|.*[._-]sha-?256(?:sum)?(?:[._-].*)?)\z/i) &&
      !filename.match?(/sha-?512|sha-?1|md5/i)
  end
  checksum_assets.each do |source|
    begin
      value = checksum_from_text(fetch_text(source.fetch("browser_download_url")), name)
      return [value, "GitHub Release checksum asset: #{source.fetch('name')}"] if value
    rescue StandardError => error
      warn "Checksum source #{source['name']} unavailable: #{error.message}"
    end
  end

  [".sha256", ".sha256sum", ".sha256.txt", ".sha-256", ".sha256sum.txt"].each do |suffix|
    sidecar = Array(release["assets"]).find { |item| item["name"].casecmp?("#{name}#{suffix}") }
    next unless sidecar
    begin
      body = fetch_text(sidecar.fetch("browser_download_url"))
      value = checksum_from_text(body, name)
      sidecar_hashes = body.scan(/(?<![0-9a-f])[0-9a-f]{64}(?![0-9a-f])/i).map(&:downcase).uniq
      value ||= sidecar_hashes.first if sidecar_hashes.length == 1
      return [value, "GitHub Release sidecar: #{sidecar.fetch('name')}"] if value && SHA256_RE.match?(value)
    rescue StandardError => error
      warn "Checksum sidecar #{sidecar['name']} unavailable: #{error.message}"
    end
  end

  value = checksum_from_text(release["body"].to_s, name)
  return [value, "GitHub Release notes (release body)"] if value
  raise "No valid upstream SHA256 found for #{name} (tried asset digest, release checksum files, sidecars, release notes)"
end

def replace_sha(content, selected)
  resolved = selected.transform_values { |asset| upstream_digest(asset, @current_release) }
  hashes = resolved.transform_values(&:first)
  sources = resolved.values.map(&:last).uniq
  source_note = "# SHA-256 source: #{sources.join('; ')}"
  if content.match?(/^# SHA-256 source:.*$/)
    content.sub!(/^# SHA-256 source:.*$/, source_note)
  else
    content.sub!(/^(# tap-sha256-source:.*)$/, "\\1\n#{source_note}")
  end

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

def extract_metadata(content)
  version = content[/^\s*version\s+"([^"]+)"/, 1]
  sha256_values = content.scan(/^\s*sha256\s+(.+)$/i).flatten.flat_map do |line|
    line.scan(/"([0-9a-f]{64})"/i).flatten.map(&:downcase)
  end
  { version: version, sha256: sha256_values }
end

def same_version?(current, upstream)
  !current.nil? && current == upstream
end

def commit_detail(path)
  content = File.read(path, encoding: "UTF-8")
  token = File.basename(path, ".rb")
  metadata = extract_metadata(content)
  version = metadata.fetch(:version) || "unknown"
  build = content[/^# tap-build: (\d+)\s*$/, 1]
  version = "#{version}(#{build})" if build
  hashes = metadata.fetch(:sha256)
  digest_text = hashes.each_with_index.map { |hash, index| "sha256#{hashes.length > 1 ? "[#{index + 1}]" : ""}=#{hash}" }.join(" ")
  "#{token} #{version} #{digest_text}"
end

def process(path, release_payload: nil)
  content = File.read(path, encoding: "UTF-8")
  repo = rule(content, "update")
  return [:skipped, "no updater rule"] unless repo && repo != "disabled"

  api_source = rule(content, "release-api")
  expected_api = "https://api.github.com/repos/#{repo}/releases?per_page=100"
  unless api_source == expected_api
    raise "Unsupported Release API source: #{api_source}"
  end

  sha_source = rule(content, "sha256-source")
  raise "Missing SHA256 source declaration" unless sha_source
  url_source = rule(content, "url-source")
  unless url_source&.start_with?("GitHub Release asset browser_download_url")
    raise "Unsupported or missing download URL source declaration"
  end

  raw_rules = rule(content, "assets")
  return [:skipped, "no asset selectors"] unless raw_rules

  payload = release_payload || get_json(api_source)
  releases = payload.is_a?(Array) ? payload : [payload]
  releases = releases.reject { |item| item["draft"] }
  return [:skipped, "no published releases found"] if releases.empty?

  selectors = parse_assets(raw_rules)
  # Pick the newest release that actually contains every requested asset.
  # A repository may publish macOS/Linux assets on different release tags;
  # selecting the newest release globally would incorrectly fail those casks.
  candidates = releases.filter_map do |candidate|
    assets = Array(candidate["assets"])
    matches = selectors.to_h do |key, pattern|
      found = assets.select { |item| item.fetch("name").match?(pattern) }
      [key, found]
    end
    next unless matches.values.all? { |found| found.length == 1 }
    [candidate, matches.transform_values(&:first)]
  end
  return [:skipped, "no published release contains all selected assets"] if candidates.empty?
  release, selected = candidates.first

  tag = release.fetch("tag_name")
  version_pattern = rule(content, "version-regex") || "^v?(.+)$"
  match = tag.match(Regexp.new(version_pattern))
  raise "Tag #{tag} does not match version rule" unless match && match[1]
  new_version = match[1]
  build_pattern = rule(content, "build-regex")
  build_match = build_pattern && tag.match(Regexp.new(build_pattern))
  new_build = build_match && Integer(build_match[1], 10)

  updated = content.dup
  metadata = extract_metadata(updated)
  old_version = metadata.fetch(:version)
  old_build_text = updated[/^# tap-build: (\d+)\s*$/, 1]
  old_build = old_build_text && Integer(old_build_text, 10)
  version_upgrade = !same_version?(old_version, new_version)
  build_upgrade = !build_pattern.nil? && old_version == new_version &&
                  !new_build.nil? && (old_build.nil? || new_build > old_build)
  unless version_upgrade || build_upgrade
    detail = build_pattern ? "already at #{new_version}(#{old_build || 'unknown'}); no newer build" :
                             "already at #{new_version}; SHA-256 and URL refresh skipped"
    return [:unchanged, detail]
  end

  @current_release = release
  if old_version && version_upgrade
    updated.sub!(/(^\s*version\s+")([^"]+)(")/, "\\1#{new_version}\\3")
  end
  if build_pattern
    raise "Tag #{tag} does not match build rule" unless new_build
    if updated.match?(/^# tap-build: \d+\s*$/)
      updated.sub!(/^# tap-build: \d+\s*$/, "# tap-build: #{new_build}")
    else
      updated.sub!(/^(# tap-version-regex:.*)$/, "\\1\\n# tap-build: #{new_build}")
    end
  end
  updated = replace_sha(updated, selected)
  updated = replace_static_urls(updated, selected)

  return [:unchanged, "already at #{new_version}"] if updated == content
  File.write(path, updated)
  detail = if build_upgrade
             "#{new_version} build #{old_build || 'unknown'} -> #{new_build} (Homebrew version unchanged)"
           elsif old_version
             "#{old_version} -> #{new_version}"
           else
             "updated release assets (version inferred from URL)"
           end
  [:updated, detail]
end

if $PROGRAM_NAME == __FILE__
  requested = ARGV.map(&:strip).reject(&:empty?).uniq
  files = Dir.glob(File.join(ROOT, "{Casks,Formula}/*.rb")).sort
  available = files.map { |path| File.basename(path, ".rb") }
  unknown = requested - available
  failed = unknown.map { |token| "unknown package: #{token}" }
  files.select! { |path| requested.include?(File.basename(path, ".rb")) } unless requested.empty?
  
  changed = []
  changed_details = []
  files.each do |path|
    token = File.basename(path, ".rb")
    begin
      status, detail = process(path)
      puts "#{status.upcase}: #{token}: #{detail}"
      if status == :updated
        changed << path
        changed_details << commit_detail(path)
      end
    rescue StandardError => error
      warn "FAILED: #{token}: #{error.message}"
      failed << token
    end
  end
  
  changed_output = changed.map { |path| path.delete_prefix(ROOT + "/") }.join("\n")
  if ENV["GITHUB_OUTPUT"]
    File.open(ENV.fetch("GITHUB_OUTPUT"), "a") do |file|
      file.puts "changed<<TAP_CHANGED_EOF"
      file.puts changed_output
      file.puts "TAP_CHANGED_EOF"
      file.puts "failed=#{failed.join(',')}"
      file.puts "commit_details<<TAP_COMMIT_DETAILS_EOF"
      file.puts changed_details.join("\n")
      file.puts "TAP_COMMIT_DETAILS_EOF"
    end
  end
  if ENV["GITHUB_STEP_SUMMARY"]
    File.open(ENV.fetch("GITHUB_STEP_SUMMARY"), "a") do |file|
      file.puts "### Homebrew tap update"
      file.puts "- Updated: #{changed.length}"
      file.puts "- Failed: #{failed.length}"
      file.puts "- Failures: #{failed.join(', ')}" unless failed.empty?
      unless changed_details.empty?
        file.puts ""
        file.puts "#### Updated versions and SHA-256"
        changed_details.each { |detail| file.puts "- #{detail}" }
      end
    end
  end
  puts "Changed files: #{changed.length}; failed: #{failed.length}"
end
