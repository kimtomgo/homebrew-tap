# Homebrew Tap

Personal Homebrew tap for macOS applications and command-line tools.

## Install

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

## Automatic updates

- GitHub Actions checks supported upstream GitHub Releases daily at 05:17 UTC.
- Run **Actions → Update Homebrew formulas and casks → Run workflow**. Leave the package input blank to update all packages, or enter space-separated tokens such as `loon reza`.
- Each Cask or Formula stores its updater configuration in comments at the top of its own `.rb` file. No separate `metadata/releases/*.json` files are required.
- The comments declare the upstream repository, exact Release API endpoint, tag-to-version rule, asset selectors, download URL source, and SHA256 source.
- SHA256 is accepted only from GitHub's Release asset `digest` field in `sha256:<64 hex>` format. The updater never downloads an installer to calculate a checksum, guesses a digest, or keeps an old checksum when the upstream digest is missing or invalid.
- Both GUI Casks and CLI Formulae are supported. A Formula may omit an explicit `version` field when Homebrew derives its version from the download URL; Cask-only directives such as `app` are not required.
- Each package is processed and audited independently. A missing asset, invalid digest, parsing error, or audit failure excludes only that package; other successfully audited packages can still be committed.
- Changed definitions are audited on **Ubuntu Slim** using `brew audit --strict --online` (Casks and Formulae use their respective audit modes). No macOS Runner is used.
- The workflow uses the minimum repository permission needed to commit updates, serializes runs, retries GitHub API requests, and retries pushes after fetching the latest `main`.
- Updates are committed directly to `main`; no pull requests, PR branches, or auto-merge are used.

**Nagram Desktop** is currently excluded from automatic updates: the matching macOS DMG does not currently expose an official SHA256 digest through the GitHub Release asset API. Its current definition remains manually maintained until that upstream checksum is available.
