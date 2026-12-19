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

Cask definitions in `Casks/` are the source of truth. Updates are maintained as direct commits to `main`; this tap does not use pull-request automation.
