# Homebrew Tap

Personal Homebrew tap for macOS applications.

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
- Run **Actions → Update Homebrew formulas and casks → Run workflow** to update all packages, or provide space-separated package tokens such as `loon reza`.
- Each Cask declares its upstream repository, version-tag rule, and release-asset selectors in comments at the top of its RB file. The RB file remains the only package configuration source.
- Only upstream GitHub Release asset SHA256 digests are accepted. Missing, malformed, or unmatched digests cause that package to be skipped; the updater never downloads an installer to calculate a replacement checksum.
- A package failure is isolated from other packages. Changed definitions are audited with `brew audit --strict --online` and committed directly to `main` only when the audit succeeds.
- No pull requests, PR branches, or auto-merge are used.

**Nagram Desktop** is currently maintained manually: its latest upstream release did not expose a matching macOS DMG asset in the GitHub Release API, so it is deliberately excluded from automatic updates until a suitable asset and official SHA256 digest are available.

