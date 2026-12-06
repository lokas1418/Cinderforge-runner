# IPA status

This source tree is built on Linux for research. `xcodebuild` is not run here.

The unsigned IPA is produced by GitHub Actions (`.github/workflows/unsigned-ipa.yml`)
on a GitHub-hosted macOS runner with the iOS 27 SDK (`xcode-27`), with
`CODE_SIGNING_ALLOWED=NO`. Download the workflow artifact or the
`v0.1.0-unsigned` GitHub Release (first green build) or `v0.2.0-unsigned`
(mods + controller).

Build locally on a Mac with `./scripts/make-unsigned-ipa.sh`.
