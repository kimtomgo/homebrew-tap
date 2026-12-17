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
Each app has its own update branch and pull request. OpenSurge is tracked from its upstream macOS PKG releases, with SHA-256 values cross-checked against GitHub asset digests and the release `SHA256SUMS` manifest. Architecture asset names are configured in `metadata/architectures.json`. Pull requests are checked
and automatically Squash-merged after the required checks pass.

The audit workflow runs Ruby syntax checks, parser regression tests, and this
tap's asset-integrity check. The latter scans every Ruby Cask in `Casks/`,
downloads supported GitHub Release assets, restricts URL authorities and HTTPS redirects, caps downloaded assets at 1 GiB, and verifies SHA-256.

The custom asset checker is intentionally **not** a general Homebrew Cask DSL
parser. It currently supports:
- One literal `version` declaration.
- One plain URL with one literal SHA-256.
- A single `on_arm` or `on_intel` block with one URL and one literal SHA-256.
- Both `on_arm` and `on_intel` blocks with their matching architecture SHA-256 values.
- One URL using `#{version}` and `#{arch}` interpolation with ARM/Intel SHA-256
  values (the architecture asset names are expanded using `metadata/architectures.json` (with per-Cask overrides)).

Single-architecture Casks are supported; a Cask does not need to publish both
ARM and Intel assets. Unknown URL-bearing blocks, mismatched URL/SHA layouts,
URL options, dynamic expressions other than the documented interpolation,
`:no_check`, and non-GitHub release hosts are rejected rather than assumed
safe. Extend the checker and add regression coverage before introducing a Cask
that uses another layout.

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
ruby -c test/audit-casks_test.rb
ruby test/audit-casks_test.rb
ruby scripts/audit-casks.rb
```
