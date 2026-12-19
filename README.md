# Homebrew Tap

Personal Homebrew tap for macOS applications and Linux command-line tools.

## macOS Install

```bash
brew tap kimtomgo/tap
brew install --cask loon
brew install --cask lx-music
brew install --cask nagram-qt
brew install --cask opensurge
brew install --cask reza
```

To update installed applications:

```bash
brew update
brew upgrade --cask
```

## Casks

| Token | Application | Upstream |
| --- | --- | --- |
| `loon` | Loon | [Loon4Mac](https://github.com/Loon0x00/Loon4Mac) |
| `lx-music` | LX Music Desktop | [lx-music-desktop](https://github.com/lyswhut/lx-music-desktop) |
| `nagram-qt` | Nagram Desktop | [Nagram-Qt](https://github.com/NextAlone/Nagram-Qt) |
| `opensurge` | OpenSurge | [OpenSurge-for-Mac](https://github.com/YTwsy/OpenSurge-for-Mac) |
| `reza` | Reza | [Regram-macos](https://github.com/RegramDev/Regram-macos) |

## Linux Formulae

Install Nagram Desktop on Linux x86_64:

```bash
brew tap kimtomgo/tap
brew install nagram-qt
```

The Linux Formula and macOS Cask are maintained separately because they use different upstream release assets:
- macOS: `Casks/nagram-qt.rb` (DMG)
- Linux x86_64: `Formula/nagram-qt.rb` (tar.xz)

## Automatic updates

- GitHub Actions checks supported upstream GitHub Releases daily at 05:17 UTC.
- Run **Actions → Update Homebrew formulas and casks → Run workflow**. Leave the package input blank to update all packages, or enter space-separated tokens such as `loon reza`.
- Each Cask or Formula stores its updater configuration in comments at the top of its own `.rb` file. No separate `metadata/releases/*.json` files are required.
- The comments declare the upstream repository, exact Release API endpoint, tag-to-version rule, asset selectors, download URL source, and SHA256 source.
- SHA256 resolution prefers GitHub's official Release Asset `digest` field, then checks upstream SHA-256 manifests, per-asset sidecars, and release notes. It recognizes common GNU and BSD checksum formats, follows checksum download redirects, validates 64-hex SHA-256 values, and fails closed when the checksum is missing or ambiguous.
- The updater chooses the newest release that contains the exact asset(s) required by each Cask or Formula. macOS and Linux assets may therefore track different release tags when upstream publishes them separately.
- Ruby syntax and checksum parser tests run on Ubuntu before live release updates. The workflow updates definitions only when the version changes; it does not run `brew audit`.
- The workflow uses the minimum repository permission needed to commit updates, serializes runs, retries GitHub API requests, and retries pushes after fetching the latest `main`.
- Updates are committed directly to `main`; no pull requests, PR branches, or auto-merge are used.

