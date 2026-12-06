# Cinderforge Runner

Research and first skeleton of an iPadOS app that would run **owned** Windows
PC games **locally** on an iPad (not streaming). Target: iPadOS 27 on an M5
iPad Pro.

This is not a finished compatibility layer. The app is a dark Steam
Deck-style launcher with a native Swift Steam login + owned-depot
downloader. Wine/FEX/DXMT are still stubs. Play is gated on JIT.

**Base recommendation:** fork and extend [Madeira](https://github.com/willfaust/Madeira)
(FEX + Wine ARM64EC, single process, DXMT). Do not port DroidDeck. See
`ARCHITECTURE.md`.

## What this repo contains

| Path | Role |
|---|---|
| `ARCHITECTURE.md` | Base comparison, Steam client limits, memory, input, risks |
| `docs/STEAM.md` | Real Steam login/download flow, licences, ToS note |
| `docs/LAUNCHER_REPORT.md` | What is real vs stubbed after the launcher redesign |
| `docs/previews/` | HTML mockups of the SwiftUI launcher (not Simulator) |
| `STEAM_AND_STORAGE.md` | On-device Steam downloads and iPadOS storage |
| `GPU_STACK.md` | D3D/Vulkan/Metal translation for Apple Silicon iPadOS |
| `docs/PRIOR_ART.md` | Madeira, Playport, BCD, Tolkara, Wine wrappers — lessons baked in |
| `docs/DEBUG_CAPTURE.md` | Session logs, MetricKit, last-session marker, debug zip |
| `docs/MODS.md` | Per-game zip/7z mods, backups, Wine DLL overrides |
| `docs/CONTROLLERS.md` | DualSense/Xbox launcher focus and Wine XInput/DInput |
| `docs/GRAPHICS_EXPLAINED_AR.md` | Plain Arabic: can games draw, performance, hardest parts |
| `docs/TEST_GUIDE_AR.md` | Arabic device steps through JIT executed OK: 42 |
| `READINESS.md` | DONE vs OWNER MUST DO MANUALLY |
| `BUILD.md` | How to generate the Xcode project and (later) an unsigned IPA |
| `STATUS.md` | What works, what is stubbed, blockers, morning next steps |
| `app/` | SwiftUI iPadOS 27 launcher + Steam protocol + JIT |
| `Tests/` | Host checks (no device) and XCTest stubs |
| `LICENSES/THIRD_PARTY.md` | Third-party licenses; no huge trees vendored |

Bundle ID: `com.cinderforge.runner`. Author: Cinderforge.

## Hard rules

- Research and code only. This environment does not sign, provision, or
  sideload anything.
- No personal names, emails, or identifiers in code, commits, bundle IDs, or
  docs.
- Only the user's own owned game files. No DRM bypass, no piracy tooling.

## Overnight PoC

Once someone **later** sideloads a development-signed build and enables JIT
with StikDebug + LocalDevVPN, the JIT screen should show **Executed OK** after
running a generated ARM64 function that returns 42. That path is **untested
on a device** in this environment (no iPad, no macOS toolchain here).
