#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "net/http"
require "uri"
require "fileutils"

OWNER = "kimtomgo"
REPO = "homebrew-tap"
APP = ENV.fetch("APP")
API = "https://api.github.com/repos"

def get_json(url)
  uri = URI(url)
  request = Net::HTTP::Get.new(uri)
  request["Accept"] = "application/vnd.github+json"
  request["X-GitHub-Api-Version"] = "2022-11-28"
  request["User-Agent"] = "kimtomgo-homebrew-tap"
  token = ENV["GITHUB_TOKEN"]
  request["Authorization"] = "Bearer #{token}" if token && !token.empty?
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, read_timeout: 30) { |http| http.request(request) }
  raise "GitHub API #{response.code}: #{response.body[0, 300]}" unless response.is_a?(Net::HTTPSuccess)

  JSON.parse(response.body)
end

def download_text(url)
  uri = URI(url)
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, read_timeout: 30) do |http|
    http.get(uri.request_uri, { "User-Agent" => "kimtomgo-homebrew-tap" })
  end
  raise "Download failed: #{response.code} #{url}" unless response.is_a?(Net::HTTPSuccess)

  response.body
end

def releases(repo)
  get_json("#{API}/#{repo}/releases?per_page=100").reject { |release| release["draft"] }
end

def asset(release, pattern)
  release.fetch("assets").find { |item| item.fetch("name").match?(pattern) }
end

def digest!(item)
  digest = item["digest"].to_s
  raise "Missing GitHub SHA-256 digest for #{item['name']}" unless digest.match?(/\Asha256:[0-9a-f]{64}\z/)

  digest.delete_prefix("sha256:")
end

def write(path, content)
  FileUtils.mkdir_p(File.dirname(path))
  old = File.exist?(path) ? File.read(path) : nil
  return false if old == content

  File.write(path, content)
  true
end

changed = false

case APP
when "reza"
  release = releases("RegramDev/Regram-macos").find do |item|
    !item["prerelease"] && asset(item, /-arm64\.dmg\z/) && asset(item, /-x86_64\.dmg\z/) && asset(item, /\ASHA256SUMS\.txt\z/)
  end
  raise "No complete stable Reza release found" unless release

  manifest_asset = asset(release, /\ASHA256SUMS\.txt\z/)
  manifest = download_text(manifest_asset.fetch("browser_download_url"))
  arm = asset(release, /-arm64\.dmg\z/)
  intel = asset(release, /-x86_64\.dmg\z/)
  [[arm, "arm"], [intel, "intel"]].each do |item, _arch|
    expected = manifest.lines.filter_map do |line|
      match = line.match(/\A([0-9a-f]{64})\s+\*?(.+?)\s*\z/i)
      match[1] if match && match[2] == item["name"]
    end.first
    raise "Upstream SHA256SUMS.txt missing #{item['name']}" unless expected
    raise "GitHub asset digest disagrees with SHA256SUMS.txt for #{item['name']}" unless expected.downcase == digest!(item)
  end
  tag = release.fetch("tag_name")
  version = tag.delete_prefix("v")
  content = <<~RUBY
    cask "reza" do
      version "#{version}"
      sha256 arm:   "#{digest!(arm)}",
             intel: "#{digest!(intel)}"

      on_arm do
        url "#{arm.fetch("browser_download_url")}"
        app "Reza.app"
      end

      on_intel do
        url "#{intel.fetch("browser_download_url")}"
        app "Reza.app"
      end

      name "Reza"
      desc "Telegram client for macOS"
      homepage "https://github.com/RegramDev/Regram-macos"

      auto_updates true
    end
  RUBY
  changed = write("Casks/reza.rb", content)

when "loon"
  release = releases("Loon0x00/Loon4Mac").find { |item| asset(item, /\.dmg\z/) }
  raise "No Loon DMG release found" unless release

  item = asset(release, /\.dmg\z/)
  version = release.fetch("tag_name").gsub(/[()]/, "-").sub(/-\z/, "")
  content = <<~RUBY
    cask "loon" do
      version "#{version}"
      sha256 "#{digest!(item)}"

      url "#{item.fetch("browser_download_url")}"
      name "Loon"
      desc "Network proxy client for macOS"
      homepage "https://github.com/Loon0x00/Loon4Mac"

      app "Loon.app"

      auto_updates true
    end
  RUBY
  changed = write("Casks/loon.rb", content)

when "nagram-macos"
  release = releases("NextAlone/Nagram-Qt").find { |item| asset(item, /-macos\.dmg\z/) }
  raise "No Nagram macOS DMG release found" unless release

  item = asset(release, /-macos\.dmg\z/)
  version = release.fetch("tag_name").delete_prefix("v")
  content = <<~RUBY
    cask "nagram-qt" do
      version "#{version}"
      sha256 "#{digest!(item)}"

      url "#{item.fetch("browser_download_url")}"
      name "Nagram Desktop"
      desc "Unofficial Telegram Desktop client"
      homepage "https://github.com/NextAlone/Nagram-Qt"

      app "Nagram Desktop.app"

      auto_updates true
    end
  RUBY
  changed = write("Casks/nagram-qt.rb", content)

when "nagram-linux"
  release = releases("NextAlone/Nagram-Qt").find { |item| asset(item, /-linux-x86_64\.tar\.xz\z/) }
  raise "No Nagram Linux x86_64 tar.xz release found" unless release

  item = asset(release, /-linux-x86_64\.tar\.xz\z/)
  data = {
    upstream: "NextAlone/Nagram-Qt",
    platform: "linux-x86_64",
    version: release.fetch("tag_name").delete_prefix("v"),
    asset: item.fetch("name"),
    url: item.fetch("browser_download_url"),
    sha256: digest!(item),
    note: "Metadata tracker only; not a Homebrew macOS Cask or a Linux install formula."
  }
  changed = write("metadata/nagram-linux.json", JSON.pretty_generate(data) + "\n")

else
  raise "Unsupported APP=#{APP.inspect}"
end

puts(changed ? "changed" : "unchanged")
