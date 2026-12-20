# Homebrew Tap

A personally maintained Homebrew tap for macOS applications and Linux software. It packages selected upstream projects as Homebrew Casks and Formulae and keeps supported releases up to date.

## Quick start

Requires [Homebrew](https://brew.sh/).

```bash
brew tap kimtomgo/tap
brew trust --tap kimtomgo/tap
```

**Trust notice:** Whole-tap trust allows Homebrew to load all current and future formulae, casks, and external commands from this repository. Tap definitions are executable Ruby code and may run with your user privileges. Review the repository and its maintainer before trusting it.

## Available software

### macOS applications

| Application | Product | Description | Install command | Upstream |
| --- | --- | --- | --- | --- |
| `loon` | Loon | Network proxy client for macOS. | `brew install --cask loon` | [Loon4Mac](https://github.com/Loon0x00/Loon4Mac) |
| `maccheck` | MacCheck | Local Mac hardware inspection and interactive diagnostics, with PDF/PNG report export. | `brew install --cask maccheck` | [MacCheck](https://github.com/andyhuo520/MacCheck) |
| `lx-music` | LX Music Desktop / 洛雪音乐 | Cross-platform desktop music player built with Electron and Vue. | `brew install --cask lx-music` | [lx-music-desktop](https://github.com/lyswhut/lx-music-desktop) |
| `nagram-qt` | Nagram Desktop (Qt) | Unofficial Telegram Desktop client built with Qt. | `brew install --cask nagram-qt` | [Nagram-Qt](https://github.com/NextAlone/Nagram-Qt) |
| `nagram-macos` | Nagram Native | Native macOS Telegram client with Nagram enhancements. | `brew install --cask nagram-macos` | [Nagram-macOS](https://github.com/NextAlone/Nagram-macOS) |
| `opensurge` | OpenSurge | macOS network gateway and proxy control application. | `brew install --cask opensurge` | [OpenSurge-for-Mac](https://github.com/YTwsy/OpenSurge-for-Mac) |
| `reza` | Reza | An independently maintained unofficial client built on Telegram for macOS. | `brew install --cask reza` | [Regram-macos](https://github.com/RegramDev/Regram-macos) |

Install one or more applications:

```bash
brew install --cask loon maccheck lx-music nagram-qt nagram-macos opensurge reza
```

Inspect a package from this tap (use its fully qualified name):

```bash
brew info --cask kimtomgo/tap/loon
brew info --cask kimtomgo/tap/nagram-qt
```

### Linux software (Formulae)

Formulae can provide command-line tools, libraries, and other software; this section is not limited to CLI applications.

| Formula name (token) | Package | Platform | Install command |
| --- | --- | --- | --- |
| `nagram-qt` | Nagram Desktop (Qt) | Linux x86_64 | `brew install nagram-qt` |

```bash
brew install nagram-qt
```

Nagram Qt has separate platform definitions because upstream publishes different release assets:
- macOS Cask: `Casks/nagram-qt.rb` (DMG)
- Linux Formula: `Formula/nagram-qt.rb` (tar.xz, x86_64)

## Updating installed packages

```bash
brew update && brew upgrade
```

## Automatic updates

GitHub Actions checks supported upstream releases daily at **06:18 (UTC+8) / 22:18 UTC (previous day)**. It verifies release assets and SHA-256 checksums, updates package definitions when the upstream version or tracked build number advances, runs the updater tests and Ruby syntax checks, then commits changes directly to `main`. No branches or pull requests are created, and `brew audit` is not run.

You can also trigger an update manually from [Actions](https://github.com/kimtomgo/homebrew-tap/actions) using **Update Homebrew formulas and casks**. 

## Acknowledgements

Thanks to the developers and maintainers of the upstream projects packaged by this tap:

- [Loon4Mac](https://github.com/Loon0x00/Loon4Mac)
- [MacCheck](https://github.com/andyhuo520/MacCheck)
- [LX Music Desktop](https://github.com/lyswhut/lx-music-desktop)
- [Nagram-Qt](https://github.com/NextAlone/Nagram-Qt)
- [Nagram-macOS](https://github.com/NextAlone/Nagram-macOS)
- [OpenSurge-for-Mac](https://github.com/YTwsy/OpenSurge-for-Mac)
- [Regram-macos](https://github.com/RegramDev/Regram-macos)
- [Homebrew](https://brew.sh/) and its maintainers

## License

This repository's original materials are licensed under the **GNU General Public License v3.0 only (GPL-3.0-only)**; see [LICENSE](LICENSE).

GPLv3 is a strong copyleft license: when you distribute covered modified versions, you must provide the corresponding source under GPLv3. **Commercial use, distribution, and sale are permitted** under its terms.

**Important:** This license applies only to original materials in this repository that are owned by the repository copyright holder. Upstream applications, binaries, third-party code, dependencies, trademarks, and other third-party materials are not relicensed by this repository; their respective licenses and terms continue to apply.

## Repository

- Source: [kimtomgo/homebrew-tap](https://github.com/kimtomgo/homebrew-tap)
- Automation: [GitHub Actions](https://github.com/kimtomgo/homebrew-tap/actions)
- Issues and package requests: [GitHub Issues](https://github.com/kimtomgo/homebrew-tap/issues)

## Security checks

The repository runs an independent security workflow on pushes and pull requests to `main`, with a daily full-history scan and a manual trigger.

- **Gitleaks**: GitHub Actions resolves the latest stable release at the start of every run, downloads the matching Linux binary, and verifies it against the SHA-256 checksum published with that release; no CLI version is pinned in the workflow. The local pre-commit hook uses a pinned upstream hook revision for reproducibility (currently v8.30.1, also the latest stable release at the time of writing). Update it with `pre-commit autoupdate` when a newer release is available. A finding in GitHub Actions fails the secret-scanning job; rotate exposed credentials and assess whether the affected history also needs remediation.
- **Privacy audit** reviews commit author/committer email domains and tracked text files for likely personal filesystem paths, email addresses, and public IPv4 literals. It is advisory to avoid blocking legitimate package metadata and test fixtures; matched values are not printed.
- **Local pre-commit** can block staged secret leaks before commit:

  ```bash
  brew install pre-commit
  pre-commit install
  ```

  The local hook remains pinned to Gitleaks v8.30.1 in `.pre-commit-config.yaml`; this is independent of the GitHub Actions workflow. Run `pre-commit autoupdate` to refresh pinned hook revisions, then `pre-commit run --all-files` to check the current tree.

The security workflow is separate from the package updater and does not change release automation.

