# homebrew-tap

Personal Homebrew tap maintained by [@kimtomgo](https://github.com/kimtomgo).

## Install

```sh
brew tap kimtomgo/tap
brew install --cask reza
brew install --cask loon
brew install --cask nagram-qt
```

## Casks

| Cask | Upstream | Notes |
|---|---|---|
| `reza` | [RegramDev/Regram-macos](https://github.com/RegramDev/Regram-macos) | Apple Silicon and Intel builds; verifies upstream `SHA256SUMS.txt` during updates. |
| `loon` | [Loon0x00/Loon4Mac](https://github.com/Loon0x00/Loon4Mac) | Release asset SHA-256 verification. |
| `nagram-qt` | [NextAlone/Nagram-Qt](https://github.com/NextAlone/Nagram-Qt) | Tracks macOS DMG releases independently from Linux. |

Linux Nagram release metadata is tracked separately in `metadata/nagram-linux.json`. It is not presented as a macOS Cask.

## Updates and security

GitHub Actions checks upstream releases every six hours and on manual dispatch.
Each app/platform has its own update branch and pull request. Updates are not
silently pushed to the default branch. Release assets are pinned by SHA-256;
Reza additionally uses the upstream checksum manifest. Nagram's upstream
releases are not notarized/signed for macOS, so this tap does not bypass
Gatekeeper or apply ad-hoc signatures.

## Local checks

```sh
ruby -c scripts/update-casks.rb
brew audit --strict --online Casks/reza.rb Casks/loon.rb Casks/nagram-qt.rb
```
