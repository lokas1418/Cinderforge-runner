# Readiness

Two lists. Nothing in the second list is done by this repository's code.

Arabic graphics explainer: [`docs/GRAPHICS_EXPLAINED_AR.md`](docs/GRAPHICS_EXPLAINED_AR.md).  
Arabic device guide: [`docs/TEST_GUIDE_AR.md`](docs/TEST_GUIDE_AR.md).

## DONE (by us)

- Created this public source tree.
- Wrote `ARCHITECTURE.md` (Madeira vs DroidDeck vs Batocera vs scratch; Steam client honesty; TXM JIT; memory; input; risks).
- Wrote `STEAM_AND_STORAGE.md` (on-device Steam, ToS, storage, 1 TB budget, background downloads) with works/partial/blocked verdicts.
- Wrote `GPU_STACK.md` (DXMT, D3D12 options, MoltenVK vs KosmicKrisp, MSC/GPTK licence, no kernel driver, v1 stack).
- Wrote `docs/PRIOR_ART.md` (Madeira, FEX, Box64, Whisky/CrossOver/Sikarugir, GPTK, DXMT/DXVK, UTM SE, Winlator/GameNative/Mobox, BCD, Playport, Tolkara, CodeWeavers anti-cheat) with concrete code changes.
- Wrote `docs/DEBUG_CAPTURE.md` (session logs, MetricKit, last-session marker, share-sheet zip).
- Wrote `docs/GRAPHICS_EXPLAINED_AR.md` (plain Gulf Arabic: what translation is, what is proven, performance ceiling, hardest parts, tomorrow’s honest test).
- Wrote `docs/TEST_GUIDE_AR.md` (Developer Mode through JIT success and a troubleshooting table).
- XcodeGen `project.yml` for an iPadOS 27 SwiftUI app, bundle ID `com.cinderforge.runner`.
- JIT C module: `csops` / `CS_DEBUGGED`, live `P_TRACED` check, `brk #0xf00d` prepare/detach, dual-map, `mov x0,#42; ret`.
- Bundled original StikDebug script `cinderforge-jit.js` and **Enable JIT via StikDebug** URL (`stikdebug://enable-jit` + `script-data`).
- Info.plist + entitlements for a **development** sideload: `get-task-allow`, no private entitlements, no increased-memory-limit.
- SwiftUI launcher: NavigationSplitView, ember theme, capsule grid, hero, game detail, downloads, settings, JIT pill + diagnostics.
- Real Steam IAuthenticationService + CM/CDN downloader (tokens in Keychain). Mock auth is preview-only.
- Library → Install → Play wired to `WineLaunchStub` (runtime still not linked).
- Metal clear-color, `.exe` import PE sniff.
- Host unit checks in `Tests/HostChecks/test_host.py`.
- GitHub Actions workflow `.github/workflows/unsigned-ipa.yml` (GitHub-hosted `xcode-27`, xcodegen, `CODE_SIGNING_ALLOWED=NO`, zip Payload → IPA, Release `v0.1.0-unsigned`).
- `scripts/make-unsigned-ipa.sh` for a Mac with Xcode.
- `LICENSES/THIRD_PARTY.md`, GPL-3.0-or-later for original sources.
- Documented that Linux cannot produce an IPA (needs Xcode on macOS or GitHub Actions).

## OWNER MUST DO MANUALLY

1. **Get the IPA built**
   - A Linux machine cannot run `xcodebuild`. Build on a Mac with Xcode 27, or run the **Unsigned IPA** GitHub Actions workflow and download the artifact / Release.
   - On a Mac with Xcode 27 (or whatever SDK ships iPadOS 27): `brew install xcodegen && ./scripts/make-unsigned-ipa.sh`.
   - Do not expect Apple to sign it. SideStore/SideInstaller signs it.

2. **Each install step** (detail in `docs/TEST_GUIDE_AR.md`)
   - Developer Mode on, restart.
   - LocalDevVPN from the App Store, connect (Wi-Fi, not cellular).
   - SideStore or SideInstaller (on-device, free Apple ID).
   - StikDebug from its official AltSource / GitHub release (not the App Store).
   - Pairing file (StikDebug Settings → Pair a Device → Pair iPhone or iPad, or iloader on a PC).
   - StikDebug TXM settings: **Silent Audio** and **Always Run Scripts**.
   - Sideload `Cinderforge-unsigned.ipa`.

3. **Apple ID sign-in in SideStore / SideInstaller**
   - Use the owner’s Apple ID there so the development profile includes `get-task-allow`.
   - Free ID: 7-day expiry, 3-app limit. Refresh before the week ends.

4. **Trust the developer profile if prompted**
   - Settings → General → VPN & Device Management → trust the Apple ID that signed the app.

5. **The pairing**
   - Fresh pairing after iPadOS updates. Heartbeat -9/-1 and E96/NotConnected usually mean VPN, Wi-Fi, or pairing, not the Swift code.

6. **Run the test**
   - Open Cinderforge → Enable JIT via StikDebug → wait for **JIT attached** → Run return-42 probe.
   - Success is the headline **JIT executed OK: 42**.
   - That is **not** a game.

## Untested

- Entire app on a device (no iPad here).
- Compile with Xcode (no macOS toolchain here). Host Python checks only.
- StikDebug URL open, LocalDevVPN loopback, TXM `prepare_memory_region`.
- Real Steam login, owned-library fetch, depot download.
- DXMT, Wine, FEX, any `.exe` launch.
- DualSense / touch while a game runs.
- Background URLSession for CDN chunks.
- Paid-account memory entitlements.
- 7-day refresh flow.
- USB-C SSD bookmarks across unplug.
