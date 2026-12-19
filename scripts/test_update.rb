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
        "browser_download_url" => "https://github.com/example/Loon-1031.dmg",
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
      assert_includes result, "https://github.com/example/Loon-1031.dmg"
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
        "browser_download_url" => "https://example.invalid/replaced.dmg",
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
