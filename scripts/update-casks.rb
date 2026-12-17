#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "net/http"
require "uri"
require "open-uri"
require "fileutils"

OWNER = "kimtomgo"
REPO = "homebrew-tap"
APP = ENV.fetch("APP")
API = "https://api.github.com/repos"

def retryable_status?(status)
  [429, 500, 502, 503, 504].include?(status.to_i)
end

def retry_delay(attempt, retry_after = nil)
  requested = retry_after.to_s.match?(/\A\d+\z/) ? retry_after.to_i : 0
  [requested, 2**attempt, 15].min
end

def get_json(url)
  uri = URI(url)
  attempts = 0

  loop do
    begin
      request = Net::HTTP::Get.new(uri)
      request["Accept"] = "application/vnd.github+json"
      request["X-GitHub-Api-Version"] = "2022-11-28"
      request["User-Agent"] = "kimtomgo-homebrew-tap"
      token = ENV["GITHUB_TOKEN"]
      request["Authorization"] = "Bearer #{token}" if token && !token.empty?

      response = Net::HTTP.start(
        uri.host, uri.port,
        use_ssl: true,
        open_timeout: 10,
        read_timeout: 30,
        write_timeout: 15
      ) { |http| http.request(request) }

      if retryable_status?(response.code) && attempts < 3
        delay = retry_delay(attempts, response["Retry-After"])
        warn "GitHub API returned HTTP #{response.code}; retrying in #{delay}s (#{attempts + 1}/3)"
        sleep(delay)
        attempts += 1
        next
      end

      raise "GitHub API #{response.code}: #{response.body[0, 300]}" unless response.is_a?(Net::HTTPSuccess)

      return JSON.parse(response.body)
    rescue Timeout::Error, IOError, EOFError, SocketError, Net::OpenTimeout, Net::ReadTimeout => e
      raise if attempts >= 3

      delay = retry_delay(attempts)
      warn "GitHub API network error (#{e.class}: #{e.message}); retrying in #{delay}s (#{attempts + 1}/3)"
      sleep(delay)
      attempts += 1
    end
  end
end

def download_text(url)
  attempts = 0

  loop do
    begin
      return URI.open(
        url,
        "User-Agent" => "kimtomgo-homebrew-tap",
        open_timeout: 10,
        read_timeout: 30
      ) { |io| io.read }
    rescue OpenURI::HTTPError => e
      status = e.io.status.first.to_i
      raise unless retryable_status?(status) && attempts < 3

      delay = retry_delay(attempts, e.io.meta["retry-after"])
      warn "Upstream download returned HTTP #{status}; retrying in #{delay}s (#{attempts + 1}/3)"
      sleep(delay)
      attempts += 1
    rescue Timeout::Error, IOError, EOFError, SocketError, Net::OpenTimeout, Net::ReadTimeout => e
      raise if attempts >= 3

      delay = retry_delay(attempts)
      warn "Upstream download network error (#{e.class}: #{e.message}); retrying in #{delay}s (#{attempts + 1}/3)"
      sleep(delay)
      attempts += 1
    end
  end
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

def release_channel(release, item)
  identity = [release.fetch("tag_name"), item.fetch("name")].join(" ")
  channels = {
    "alpha" => /(?:^|[^a-z])alpha(?:\d|[^a-z]|$)/i,
    "beta" => /(?:^|[^a-z])beta(?:\d|[^a-z]|$)/i,
    "rc" => /(?:^|[^a-z])(?:rc|release[-_. ]?candidate)(?:\d|[^a-z]|$)/i
  }.select { |_channel, pattern| identity.match?(pattern) }.keys

  raise "Ambiguous release channel for #{identity.inspect}: #{channels.join(', ')}" if channels.length > 1

  channel = channels.first || "stable"
  if release["prerelease"] && channel == "stable"
    raise "GitHub marks #{release.fetch('tag_name')} as prerelease, but tag/asset has no alpha, beta, or rc marker"
  end

  channel
end

def write_release_metadata(app, release, item, channel)
  data = {
    upstream: release.fetch("html_url"),
    tag: release.fetch("tag_name"),
    channel: channel,
    prerelease: release.fetch("prerelease"),
    published_at: release.fetch("published_at"),
    asset: item.fetch("name"),
    url: item.fetch("browser_download_url"),
    sha256: digest!(item)
  }
  path = "metadata/releases/#{app}.json"
  write(path, JSON.pretty_generate(data) + "\n")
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
      end

      on_intel do
        url "#{intel.fetch("browser_download_url")}"
      end

      name "Reza"
      desc "Telegram client for macOS"
      homepage "https://github.com/RegramDev/Regram-macos"

      app "Reza.app"

      auto_updates true
    end
  RUBY
  changed = write("Casks/reza.rb", content)
  changed = write_release_metadata("reza", release, arm, "stable") || changed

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
  channel = release_channel(release, item)
  changed = write_release_metadata("loon", release, item, channel) || changed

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
  channel = release_channel(release, item)
  changed = write_release_metadata("nagram-macos", release, item, channel) || changed

when "lx-music"
  release = releases("lyswhut/lx-music-desktop").find do |item|
    !item["prerelease"] && asset(item, /-arm64\.dmg\z/) && asset(item, /-x64\.dmg\z/)
  end
  raise "No complete stable LX Music macOS release found" unless release

  arm = asset(release, /-arm64\.dmg\z/)
  intel = asset(release, /-x64\.dmg\z/)
  version = release.fetch("tag_name").delete_prefix("v")
  content = <<~RUBY
    cask "lx-music" do
      arch arm: "arm64", intel: "x64"

      version "#{version}"
      sha256 arm:   "#{digest!(arm)}",
             intel: "#{digest!(intel)}"

      url "https://github.com/lyswhut/lx-music-desktop/releases/download/v\#{version}/lx-music-desktop-\#{version}-\#{arch}.dmg"
      name "LX Music Assistant Desktop Edition"
      name "洛雪音乐助手桌面版"
      desc "Music app based on Electron & Vue"
      homepage "https://github.com/lyswhut/lx-music-desktop/"

      depends_on macos: ">= :big_sur"

      app "lx-music-desktop.app"

      zap trash: [
        "~/Library/Application Support/lx-music-desktop",
        "~/Library/Logs/lx-music-desktop",
      ]

      auto_updates true
    end
  RUBY
  changed = write("Casks/lx-music.rb", content)
  changed = write_release_metadata("lx-music", release, arm, "stable") || changed

when "nagram-linux"
  release = releases("NextAlone/Nagram-Qt").find { |item| asset(item, /-linux-x86_64\.tar\.xz\z/) }
  raise "No Nagram Linux x86_64 tar.xz release found" unless release

  item = asset(release, /-linux-x86_64\.tar\.xz\z/)
  data = {
    upstream: "NextAlone/Nagram-Qt",
    platform: "linux-x86_64",
    version: release.fetch("tag_name").delete_prefix("v"),
    channel: release_channel(release, item),
    prerelease: release.fetch("prerelease"),
    published_at: release.fetch("published_at"),
    release_url: release.fetch("html_url"),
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
