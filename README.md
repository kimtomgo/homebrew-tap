# homebrew-tap

Personal Homebrew tap maintained by [@kimtomgo](https://github.com/kimtomgo).

## Install

```sh
brew tap kimtomgo/tap
brew trust kimtomgo/tap
brew install --cask reza
brew install --cask loon
brew install --cask nagram-qt
brew install --cask lx-music
```

## Casks

| Cask | Upstream | Notes |
|---|---|---|
| `reza` | [RegramDev/Regram-macos](https://github.com/RegramDev/Regram-macos) | Apple Silicon and Intel builds; verifies upstream `SHA256SUMS.txt` during updates. |
| `loon` | [Loon0x00/Loon4Mac](https://github.com/Loon0x00/Loon4Mac) | Release asset SHA-256 verification. |
| `nagram-qt` | [NextAlone/Nagram-Qt](https://github.com/NextAlone/Nagram-Qt) | Tracks macOS DMG releases. |
| `lx-music` | [lyswhut/lx-music-desktop](https://github.com/lyswhut/lx-music-desktop) | Apple Silicon and Intel builds. |

## Updates and security

GitHub Actions checks upstream releases every six hours and on manual dispatch.
Each app has its own update branch and pull request. Pull requests are checked
and automatically Squash-merged after the required checks pass.

Release assets are pinned by SHA-256; Reza additionally uses the upstream
checksum manifest. The audit workflow scans every Ruby Cask in `Casks/`,
validates its URL and SHA-256 declarations, downloads each declared asset,
and verifies the checksum.

For pull-request checks to run when automation opens a PR, configure a
repository Actions secret named `TAP_PR_TOKEN` with a fine-grained token that
has Contents: Read and write and Pull requests: Read and write permissions.
Without it, the workflow falls back to `GITHUB_TOKEN`, which does not trigger
a second workflow run for the generated PR.

No Gatekeeper bypass or ad-hoc re-signing is performed. macOS signature and
notarization status must be verified from the downloaded release artifact
before a publisher identity can be pinned as trusted.

## Local checks

```sh
ruby -c scripts/update-casks.rb
ruby -c scripts/audit-casks.rb
brew tap kimtomgo/tap
brew audit --strict --online --cask kimtomgo/tap/reza kimtomgo/tap/loon kimtomgo/tap/nagram-qt kimtomgo/tap/lx-music
```
