# Build

This tree is meant to be **compile-ready** on a Mac with Xcode that has an **iPadOS 27** SDK. Linux cannot run `xcodebuild`.

## Unsigned IPA (what the owner needs)

Signing happens later on the iPad (SideStore / SideInstaller). We never sign here.

```sh
brew install xcodegen
./scripts/make-unsigned-ipa.sh
# dist/Cinderforge-unsigned.ipa
```

The script:

1. `xcodegen generate --spec project.yml`
2. `xcodebuild` for `generic/platform=iOS`, Release, **CODE_SIGNING_ALLOWED=NO**
3. Zips `Payload/Cinderforge.app` into an `.ipa`

GitHub Actions: `.github/workflows/unsigned-ipa.yml` on a GitHub-hosted macOS runner (`xcode-27`, iOS 27 SDK). The workflow uploads `Cinderforge-unsigned.ipa` as an artifact and attaches it to the `v0.1.0-unsigned` Release. `macos-15` does not ship the iOS 27 SDK.

## Xcode GUI

```sh
brew install xcodegen
xcodegen generate
open CinderforgeRunner.xcodeproj
```

Select an iPad destination only (`TARGETED_DEVICE_FAMILY=2`). Do not enable the increased-memory entitlements on a free Apple ID.

## Host checks (no Xcode)

From the repo root, on any machine with Python 3:

```sh
python3 Tests/HostChecks/test_host.py
```

These tests cover PE sniffing, Steam CDN URLs, storage budget, compatibility labels, the ARM64 return-42 opcodes, and the StikDebug URL query shape.

## What we did not run

- `xcodebuild` / Swift compiler
- Device install
- Codesign (forbidden in this project’s rules)

## Deployment notes

- Bundle ID: `com.cinderforge.runner`
- Minimum: iPadOS 27.0
- Entitlements: `get-task-allow` only (plus Keychain access group)
- Script in the bundle: `cinderforge-jit.js`
