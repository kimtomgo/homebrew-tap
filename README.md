# homebrew-tap

A personal [Homebrew](https://brew.sh) tap maintained by [@kimtomgo](https://github.com/kimtomgo).

This tap packages macOS applications distributed through their upstream GitHub
releases. Cask definitions and release metadata are maintained here; application
binaries remain hosted by their respective upstream projects.

## Installation

Add the tap:

```sh
brew tap kimtomgo/tap
brew trust kimtomgo/tap
```

Install an individual application:

```sh
brew install --cask reza
brew install --cask loon
brew install --cask nagram-qt
brew install --cask lx-music
brew install --cask opensurge
```

To install all currently listed Casks, run the commands above in sequence.
To update installed applications:

```sh
brew update
brew upgrade --cask reza loon nagram-qt lx-music opensurge
```

This upgrades only the Casks listed above. To upgrade every outdated Cask
installed on your Mac, you can instead run `brew upgrade --cask`.

## Available Casks

| Cask | Application | Upstream | Package / architecture notes |
|---|---|---|---|
| `reza` | Reza | [RegramDev/Regram-macos](https://github.com/RegramDev/Regram-macos) | DMG; Apple Silicon and Intel; upstream checksum manifest is cross-checked. |
| `loon` | Loon | [Loon0x00/Loon4Mac](https://github.com/Loon0x00/Loon4Mac) | DMG; release asset SHA-256 is verified. |
| `nagram-qt` | Nagram Desktop | [NextAlone/Nagram-Qt](https://github.com/NextAlone/Nagram-Qt) | macOS DMG release. |
| `lx-music` | LX Music | [lyswhut/lx-music-desktop](https://github.com/lyswhut/lx-music-desktop) | DMG; Apple Silicon and Intel. |
| `opensurge` | OpenSurge | [YTwsy/OpenSurge-for-Mac](https://github.com/YTwsy/OpenSurge-for-Mac) | macOS PKG; Apple Silicon and Intel when published by upstream; requires macOS Ventura or later. |

Casks track upstream releases. Availability of a particular architecture depends
on the assets published by the upstream project; a Cask does not have to provide
both Apple Silicon and Intel installers.

## Automated updates

GitHub Actions checks upstream releases every six hours and can also be started
manually from the **Actions** tab. Each application is handled independently:

1. The updater reads release information and installer assets from the upstream
   GitHub Releases API.
2. It selects a supported release and validates the release metadata.
3. It updates the Cask and the corresponding files under `metadata/releases/`
   when the release changes.
4. It opens or updates an application-specific pull request on a branch named
   `automation/update-<app>`.

The updater currently tracks Reza, Loon, Nagram Desktop, LX Music, and
OpenSurge. It checks GitHub-provided SHA-256 asset digests. For Reza and
OpenSurge, the updater also downloads the upstream checksum manifest and
compares its values with the GitHub asset digests before updating the Cask.

### Pull requests and auto-merge

Pull requests from the `automation/update-*` branches are eligible for
automatic **Squash** merging after the repository's required checks pass.
Auto-merge is enabled only for non-draft PRs targeting `main` from this
repository and using that automation branch prefix.

Manually created PRs and PRs from other branch names are not automatically
enabled for auto-merge. They can be merged manually after review and checks
pass.

For the generated PR's checks to run reliably, configure a repository Actions
secret named `TAP_PR_TOKEN` with a fine-grained GitHub token granting:

- **Contents:** Read and write
- **Pull requests:** Read and write

The workflow falls back to `GITHUB_TOKEN` when `TAP_PR_TOKEN` is not set.
GitHub does not trigger a new workflow run from events created using the
repository's default `GITHUB_TOKEN`, so the dedicated token is recommended.

## Integrity checks and supported Cask layouts

The audit checks Ruby syntax, runs parser regression tests, and validates
installer asset integrity for the Casks in `Casks/`. The asset checker
downloads supported GitHub Release assets, restricts URL authorities and
HTTPS redirect hosts, limits downloaded assets to 1 GiB, and verifies SHA-256.

The checker is deliberately a small, purpose-built validator—not a general
Homebrew Cask DSL parser. Its supported layouts include:

- One literal `version` and one literal URL with one SHA-256.
- One `on_arm` or `on_intel` block with its corresponding URL and SHA-256.
- Both `on_arm` and `on_intel` blocks with matching architecture-specific
  SHA-256 values.
- A URL using the documented `#{version}` and `#{arch}` interpolation,
  with architecture-specific SHA-256 values. Architecture asset names are
  configured in `metadata/architectures.json`, with optional per-Cask
  overrides.

Single-architecture Casks are valid. The checker rejects unsupported or
ambiguous URL-bearing layouts, mismatched URL/SHA-256 structures, URL options,
undocumented dynamic expressions, `:no_check`, and non-GitHub release hosts
rather than assuming they are safe. When adding a new Cask layout, extend the
checker and add regression tests first.

### What checksum verification does—and does not—mean

SHA-256 verification confirms that the downloaded file matches the digest
provided by the release metadata and, where applicable, the upstream checksum
manifest. It does not by itself establish the identity of the publisher or
prove that an application is signed or notarized.

This tap does not bypass Gatekeeper or re-sign upstream applications. Check
the downloaded artifact's macOS signature and notarization status before
trusting a publisher identity. In particular, OpenSurge's upstream installer
assets are named as unsigned PKG files; checksum verification should not be
mistaken for code signing.

## Local development

Run the checks from the repository root:

```sh
ruby -c scripts/update-casks.rb
ruby -c scripts/audit-casks.rb
ruby -c test/audit-casks_test.rb
ruby test/audit-casks_test.rb
ruby scripts/audit-casks.rb
```

When changing the updater or adding a Cask, update the relevant regression
tests and architecture metadata as needed. Keep the checker intentionally
limited to layouts it can validate reliably.

## Repository layout

```text
Casks/                  Homebrew Cask definitions
metadata/architectures.json
                        Upstream architecture asset-name mappings
metadata/releases/      Latest release metadata maintained by the updater
scripts/                Release updater and Cask asset auditor
test/                   Auditor regression tests
.github/workflows/      CI, scheduled updates, and PR automation
```

## License

This repository is a personal tap. Application names, trademarks, and binaries
belong to their respective upstream projects and rights holders.
