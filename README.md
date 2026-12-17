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

The audit workflow runs Homebrew's native strict, online Cask audit on an Ubuntu runner,
then runs this tap's asset-integrity check. The latter scans every Ruby Cask in
`Casks/`, downloads supported GitHub Release assets, and verifies SHA-256.

The custom asset checker is intentionally **not** a general Homebrew Cask DSL
parser. It currently supports:
- One literal `version` declaration.
- One literal `url` and one literal SHA-256 declaration.
- Matching `on_arm` / `on_intel` blocks, each with one literal URL and its
  corresponding architecture SHA-256.
- One URL using `#{version}` and `#{arch}` interpolation with ARM/Intel
  SHA-256 values (the architecture asset names are expanded as `arm64` and
  `x64`).

Other URL/SHA layouts, URL options, dynamic expressions, `:no_check`, and
non-GitHub release hosts are rejected rather than assumed safe. Extend the
checker and add coverage before introducing a Cask that uses another layout.
Homebrew's native audit independently validates the Cask DSL and conventions;
it does not replace downloading and hashing the actual release assets.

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
brew audit --strict --online --cask ./Casks/*.rb
ruby scripts/audit-casks.rb
```
