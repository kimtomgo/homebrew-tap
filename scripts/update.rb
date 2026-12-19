#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "net/http"
require "uri"
require "socket"
require "timeout"
require "openssl"
require "time"
require "rubygems/version"
require "rbconfig"
require "fileutils"

ROOT = File.expand_path("..", __dir__)
API_HEADERS = {
  "Accept" => "application/vnd.github+json",
  "X-GitHub-Api-Version" => "2022-11-28",
  "User-Agent" => "kimtomgo-homebrew-tap-updater"
}.freeze
SHA256_RE = /\A[0-9a-f]{64}\z/i # strict upstream SHA-256 validation

def api_request(uri)
  3.times do |attempt|
    begin
      request = Net::HTTP::Get.new(uri, API_HEADERS)
      request["Authorization"] = "Bearer #{ENV['GITHUB_TOKEN']}" if ENV["GITHUB_TOKEN"]
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                 open_timeout: 10, read_timeout: 30) { |http| http.request(request) }
      return response if response.is_a?(Net::HTTPSuccess)

      unless retryable_response?(response)
        raise "GitHub API HTTP #{response.code}: #{response.body.to_s[0, 300]}"
      end
      raise "GitHub API HTTP #{response.code} after 3 attempts" if attempt == 2

      sleep(retry_delay_for_response(response, attempt))
    rescue IOError, EOFError, SocketError, SystemCallError, Timeout::Error,
           Net::HTTPBadResponse, Net::ProtocolError, OpenSSL::SSL::SSLError => error
      raise "GitHub API request failed after 3 attempts: #{error.class}: #{error.message}" if attempt == 2
      sleep(2**attempt)
    end
  end
end

def retryable_response?(response)
  code = response.code.to_i
  return true if code == 408 || code == 429 || code.between?(500, 599)
  return false unless code == 403

  response["retry-after"] || response["x-ratelimit-remaining"] == "0" ||
    response.body.to_s.match?(/secondary rate limit|rate limit exceeded/i)
end

def retry_delay_for_response(response, attempt)
  retry_after = response["retry-after"].to_s
  return retry_delay(retry_after, attempt) unless retry_after.empty?

  reset = response["x-ratelimit-reset"].to_s
  return retry_delay([reset.to_i - Time.now.to_i, 0].max.to_s, attempt) if reset.match?(/\A\d+\z/)
  return 30 if response.code.to_i == 403 && retryable_response?(response)

  retry_delay("", attempt)
end

def retry_delay(value, attempt)
  text = value.to_s.strip
  if text.match?(/\A\d+\z/)
    [text.to_i, 30].min
  elsif !text.empty?
    begin
      [[(Time.httpdate(text) - Time.now).ceil, 0].max, 30].min
    rescue ArgumentError
      2**attempt
    end
  else
    2**attempt
  end
end

def get_json(url)
  uri = URI(url)
  response = api_request(uri)
  JSON.parse(response.body)
rescue JSON::ParserError => error
  raise "Invalid JSON from GitHub API: #{error.message}"
end

def get_release_pages(url, max_pages: 10, request: method(:api_request))
  uri = URI(url)
  releases = []
  max_pages.times do |page_index|
    raise "Unexpected GitHub API pagination host: #{uri.host}" unless uri.host == "api.github.com"
    response = request.call(uri)
    payload = JSON.parse(response.body)
    raise "Expected an array from GitHub Releases API" unless payload.is_a?(Array)
    releases.concat(payload)
    next_link = response["link"].to_s.split(",").find { |part| part.match?(/rel="next"/) }
    break unless next_link
    match = next_link.match(/<([^>]+)>/)
    raise "Malformed GitHub API pagination Link header" unless match
    next_uri = URI(match[1])
    safe_release_path = next_uri.path.match?(%r{\A/repos/[^/]+/[^/]+/releases\z}) ||
                        next_uri.path.match?(%r{\A/repositories/\d+/releases\z})
    unless next_uri.scheme == "https" && next_uri.host == "api.github.com" && safe_release_path
      raise "Unsafe GitHub API pagination URL: #{next_uri.host}#{next_uri.path}"
    end
    uri = next_uri
    raise "GitHub Releases pagination exceeded #{max_pages} pages" if page_index == max_pages - 1
  end
  releases
rescue JSON::ParserError => error
  raise "Invalid JSON from GitHub Releases API: #{error.message}"
end
def rule(content, name)
  value = content[/^\s*# tap-#{Regexp.escape(name)}: (.+?)\s*$/, 1]
  return nil unless value
  value.sub(/\Agithub-release\s+/, "").strip
end

def parse_assets(raw)
  entries = raw.split("|", -1)
  parsed = entries.map do |entry|
    key, pattern = entry.split("=", 2)
    unless %w[all arm intel].include?(key) && !pattern.to_s.empty?
      raise "Invalid asset rule: #{entry}"
    end
    [key, Regexp.new(pattern)]
  end
  keys = parsed.map(&:first)
  raise "Duplicate asset selector keys: #{keys.tally.select { |_key, count| count > 1 }.keys.join(', ')}" unless keys.uniq == keys

  parsed.to_h
end

def fetch_text(url, http_request: nil, sleeper: ->(seconds) { sleep(seconds) })
  uri = URI(url)
  http_request ||= lambda do |request_uri, request|
    body = +""
    response = nil
    Net::HTTP.start(request_uri.host, request_uri.port, use_ssl: true,
                    open_timeout: 10, read_timeout: 30) do |http|
      http.request(request) do |res|
        response = res
        if res.content_length && res.content_length > 5 * 1024 * 1024
          raise "Checksum response exceeds 5 MiB limit"
        end
        res.read_body do |chunk|
          raise "Checksum response exceeds 5 MiB limit" if body.bytesize + chunk.bytesize > 5 * 1024 * 1024
          body << chunk
        end
      end
    end
    response.instance_variable_set(:@tap_body, body)
    response
  end

  6.times do |redirect|
    raise "Unsupported checksum URL scheme: #{uri.scheme}" unless uri.scheme == "https"
    raise "Invalid checksum URL" if uri.host.to_s.empty? || uri.userinfo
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

      response = response.first if response.is_a?(Array)
      retryable = retryable_response?(response)
      break unless retryable
      if attempt == 2
        raise "HTTP #{response.code} fetching checksum source after 3 attempts"
      end
      sleeper.call(retry_delay_for_response(response, attempt))
    end

    if response.is_a?(Net::HTTPRedirection)
      raise "Too many redirects fetching checksum source" if redirect == 5
      location = response["location"]
      raise "Redirect without Location fetching checksum source" unless location
      uri = URI.join(uri.to_s, location)
      next
    end
    raise "HTTP #{response.code} fetching checksum source" unless response.is_a?(Net::HTTPSuccess)
    body = if response.instance_variable_defined?(:@tap_body)
             response.instance_variable_get(:@tap_body)
           elsif response.body
             response.body.to_s
           else
             ""
           end
    raise "Checksum response exceeds 5 MiB limit" if body.bytesize > 5 * 1024 * 1024
    return body.dup.force_encoding("UTF-8")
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
    candidates = right + left
    raise "Ambiguous SHA256 entry for #{target}" if candidates.length > 1
    matches << candidates.first.downcase if candidates.length == 1
  end

  matches.uniq!
  raise "Conflicting SHA256 entries for #{target}" if matches.length > 1
  matches.first
end

def upstream_digest(asset, release, text_fetcher: method(:fetch_text))
  name = asset.fetch("name")
  digest = asset["digest"].to_s.sub(/\Asha256:/i, "")
  return [digest.downcase, "GitHub Release API assets[].digest"] if SHA256_RE.match?(digest)

  checksum_assets = Array(release["assets"]).select do |item|
    filename = item["name"].to_s
    filename.match?(/\A(?:sha-?256(?:sum)?s?(?:[._-].*)?|checksums?(?:[._-].*)?|.*[._-]sha-?256(?:sum)?(?:[._-].*)?)\z/i) &&
      !filename.match?(/sha-?512|sha-?1|md5/i)
  end
  discovered = []
  checksum_assets.each do |source|
    begin
      body = text_fetcher.call(source.fetch("browser_download_url"))
    rescue StandardError => error
      warn "Checksum source #{source['name']} unavailable: #{error.message}"
      next
    end
    value = checksum_from_text(body, name)
    discovered << [value, "GitHub Release checksum asset: #{source.fetch('name')}"] if value
  end

  [".sha256", ".sha256sum", ".sha256.txt", ".sha-256", ".sha256sum.txt"].each do |suffix|
    sidecar = Array(release["assets"]).find { |item| item["name"].casecmp?("#{name}#{suffix}") }
    next unless sidecar
    begin
      body = text_fetcher.call(sidecar.fetch("browser_download_url"))
    rescue StandardError => error
      warn "Checksum sidecar #{sidecar['name']} unavailable: #{error.message}"
      next
    end
    value = checksum_from_text(body, name)
    hashes = body.scan(/(?<![0-9a-f])[0-9a-f]{64}(?![0-9a-f])/i).map(&:downcase).uniq
    value ||= hashes.first if hashes.length == 1
    discovered << [value, "GitHub Release sidecar: #{sidecar.fetch('name')}"] if value && SHA256_RE.match?(value)
  end

  release_note_hash = checksum_from_text(release["body"].to_s, name)
  discovered << [release_note_hash, "GitHub Release notes (release body)"] if release_note_hash
  distinct = discovered.map(&:first).uniq
  raise "Conflicting SHA256 values across upstream sources for #{name}" if distinct.length > 1
  return [discovered.first.first, discovered.map(&:last).join('; ')] if distinct.length == 1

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

def resolve_manifest_url(url, version)
  return url unless url&.include?('#{version}')
  raise "Cannot resolve version placeholder in manifest URL without a version" if version.nil?

  url.gsub('#{version}', version)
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

def validate_release_asset_url!(url, repo, asset_name)
  uri = URI(url)
  expected_path = "/#{repo}/releases/download/"
  unless uri.scheme == "https" && uri.host == "github.com" && uri.port == 443 &&
         uri.userinfo.nil? && uri.fragment.nil? && uri.path.start_with?(expected_path)
    raise "Unsafe GitHub Release asset URL for #{asset_name}: expected github.com/#{repo}/releases/download/"
  end
  uri
rescue URI::InvalidURIError
  raise "Invalid GitHub Release asset URL for #{asset_name}"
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

  payload = release_payload || get_release_pages(api_source)
  releases = (payload.is_a?(Array) ? payload : [payload]).reject { |item| item["draft"] }
  releases.sort_by! { |item| item["published_at"].to_s }.reverse!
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
  if old_version = extract_metadata(content).fetch(:version)
    begin
      if Gem::Version.new(new_version) < Gem::Version.new(old_version)
        raise "Upstream version regression: #{old_version} -> #{new_version}"
      end
    rescue ArgumentError => error
      raise "Cannot safely compare non-standard versions #{old_version.inspect} and #{new_version.inspect}; add an explicit package comparison rule (#{error.message})"
    end
  end
  selected.each_value do |asset|
    validate_release_asset_url!(asset.fetch("browser_download_url"), repo, asset.fetch("name"))
  end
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
  raise "Upstream build regression: #{old_build} -> #{new_build}" if
    !version_upgrade && !new_build.nil? && !old_build.nil? && new_build < old_build

  retag_authorization = rule(content, "allow-retag")
  if retag_authorization && retag_authorization != tag
    raise "Retag authorization is for #{retag_authorization}, not #{tag}"
  end
  retag_upgrade = !version_upgrade && !build_upgrade && retag_authorization == tag
  unless version_upgrade || build_upgrade || retag_upgrade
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
  updated.gsub!(/^# tap-allow-retag:.*\n?/, "") if retag_upgrade

  return [:unchanged, "already at #{new_version}"] if updated == content
  File.write(path, updated)
  detail = if build_upgrade
             "#{new_version} build #{old_build || 'unknown'} -> #{new_build} (Homebrew version unchanged)"
           elsif retag_upgrade
             "#{new_version} retag authorized by tap-allow-retag: #{tag}"
           elsif old_version
             "#{old_version} -> #{new_version}"
           else
             "updated release assets (version inferred from URL)"
           end
  [:updated, detail]
end

def build_manifest_entry(token:, before:, after:, upstream_repo:, upstream_tag:, updated_at: Time.now.getlocal("+08:00").iso8601)
  old_meta = extract_metadata(before)
  new_meta = extract_metadata(after)
  {
    token: token,
    updated_at: updated_at,
    old_version: old_meta[:version],
    new_version: new_meta[:version],
    old_build: before[/^# tap-build: (\d+)\s*$/, 1],
    new_build: after[/^# tap-build: (\d+)\s*$/, 1],
    old_sha256: old_meta[:sha256],
    new_sha256: new_meta[:sha256],
    upstream_repo: upstream_repo,
    upstream_tag: upstream_tag
  }
end

def write_manifest_entry(directory, kind, token, entry)
  raise "Invalid manifest kind: #{kind}" unless %w[casks formulae].include?(kind)
  raise "Invalid manifest token: #{token.inspect}" if token.to_s.empty? || token.include?("/")

  FileUtils.mkdir_p(directory)
  path = File.join(directory, "#{kind}.json")
  records = if File.file?(path)
              parsed = JSON.parse(File.read(path, encoding: "UTF-8"))
              raise "Manifest must contain a JSON object: #{path}" unless parsed.is_a?(Hash)
              parsed
            else
              {}
            end
  normalized = entry.transform_keys(&:to_s).merge("token" => token)
  records[token] = normalized
  temporary = "#{path}.tmp.#{Process.pid}"
  File.write(temporary, JSON.pretty_generate(records) + "\n")
  File.rename(temporary, path)
  path
ensure
  File.delete(temporary) if defined?(temporary) && temporary && File.exist?(temporary)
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
  manifest_warnings = []
  results = Hash.new(0)
  results[:failed] = unknown.length
  files.each do |path|
    token = File.basename(path, ".rb")
    begin
      before = File.read(path, encoding: "UTF-8")
      status, detail = process(path)
      if status == :updated
        unless system(RbConfig.ruby, "-c", path, out: File::NULL, err: File::NULL)
          File.write(path, before)
          raise "Generated Ruby definition failed syntax validation; change reverted"
        end
        after = File.read(path, encoding: "UTF-8")
        token_dir = File.join(ROOT, ".github", "update-manifests")
        kind = path.include?("#{File::SEPARATOR}Casks#{File::SEPARATOR}") ? "casks" : "formulae"
        # Package definitions are authoritative; manifest recording is best-effort.
        changed << path unless changed.include?(path)
        manifest = build_manifest_entry(
          token: token, before: before, after: after,
          upstream_repo: rule(after, "update"),
          upstream_tag: @current_release.fetch("tag_name")
        )
        begin
          manifest_path = write_manifest_entry(token_dir, kind, token, manifest)
          changed << manifest_path unless changed.include?(manifest_path)
        rescue StandardError => manifest_error
          warning = "#{kind}/#{token}: manifest recording failed: #{manifest_error.class}: #{manifest_error.message}"
          warn "WARNING: #{warning}"
          manifest_warnings << warning
        end
        changed_details << "#{kind}/#{token}: #{commit_detail(path)}"
      end
      puts "#{status.upcase}: #{token}: #{detail}"
      results[status] += 1
    rescue StandardError => error
      warn "FAILED: #{token}: #{error.message}"
      results[:failed] += 1
      failed << token
    end
  end
  
  changed_output = changed.uniq.map { |path| path.delete_prefix(ROOT + "/") }.join("\n")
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
      file.puts "- Updated: #{results[:updated]}"
      file.puts "- Unchanged: #{results[:unchanged]}"
      file.puts "- Skipped: #{results[:skipped]}"
      file.puts "- Failed: #{results[:failed]}"
      file.puts "- Checked: #{files.length}"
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
