# Status

Date: 2026-12-06. Research tree. **No Xcode in the authoring environment**, **no iPad**.

## Works in this repo (static)

- Dark big-picture launcher: `NavigationSplitView`, ember accent, capsule
  grid, hero, game detail, downloads queue, Graphics, Diagnostics/Sessions,
  settings. JIT is a pill + Diagnostics page, not a tab.
- Graphics stack per API (DXMT default for 64-bit D3D9/11; 32-bit wined3d;
  DX12 vkd3d marked likely broken), Metal preflight, per-game profiles,
  prior-art mitigations in `docs/PRIOR_ART.md`.
- Debug capture: session logs, FPS/thermal/memory, MetricKit, last-session
  crash bit, Export debug bundle (no tokens).
- Real Steam protocol code (original Swift, not a mock as the app default):
  IAuthenticationService, Keychain tokens, CM WebSocket, PICS, depot keys,
  CDN chunk decrypt/decompress/verify, `Documents/Games/<appid>` journal.
- Library → Install → Play wiring. Play calls `WineLaunchStub` and is
  gated on JIT.
- JIT module + StikDebug URL still present.
- Host Python tests and XCTest stubs.
- CI workflow for an unsigned IPA on a GitHub-hosted macOS runner (`xcode-27`, iOS 27 SDK).
- v0.2 per-game Mods manager (zip/7z import, backups, load order, DLL
  overrides) and GameController Big Picture focus + Wine XInput/DInput map.

## Stubbed

- Wine, FEX, DXMT, madeira-d3d12 (listed in `scripts/fetch-deps.sh`, not cloned).
  Play records the exe and reports the runtime is not linked.
- Live Steam round-trip (no device / no account used here).
- DualSense/Xbox in a running Wine process (snapshot + rumble/touchpad are
  wired; winebus is not linked).
- Background CDN session across process death (journal still resumes).
- Paid-account memory entitlements.
- Raw LZMA for some older VZip chunks.

## Blockers

1. **No macOS toolchain in the authoring environment** → unsigned IPA comes from GitHub Actions.
2. **No device** → JIT, VPN, pairing, and Steam login untested.
3. **TXM + StikDebug + LocalDevVPN** must all be correct on the iPad or the probe crashes or no-ops.
4. **Free 7-day signing** and **3-app limit**.
5. **~5 GB per-app RAM** without paid entitlements.
6. Steam CEF / anti-cheat / DRM: out of scope, not bypassed.
7. Apple D3DMetal cannot ship in an iOS IPA.
8. Steam ToS for unofficial CM clients — see `docs/STEAM.md`.

## What the PoC does

Once **someone else** sideloads a **development-signed** build:

1. Sign in on Settings (credentials + Guard, or QR).
2. Library fills from owned apps; Install writes Windows depots into
   `Documents/Games/<appid>`.
3. Enable JIT via Diagnostics (StikDebug + script + LocalDevVPN).
4. Probe should show **JIT executed OK: 42**.
5. Play hands the exe to the Wine/FEX stub (still no runtime).

That path was **not** executed here.

## Verified here

- Python host checks: `python3 Tests/HostChecks/test_host.py`
- Launcher HTML mockups (not Simulator)

## Not verified

- Compiles with Swift/Xcode
- Runs on iPadOS 27
- Any Steam network call
- AES against a live depot chunk
- Any game frame
