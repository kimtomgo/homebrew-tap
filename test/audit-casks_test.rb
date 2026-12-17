# frozen_string_literal: true

require "minitest/autorun"
require_relative "../scripts/audit-casks"

class AuditCasksTest < Minitest::Test
  SHA_ARM = "a" * 64
  SHA_INTEL = "b" * 64
  SHA_ONE = "c" * 64

  def cask(body)
    "cask \"fixture\" do\n#{body}\nend\n"
  end

  def test_generic_single_url_and_sha
    plans = parse_cask(cask(<<~RUBY), "fixture")
      version "1.0"
      sha256 "#{SHA_ONE}"
      url "https://github.com/acme/app/releases/download/v1/app.dmg"
    RUBY
    assert_equal [[nil, "https://github.com/acme/app/releases/download/v1/app.dmg", SHA_ONE]], plans
  end

  def test_arm_only_architecture_block_is_supported
    plans = parse_cask(cask(<<~RUBY), "fixture")
      version "1.0"
      sha256 "#{SHA_ONE}"
      on_arm do
        url "https://github.com/acme/app/releases/download/v1/app-arm64.dmg"
      end
    RUBY
    assert_equal ["arm"], plans.map(&:first)
    assert_equal SHA_ONE, plans.first.last
  end

  def test_intel_only_architecture_block_is_supported
    plans = parse_cask(cask(<<~RUBY), "fixture")
      version "1.0"
      sha256 "#{SHA_ONE}"
      on_intel do
        url "https://github.com/acme/app/releases/download/v1/app-x64.dmg"
      end
    RUBY
    assert_equal ["intel"], plans.map(&:first)
    assert_equal SHA_ONE, plans.first.last
  end

  def test_two_architecture_blocks_and_hashes_are_supported
    plans = parse_cask(cask(<<~RUBY), "fixture")
      version "1.0"
      sha256 arm:   "#{SHA_ARM}",
             intel: "#{SHA_INTEL}"
      on_arm do
        url "https://github.com/acme/app/releases/download/v1/app-arm64.dmg"
      end
      on_intel do
        url "https://github.com/acme/app/releases/download/v1/app-x64.dmg"
      end
    RUBY
    assert_equal %w[arm intel], plans.map(&:first).sort
  end

  def test_arch_interpolated_url_with_two_hashes_is_supported
    body = <<~'RUBY'
      version "1.0"
      sha256 arm:   "#{SHA_ARM}",
             intel: "#{SHA_INTEL}"
      url "https://github.com/acme/app/releases/download/v#{version}/app-#{arch}.dmg"
    RUBY
    body = body.gsub('#{SHA_ARM}', SHA_ARM).gsub('#{SHA_INTEL}', SHA_INTEL)
    plans = parse_cask(cask(body), "fixture")
    assert_equal %w[arm intel], plans.map(&:first).sort
    assert plans.any? { |plan| plan[1].end_with?("app-arm64.dmg") }
    assert plans.any? { |plan| plan[1].end_with?("app-x64.dmg") }
  end

  def test_url_inside_unknown_block_is_rejected
    source = cask(<<~RUBY)
      version "1.0"
      sha256 "#{SHA_ONE}"
      caveats do
        url "https://github.com/acme/app/releases/download/v1/app.dmg"
      end
    RUBY
    assert_raises(ArgumentError) { parse_cask(source, "fixture") }
  end

  def test_one_architecture_url_cannot_claim_two_architecture_hashes
    source = cask(<<~RUBY)
      version "1.0"
      sha256 arm:   "#{SHA_ARM}",
             intel: "#{SHA_INTEL}"
      on_arm do
        url "https://github.com/acme/app/releases/download/v1/app-arm64.dmg"
      end
    RUBY
    assert_raises(ArgumentError) { parse_cask(source, "fixture") }
  end

  def test_duplicate_architecture_block_is_rejected
    source = cask(<<~RUBY)
      version "1.0"
      sha256 "#{SHA_ONE}"
      on_arm do
        url "https://github.com/acme/app/releases/download/v1/a.dmg"
      end
      on_arm do
        url "https://github.com/acme/app/releases/download/v1/b.dmg"
      end
    RUBY
    assert_raises(ArgumentError) { parse_cask(source, "fixture") }
  end

  def test_dynamic_url_is_rejected
    body = <<~'RUBY'
      version "1.0"
      sha256 "#{SHA_ONE}"
      url "https://github.com/acme/app/releases/download/v#{version}/app.dmg"
    RUBY
    source = cask(body.gsub('#{SHA_ONE}', SHA_ONE))
    assert_raises(ArgumentError) { parse_cask(source, "fixture") }
  end

  def test_duplicate_sha_declaration_is_rejected
    source = cask(<<~RUBY)
      version "1.0"
      sha256 "#{SHA_ONE}"
      sha256 "#{SHA_ONE}"
      url "https://github.com/acme/app/releases/download/v1/app.dmg"
    RUBY
    assert_raises(ArgumentError) { parse_cask(source, "fixture") }
  end

  def test_configurable_architecture_mapping_is_used_for_interpolation
    body = <<~'RUBY'
      version "1.0"
      sha256 arm:   "#{SHA_ARM}",
             intel: "#{SHA_INTEL}"
      url "https://github.com/acme/app/releases/download/v#{version}/app-#{arch}.pkg"
    RUBY
    body = body.gsub('#{SHA_ARM}', SHA_ARM).gsub('#{SHA_INTEL}', SHA_INTEL)
    plans = parse_cask(cask(body), "fixture", { "arm" => "arm64", "intel" => "x86_64" })
    assert plans.any? { |plan| plan[1].end_with?("app-arm64.pkg") }
    assert plans.any? { |plan| plan[1].end_with?("app-x86_64.pkg") }
  end

  def test_release_url_rejects_credentials
    assert_raises(ArgumentError) { github_release_url!("https://user@github.com/acme/app/releases/download/v1/app.dmg", "fixture") }
  end

  def test_release_url_rejects_custom_port
    assert_raises(ArgumentError) { github_release_url!("https://github.com:8443/acme/app/releases/download/v1/app.dmg", "fixture") }
  end

  def test_release_url_rejects_query_and_fragment
    assert_raises(ArgumentError) { github_release_url!("https://github.com/acme/app/releases/download/v1/app.dmg?x=1", "fixture") }
    assert_raises(ArgumentError) { github_release_url!("https://github.com/acme/app/releases/download/v1/app.dmg#fragment", "fixture") }
  end


  def test_architecture_configuration_has_per_cask_override
    assert_equal({ "arm" => "arm64", "intel" => "x86_64" }, architecture_mapping("opensurge"))
    assert_equal({ "arm" => "arm64", "intel" => "x64" }, architecture_mapping("lx-music"))
  end

  def test_redirect_validation_allows_github_asset_hosts
    assert validate_redirect_url!("https://release-assets.githubusercontent.com/download/file?token=signed", "fixture")
    assert validate_redirect_url!("https://objects.githubusercontent.com/download/file", "fixture")
  end

  def test_redirect_validation_rejects_untrusted_hosts
    assert_raises(ArgumentError) { validate_redirect_url!("https://example.com/file", "fixture") }
    assert_raises(ArgumentError) { validate_redirect_url!("http://release-assets.githubusercontent.com/file", "fixture") }
    assert_raises(ArgumentError) { validate_redirect_url!("https://user@release-assets.githubusercontent.com/file", "fixture") }
  end


  def test_release_url_allows_encoded_parentheses_in_tag
    assert_nil github_release_url!("https://github.com/acme/app/releases/download/0.6.0%281030%29/app.dmg", "fixture")
  end

  def test_release_url_rejects_encoded_path_separator
    assert_raises(ArgumentError) { github_release_url!("https://github.com/acme/app/releases/download/v1%2Fother/app.dmg", "fixture") }
  end

end
