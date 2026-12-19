#!/usr/bin/env ruby
# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "update"


class FetchTextRetryTest < Minitest::Test
  BODY = "checksum payload"

  def response(code, body = "", headers = {})
    klass = Net::HTTPResponse::CODE_CLASS_TO_OBJ[code.to_s[0]]
    result = klass.new("1.1", code.to_s, "test")
    headers.each { |key, value| result[key] = value }
    result.instance_variable_set(:@read, true)
    result.instance_variable_set(:@body, body)
    result
  end

  def test_retries_http_429_then_succeeds
    calls = 0
    delays = []
    requester = lambda do |_uri, _request|
      calls += 1
      calls == 1 ? response(429) : response(200, BODY)
    end
    assert_equal BODY, fetch_text("https://example.test/checksums", http_request: requester,
                                  sleeper: ->(seconds) { delays << seconds })
    assert_equal 2, calls
    assert_equal [1], delays
  end

  def test_retries_rate_limited_403_then_succeeds
    calls = 0
    delays = []
    requester = lambda do |_uri, _request|
      calls += 1
      calls == 1 ? response(403, "API rate limit exceeded", { "Retry-After" => "3" }) : response(200, BODY)
    end
    assert_equal BODY, fetch_text("https://example.test/checksums", http_request: requester,
                                  sleeper: ->(seconds) { delays << seconds })
    assert_equal 2, calls
    assert_equal [3], delays
  end

  def test_retries_http_5xx_then_succeeds
    calls = 0
    delays = []
    requester = lambda do |_uri, _request|
      calls += 1
      calls == 1 ? response(503) : response(200, BODY)
    end
    assert_equal BODY, fetch_text("https://example.test/checksums", http_request: requester,
                                  sleeper: ->(seconds) { delays << seconds })
    assert_equal 2, calls
    assert_equal [1], delays
  end

  def test_retries_temporary_network_error_then_succeeds
    calls = 0
    delays = []
    requester = lambda do |_uri, _request|
      calls += 1
      raise IOError, "temporary connection reset" if calls == 1
      response(200, BODY)
    end
    assert_equal BODY, fetch_text("https://example.test/checksums", http_request: requester,
                                  sleeper: ->(seconds) { delays << seconds })
    assert_equal 2, calls
    assert_equal [1], delays
  end

  def test_does_not_retry_non_transient_4xx
    calls = 0
    requester = lambda do |_uri, _request|
      calls += 1
      response(404)
    end
    error = assert_raises(RuntimeError) do
      fetch_text("https://example.test/checksums", http_request: requester, sleeper: ->(_seconds) {})
    end
    assert_match(/HTTP 404/, error.message)
    assert_equal 1, calls
  end

  def test_stops_after_three_retryable_responses
    calls = 0
    requester = lambda do |_uri, _request|
      calls += 1
      response(503)
    end
    error = assert_raises(RuntimeError) do
      fetch_text("https://example.test/checksums", http_request: requester, sleeper: ->(_seconds) {})
    end
    assert_match(/after 3 attempts/, error.message)
    assert_equal 3, calls
  end

  def test_rejects_oversized_checksum_response
    requester = ->(_uri, _request) { response(200, "x" * (5 * 1024 * 1024 + 1)) }
    error = assert_raises(RuntimeError) do
      fetch_text("https://example.test/checksums", http_request: requester, sleeper: ->(_seconds) {})
    end
    assert_match(/exceeds 5 MiB/, error.message)
  end
end

class RetryableResponseTest < Minitest::Test
  def response(code, body = "", headers = {})
    klass = Net::HTTPResponse::CODE_CLASS_TO_OBJ[code.to_s[0]]
    result = klass.new("1.1", code.to_s, "test")
    headers.each { |key, value| result[key] = value }
    result.instance_variable_set(:@read, true)
    result.instance_variable_set(:@body, body)
    result
  end

  def test_retries_408_and_429
    assert retryable_response?(response(408))
    assert retryable_response?(response(429))
  end

  def test_retries_403_only_when_rate_limit_is_explicit
    assert retryable_response?(response(403, "API rate limit exceeded"))
    assert retryable_response?(response(403, "", { "X-RateLimit-Remaining" => "0" }))
    assert retryable_response?(response(403, "", { "Retry-After" => "5" }))
    refute retryable_response?(response(403, "Resource not accessible by integration"))
  end

  def test_rate_limit_reset_header_controls_retry_delay
    reset_at = Time.now.to_i + 12
    assert_equal 12, retry_delay_for_response(response(403, "", {
      "X-RateLimit-Remaining" => "0", "X-RateLimit-Reset" => reset_at.to_s
    }), 0)
  end

  def test_secondary_rate_limit_without_header_uses_safe_wait
    assert_equal 30, retry_delay_for_response(response(403, "secondary rate limit"), 0)
  end
end

class AssetSelectorTest < Minitest::Test
  def test_parses_supported_selectors
    assert_equal %w[all arm intel], parse_assets("all=^app$|arm=^arm$|intel=^intel$").keys
  end

  def test_rejects_duplicate_selector_keys
    error = assert_raises(RuntimeError) { parse_assets("arm=^arm-a$|arm=^arm-b$") }
    assert_match(/Duplicate asset selector keys/, error.message)
  end

  def test_rejects_unknown_selector_keys
    assert_raises(RuntimeError) { parse_assets("x64=^app$") }
  end
end

class ChecksumParserTest < Minitest::Test
  HASH_A = "a" * 64
  HASH_B = "b" * 64
  ASSET = "Nagram-7.5.2.1-beta-linux-x86_64.tar.xz"

  def test_gnu_sha256sum_format
    assert_equal HASH_A, checksum_from_text("#{HASH_A}  #{ASSET}\n", ASSET)
  end

  def test_gnu_binary_marker_and_relative_path
    assert_equal HASH_A, checksum_from_text("#{HASH_A} *./dist/#{ASSET}\n", ASSET)
  end

  def test_bsd_shasum_format
    assert_equal HASH_A, checksum_from_text("SHA256 (#{ASSET}) = #{HASH_A}\n", ASSET)
  end

  def test_filename_first_format
    assert_equal HASH_A, checksum_from_text("#{ASSET}: #{HASH_A}\n", ASSET)
  end

  def test_markdown_release_note_row
    assert_equal HASH_A, checksum_from_text("| #{ASSET} | #{HASH_A} |\n", ASSET)
  end

  def test_does_not_match_similar_filename
    assert_nil checksum_from_text("#{HASH_A}  other-#{ASSET}\n", ASSET)
  end

  def test_rejects_conflicting_entries
    text = "#{HASH_A}  #{ASSET}\n#{HASH_B}  #{ASSET}\n"
    assert_raises(RuntimeError) { checksum_from_text(text, ASSET) }
  end

  def test_rejects_multiple_hashes_on_one_target_line
    text = "#{ASSET}: #{HASH_A} #{HASH_B}"
    error = assert_raises(RuntimeError) { checksum_from_text(text, ASSET) }
    assert_match(/Ambiguous SHA256 entry/, error.message)
  end
end

class ReleaseMetadataTest < Minitest::Test
  HASH = "c" * 64

  def test_extracts_version_and_every_arch_sha_in_one_pass
    content = <<~RUBY
      cask "demo" do
        version "1.2.3"
        sha256 arm: "#{ "a" * 64 }", intel: "#{ "b" * 64 }"
      end
    RUBY
    metadata = extract_metadata(content)
    assert_equal "1.2.3", metadata[:version]
    assert_equal ["a" * 64, "b" * 64], metadata[:sha256]
  end

  def test_same_version_is_not_an_upgrade
    assert same_version?("0.6.0", "0.6.0")
  end

  def test_new_version_is_an_upgrade
    refute same_version?("0.6.0", "0.6.1")
  end

  def test_missing_current_version_is_not_treated_as_same
    refute same_version?(nil, "0.6.0")
  end

  def test_github_asset_digest_has_explicit_provenance
    digest, source = upstream_digest(
      { "name" => "app.dmg", "digest" => "sha256:#{HASH}" },
      { "assets" => [] }
    )
    assert_equal HASH, digest
    assert_equal "GitHub Release API assets[].digest", source
  end
end

class BuildNumberTest < Minitest::Test
  def test_loon_build_number_increases_without_changing_homebrew_version
    tag = "0.6.0(1030)"
    version = tag.match(/^(\d+\.\d+\.\d+)/)[1]
    build = Integer(tag.match(/^\d+\.\d+\.\d+\((\d+)\)/)[1], 10)
    assert_equal "0.6.0", version
    assert_equal 1030, build
    assert_operator build, :>, 1029
  end
end

class TapConfigurationTest < Minitest::Test
  def test_casks_with_macos_artifacts_declare_macos_support
    Dir.glob(File.expand_path("../Casks/*.rb", __dir__)).each do |path|
      content = File.read(path, encoding: "UTF-8")
      next unless content.match?(/^\s*(?:app|pkg)\s/)

      assert_match(/^\s*depends_on\s+(?::macos|macos:)/, content,
                   "#{path} must explicitly declare macOS support")
    end
  end

  def test_linux_formula_restricts_architecture_to_available_binary
    content = File.read(File.expand_path("../Formula/nagram-qt.rb", __dir__), encoding: "UTF-8")
    assert_match(/^\s*depends_on arch: :x86_64$/, content)
  end

  def test_every_enabled_definition_has_required_metadata
    Dir.glob(File.expand_path("../{Casks,Formula}/*.rb", __dir__)).each do |path|
      content = File.read(path, encoding: "UTF-8")
      next unless rule(content, "update") && rule(content, "update") != "disabled"

      refute_includes content, "\\n", "#{path} contains a literal backslash-n"
      assert rule(content, "sha256-source"), "#{path} is missing tap-sha256-source"
      assert rule(content, "url-source"), "#{path} is missing tap-url-source"
      assert rule(content, "assets"), "#{path} is missing tap-assets"
      if rule(content, "build-regex")
        assert rule(content, "version-regex"), "#{path} has build-regex without version-regex"
        assert_match(/^# tap-build: \d+$/, content, "#{path} is missing tap-build")
      end
    end
  end
end


class ManifestUrlResolutionTest < Minitest::Test
  def test_resolves_version_placeholders_in_manifest_url
    template = 'https://github.com/example/app/releases/download/v#{version}/app-#{version}.dmg'
    assert_equal "https://github.com/example/app/releases/download/v1.2.3/app-1.2.3.dmg",
                 resolve_manifest_url(template, "1.2.3")
  end

  def test_preserves_static_manifest_url
    url = "https://example.test/app-1.2.3.dmg"
    assert_equal url, resolve_manifest_url(url, "1.2.3")
  end

  def test_rejects_unresolved_version_placeholder_without_version
    error = assert_raises(RuntimeError) { resolve_manifest_url('https://example.test/#{version}.dmg', nil) }
    assert_match(/Cannot resolve version placeholder/, error.message)
  end
end


class EndToEndUpdateTest < Minitest::Test
  def test_loon_build_only_upgrade_updates_sha_url_and_build_but_not_homebrew_version
    original = <<~RUBY
      # tap-update: github-release Loon0x00/Loon4Mac
      # tap-release-api: https://api.github.com/repos/Loon0x00/Loon4Mac/releases?per_page=100
      # tap-version-regex: ^(\\d+\\.\\d+\\.\\d+)
      # tap-build-regex: ^\\d+\\.\\d+\\.\\d+\\((\\d+)\\)
      # tap-build: 1030
      # tap-sha256-source: GitHub Release asset digest field
      # tap-assets: all=^Loon-.*\.dmg$
      # tap-url-source: GitHub Release asset browser_download_url
      cask "loon" do
        version "0.6.0"
        sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
        url "https://example.invalid/Loon-1030.dmg"
      end
    RUBY
    digest = "d" * 64
    release = {
      "tag_name" => "0.6.0(1031)",
      "draft" => false,
      "assets" => [{
        "name" => "Loon-0.6.0-beta-1031.dmg",
        "browser_download_url" => "https://github.com/Loon0x00/Loon4Mac/releases/download/0.6.0(1031)/Loon-0.6.0-beta-1031.dmg",
        "digest" => "sha256:#{digest}"
      }]
    }
    Dir.mktmpdir do |dir|
      path = File.join(dir, "loon.rb")
      File.write(path, original)
      status, detail = process(path, release_payload: [release])
      result = File.read(path)
      assert_equal :updated, status
      assert_includes detail, "build 1030 -> 1031"
      assert_match(/^\s+version "0\.6\.0"$/, result)
      assert_match(/^# tap-build: 1031$/, result)
      assert_includes result, digest
      assert_includes result, "https://github.com/Loon0x00/Loon4Mac/releases/download/0.6.0(1031)/Loon-0.6.0-beta-1031.dmg"
      summary = commit_detail(path)
      assert_includes summary, "loon 0.6.0(1031)"
      assert_includes summary, "sha256=#{digest}"
    end
  end

  def test_same_version_does_not_rewrite_sha_or_url
    original = <<~RUBY
      # tap-update: github-release example/app
      # tap-release-api: https://api.github.com/repos/example/app/releases?per_page=100
      # tap-version-regex: ^v?(.+)$
      # tap-sha256-source: API digest
      # tap-assets: all=^app-.*\.dmg$
      # tap-url-source: GitHub Release asset browser_download_url
      cask "app" do
        version "1.0.0"
        sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
        url "https://example.invalid/app-1.0.0.dmg"
      end
    RUBY
    release = {
      "tag_name" => "v1.0.0",
      "draft" => false,
      "assets" => [{
        "name" => "app-1.0.0.dmg",
        "browser_download_url" => "https://github.com/example/app/releases/download/v1.0.0/app-1.0.0.dmg",
        "digest" => "sha256:#{"b" * 64}"
      }]
    }
    Dir.mktmpdir do |dir|
      path = File.join(dir, "app.rb")
      File.write(path, original)
      status, = process(path, release_payload: [release])
      assert_equal :unchanged, status
      assert_equal original, File.read(path)
    end
  end
end

class RetryDelayTest < Minitest::Test
  def test_numeric_retry_after_is_honored_and_capped
    assert_equal 12, retry_delay("12", 0)
    assert_equal 30, retry_delay("90", 0)
  end

  def test_http_date_retry_after_is_supported
    future = (Time.now + 8).httpdate
    delay = retry_delay(future, 0)
    assert_operator delay, :>=, 0
    assert_operator delay, :<=, 8
  end

  def test_invalid_retry_after_uses_exponential_backoff
    assert_equal 1, retry_delay("invalid", 0)
    assert_equal 2, retry_delay("", 1)
  end
end

class ReleasePaginationTest < Minitest::Test
  def api_response(body, link = nil)
    response = Net::HTTPOK.new("1.1", "200", "OK")
    response.instance_variable_set(:@read, true)
    response.instance_variable_set(:@body, JSON.generate(body))
    response["Link"] = link if link
    response
  end

  def test_follows_next_link_until_last_page
    calls = []
    pages = [
      api_response([{ "tag_name" => "v1" }], '<https://api.github.com/repos/example/app/releases?per_page=100&page=2>; rel="next"'),
      api_response([{ "tag_name" => "v2" }])
    ]
    requester = lambda do |uri|
      calls << uri.to_s
      pages.shift
    end
    result = nil
    api_request_stub = lambda do |uri|
      requester.call(uri)
    end
    result = get_release_pages("https://api.github.com/repos/example/app/releases?per_page=100", request: api_request_stub)
    assert_equal %w[v1 v2], result.map { |item| item.fetch("tag_name") }
    assert_equal 2, calls.length
    assert_includes calls.last, "page=2"
  end

  def test_rejects_pagination_to_another_host
    first = api_response([], '<https://attacker.example/releases?page=2>; rel="next"')
    error = assert_raises(RuntimeError) do
      get_release_pages("https://api.github.com/repos/example/app/releases?per_page=100", request: ->(_uri) { first })
    end
    assert_match(/Unsafe GitHub API pagination URL/, error.message)
  end

  def test_rejects_more_than_maximum_pages
    pages = Array.new(2) do |index|
      api_response([], %(<https://api.github.com/repos/example/app/releases?per_page=100&page=#{index + 2}>; rel="next"))
    end
    error = assert_raises(RuntimeError) do
      get_release_pages("https://api.github.com/repos/example/app/releases?per_page=100", max_pages: 2, request: ->(_uri) { pages.shift })
    end
    assert_match(/exceeded 2 pages/, error.message)
  end
end

class ChecksumSafetyTest < Minitest::Test
  def test_rejects_non_https_checksum_url
    error = assert_raises(RuntimeError) do
      fetch_text("http://example.test/checksum", http_request: ->(*) { flunk "request must not run" })
    end
    assert_match(/Unsupported checksum URL scheme/, error.message)
  end

  def test_rejects_checksum_url_with_credentials
    error = assert_raises(RuntimeError) do
      fetch_text("https://user:pass@example.test/checksum", http_request: ->(*) { flunk "request must not run" })
    end
    assert_match(/Invalid checksum URL/, error.message)
  end

  def test_rejects_conflicting_checksum_assets
    asset_a = { "name" => "SHA256SUMS", "browser_download_url" => "https://example.test/a" }
    asset_b = { "name" => "checksums.txt", "browser_download_url" => "https://example.test/b" }
    text_fetcher = lambda do |url|
      url.end_with?("/a") ? "#{ "a" * 64 }  app.dmg" : "#{ "b" * 64 }  app.dmg"
    end
    error = assert_raises(RuntimeError) do
      upstream_digest({ "name" => "app.dmg" }, { "assets" => [asset_a, asset_b] }, text_fetcher: text_fetcher)
    end
    assert_match(/Conflicting SHA256 values/, error.message)
  end
end


class ChecksumConsistencyTest < Minitest::Test
  HASH_A = "a" * 64
  HASH_B = "b" * 64

  def test_conflicting_entries_in_one_manifest_fail_closed
    asset = { "name" => "SHA256SUMS", "browser_download_url" => "https://example.test/checksums" }
    fetcher = ->(_url) { "#{HASH_A}  app.dmg\n#{HASH_B}  app.dmg\n" }
    error = assert_raises(RuntimeError) do
      upstream_digest({ "name" => "app.dmg" }, { "assets" => [asset] }, text_fetcher: fetcher)
    end
    assert_match(/Conflicting SHA256 entries/, error.message)
  end

  def test_sidecar_and_release_notes_must_agree
    asset = { "name" => "app.dmg.sha256", "browser_download_url" => "https://example.test/app.dmg.sha256" }
    release = { "assets" => [asset], "body" => "#{HASH_B}  app.dmg" }
    fetcher = ->(_url) { "#{HASH_A}  app.dmg" }
    error = assert_raises(RuntimeError) do
      upstream_digest({ "name" => "app.dmg" }, release, text_fetcher: fetcher)
    end
    assert_match(/Conflicting SHA256 values/, error.message)
  end

  def test_unavailable_manifest_can_fall_back_to_valid_release_notes
    asset = { "name" => "SHA256SUMS", "browser_download_url" => "https://example.test/checksums" }
    release = { "assets" => [asset], "body" => "#{HASH_A}  app.dmg" }
    digest, source = upstream_digest({ "name" => "app.dmg" }, release,
                                     text_fetcher: ->(_url) { raise IOError, "offline" })
    assert_equal HASH_A, digest
    assert_includes source, "release body"
  end
end

class ReleaseSelectionTest < Minitest::Test
  def test_selects_newest_release_containing_all_requested_assets
    content = <<~RUBY
      # tap-update: github-release example/app
      # tap-release-api: https://api.github.com/repos/example/app/releases?per_page=100
      # tap-version-regex: ^v?(.+)$
      # tap-sha256-source: API digest
      # tap-assets: all=^app-.*\\.dmg$
      # tap-url-source: GitHub Release asset browser_download_url
      cask "app" do
        version "1.0.0"
        sha256 "#{ "a" * 64 }"
        url "https://example.test/app-1.0.0.dmg"
      end
    RUBY
    release = lambda do |version, date|
      { "tag_name" => "v#{version}", "published_at" => date, "draft" => false,
        "assets" => [{ "name" => "app-#{version}.dmg", "browser_download_url" => "https://github.com/example/app/releases/download/v#{version}/app-#{version}.dmg",
                       "digest" => "sha256:#{ "b" * 64 }" }] }
    end
    Dir.mktmpdir do |dir|
      path = File.join(dir, "app.rb")
      File.write(path, content)
      status, detail = process(path, release_payload: [release.call("1.2.0", "2026-01-01"),
                                                        release.call("1.1.0", "2025-01-01")])
      assert_equal :updated, status
      assert_includes detail, "1.0.0 -> 1.2.0"
      assert_includes File.read(path), 'version "1.2.0"'
    end
  end

  def test_ignores_draft_release
    content = <<~RUBY
      # tap-update: github-release example/app
      # tap-release-api: https://api.github.com/repos/example/app/releases?per_page=100
      # tap-version-regex: ^v?(.+)$
      # tap-sha256-source: API digest
      # tap-assets: all=^app-.*\\.dmg$
      # tap-url-source: GitHub Release asset browser_download_url
      cask "app" do
        version "1.0.0"
        sha256 "#{ "a" * 64 }"
        url "https://example.test/app-1.0.0.dmg"
      end
    RUBY
    draft = { "tag_name" => "v2.0.0", "draft" => true,
              "assets" => [{ "name" => "app-2.0.0.dmg", "digest" => "sha256:#{ "b" * 64 }",
                             "browser_download_url" => "https://example.test/app-2.0.0.dmg" }] }
    Dir.mktmpdir do |dir|
      path = File.join(dir, "app.rb")
      File.write(path, content)
      status, = process(path, release_payload: [draft])
      assert_equal :skipped, status
      assert_equal content, File.read(path)
    end
  end
end



class ReleaseSafetyTest < Minitest::Test
  CONTENT = <<~RUBY
    # tap-update: github-release example/app
    # tap-release-api: https://api.github.com/repos/example/app/releases?per_page=100
    # tap-version-regex: ^v?(.+)$
    # tap-sha256-source: API digest
    # tap-assets: all=^app-.*\\.dmg$
    # tap-url-source: GitHub Release asset browser_download_url
    cask "app" do
      version "1.0.0"
      sha256 "#{ "a" * 64 }"
      url "https://example.test/app-1.0.0.dmg"
    end
  RUBY

  def release(tag, url = "https://github.com/example/app/releases/download/#{tag}/app-#{tag.delete_prefix('v')}.dmg")
    { "tag_name" => tag, "draft" => false,
      "assets" => [{ "name" => "app-#{tag.delete_prefix('v')}.dmg", "browser_download_url" => url,
                     "digest" => "sha256:#{ "b" * 64 }" }] }
  end

  def test_rejects_version_downgrade
    Dir.mktmpdir do |dir|
      path = File.join(dir, "app.rb")
      File.write(path, CONTENT)
      error = assert_raises(RuntimeError) { process(path, release_payload: [release("v0.9.0")]) }
      assert_match(/version regression/, error.message)
      assert_equal CONTENT, File.read(path)
    end
  end

  def test_rejects_non_github_release_asset_url
    Dir.mktmpdir do |dir|
      path = File.join(dir, "app.rb")
      File.write(path, CONTENT)
      error = assert_raises(RuntimeError) do
        process(path, release_payload: [release("v1.1.0", "https://attacker.example/app.dmg")])
      end
      assert_match(/Unsafe GitHub Release asset URL/, error.message)
      assert_equal CONTENT, File.read(path)
    end
  end

  def test_rejects_non_https_release_asset_url
    Dir.mktmpdir do |dir|
      path = File.join(dir, "app.rb")
      File.write(path, CONTENT)
      error = assert_raises(RuntimeError) do
        process(path, release_payload: [release("v1.1.0", "http://example.test/app.dmg")])
      end
      assert_match(/Unsafe GitHub Release asset URL/, error.message)
      assert_equal CONTENT, File.read(path)
    end
  end
end


class UpdaterHardeningTest < Minitest::Test
  def test_rejects_non_standard_version_comparison_instead_of_bypassing_gate
    content = ReleaseSafetyTest::CONTENT.sub('version "1.0.0"', 'version "release-one"')
    Dir.mktmpdir do |dir|
      path = File.join(dir, "app.rb")
      File.write(path, content)
      error = assert_raises(RuntimeError) { process(path, release_payload: [ReleaseSafetyTest.new("helper").release("v2.0.0")]) }
      assert_match(/Cannot safely compare non-standard versions/, error.message)
      assert_equal content, File.read(path)
    end
  end

  def test_allows_only_explicitly_authorized_retag_and_consumes_authorization
    content = ReleaseSafetyTest::CONTENT.sub(
      '# tap-url-source: GitHub Release asset browser_download_url',
      "# tap-url-source: GitHub Release asset browser_download_url\n# tap-allow-retag: v1.0.0"
    )
    Dir.mktmpdir do |dir|
      path = File.join(dir, "app.rb")
      File.write(path, content)
      release = ReleaseSafetyTest.new("helper").release("v1.0.0")
      release["assets"][0]["digest"] = "sha256:#{'c' * 64}"
      status, detail = process(path, release_payload: [release])
      assert_equal :updated, status
      assert_match(/retag authorized/, detail)
      refute_match(/^# tap-allow-retag:/, File.read(path))
      assert_includes File.read(path), 'c' * 64
    end
  end

  def test_rejects_retag_authorization_for_different_tag
    content = ReleaseSafetyTest::CONTENT.sub(
      '# tap-url-source: GitHub Release asset browser_download_url',
      "# tap-url-source: GitHub Release asset browser_download_url\n# tap-allow-retag: v1.0.1"
    )
    Dir.mktmpdir do |dir|
      path = File.join(dir, "app.rb")
      File.write(path, content)
      error = assert_raises(RuntimeError) do
        process(path, release_payload: [ReleaseSafetyTest.new("helper").release("v1.0.0")])
      end
      assert_match(/Retag authorization is for/, error.message)
      assert_equal content, File.read(path)
    end
  end
end


class AggregateManifestTest < Minitest::Test
  def test_updates_one_cask_without_overwriting_other_casks
    Dir.mktmpdir do |dir|
      write_manifest_entry(dir, "casks", "loon", { old_version: "1.0", new_version: "1.1" })
      write_manifest_entry(dir, "casks", "maccheck", { old_version: "2.0", new_version: "2.1" })
      records = JSON.parse(File.read(File.join(dir, "casks.json")))
      assert_equal %w[loon maccheck], records.keys.sort
      assert_equal "loon", records.fetch("loon").fetch("token")
      assert_equal "1.1", records.fetch("loon").fetch("new_version")
    end
  end

  def test_formulae_are_written_to_a_separate_file_even_for_same_token
    Dir.mktmpdir do |dir|
      write_manifest_entry(dir, "casks", "nagram-qt", { new_version: "7.5.2.3-beta" })
      write_manifest_entry(dir, "formulae", "nagram-qt", { new_version: "7.5.2.3-beta" })
      casks = JSON.parse(File.read(File.join(dir, "casks.json")))
      formulae = JSON.parse(File.read(File.join(dir, "formulae.json")))
      assert_equal ["nagram-qt"], casks.keys
      assert_equal ["nagram-qt"], formulae.keys
      refute_equal File.join(dir, "casks.json"), File.join(dir, "formulae.json")
    end
  end

  def test_rejects_malformed_existing_manifest_without_overwriting_it
    Dir.mktmpdir do |dir|
      path = File.join(dir, "casks.json")
      File.write(path, "not json")
      assert_raises(JSON::ParserError) do
        write_manifest_entry(dir, "casks", "loon", { new_version: "1.1" })
      end
      assert_equal "not json", File.read(path)
    end
  end
end

class ManifestRecordTest < Minitest::Test
  def test_manifest_records_versions_builds_and_all_architecture_hashes_only
    arm_hash = "a" * 64
    intel_hash = "b" * 64
    before = <<~RUBY
      # tap-build: 10
      version "1.0.0"
      sha256 arm: "#{arm_hash}", intel: "#{intel_hash}"
    RUBY
    after = <<~RUBY
      # tap-build: 11
      version "1.1.0"
      sha256 arm: "#{"c" * 64}", intel: "#{"d" * 64}"
    RUBY
    record = build_manifest_entry(
      token: "sample", before: before, after: after,
      upstream_repo: "example/sample", upstream_tag: "v1.1.0",
      updated_at: "2026-12-20T00:00:00Z"
    )
    assert_equal "1.0.0", record.fetch(:old_version)
    assert_equal "1.1.0", record.fetch(:new_version)
    assert_equal "10", record.fetch(:old_build)
    assert_equal "11", record.fetch(:new_build)
    assert_equal [arm_hash, intel_hash], record.fetch(:old_sha256)
    assert_equal ["c" * 64, "d" * 64], record.fetch(:new_sha256)
    assert_equal "example/sample", record.fetch(:upstream_repo)
    assert_equal "v1.1.0", record.fetch(:upstream_tag)
    refute record.key?(:old_url)
    refute record.key?(:new_url)
    refute record.key?(:old_asset_urls)
    refute record.key?(:new_asset_urls)
  end

  def test_default_updated_at_uses_utc_plus_eight
    record = build_manifest_entry(
      token: "sample", before: 'version "1.0.0"\\n', after: 'version "1.1.0"\\n',
      upstream_repo: "example/sample", upstream_tag: "v1.1.0"
    )
    assert_equal "+08:00", Time.iso8601(record.fetch(:updated_at)).strftime("%:z")
  end
end
