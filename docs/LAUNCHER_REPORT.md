# Launcher redesign + graphics + debug — report

Date: 2026-12-06. Research and code only. **No signing, sideloading, device
install, GitHub push, or CI.** Origin commit on this branch is allowed.

Preview screenshots are **HTML mockups** of the SwiftUI layout (no Simulator
in this tree), rendered at **2752×2064** landscape under
`docs/previews/screenshots/`.

## Graphics backends (what we chose, and why)

| Game asks for | Cinderforge default | Why |
|---|---|---|
| **Direct3D 9 / 10 / 11, 64-bit** | **DXMT → Metal** | Only path with public iOS proof (Madeira/BCD). One hop, no Vulkan, fits ~5 GB better than DXVK. DXMT emulates GS/tess with Metal mesh shaders (Apple7+). |
| **Direct3D 9 / 11, 32-bit** | **wined3d → GL → Metal** | Playport (unverified here): 32-bit titles that pick DXMT **do not start**. iOS owns the low 4 GB. We remap a high window flag; KosmicKrisp is not in this IPA so we do not copy their DXVK default. |
| **DX9 fallback (64-bit)** | wined3d, optional **DXVK → MoltenVK** | If DXMT cannot draw. DXVK is an extra hop; MoltenVK lacks GS/xfb (Witcher 3 invisible enemies). Tolkara chose DXVK+MoltenVK for MegaBonk on M5 — optional, not default. |
| **OpenGL** | **wined3d on a GL→Metal layer** | Feasible as a compatibility hack. Geometry shaders / transform feedback break. |
| **Direct3D 12** | **vkd3d-proton → MoltenVK, experimental, likely broken** | Owner-requested experiment. vkd3d wants desktop Vulkan 1.3. No iPad Vulkan driver. Madeira/BCD instead wrote a custom Metal D3D12; Playport claims KosmicKrisp. Neither is vendored here. Auto-detect **prefers D3D11** if the exe also imports `d3d11.dll` (Unity/GPTK D3D11On12 hole). |
| **Vulkan native** | **No path** | MoltenVK is a subset, not a driver. Playport's KosmicKrisp-on-iOS is a claim, not in this tree. |

**Not used:** Apple D3DMetal / GPTK (Mac evaluation binary, restrictive licence). Rosetta. Kernel GPU driver. QEMU / UTM SE. GameNative's DXVK+Turnip default (they have a real Vulkan driver; we do not).

Launch runs `GraphicsPreflight` (JIT/W^X, 16 KB pages, Apple7+ mesh shaders, UMA, jetsam, shader cache, Metal 3.1 metallib, TSO, 32-bit+DXMT, thermal, D3DMetal absent). Play refuses FAIL items.

Per-game profile: backend, scale, FPS, shader warm-up, async compile, hardware TSO, 16 KB SMC traps, stub minidumps, Metal HUD, Metal 3.1. Auto-defaults from PE imports (`d3d9` / `d3d11` / `d3d12` / `opengl32`) plus machine type.

Dirty last-session: BCD-style autotune to 50% / 30 FPS.

## Debug capture (approach picked)

**In-process session logs + MetricKit + last-session dirty bit + share-sheet zip.**

- Wine `WINEDEBUG=+timestamp,err+all,fixme-all,warn-all`
- FEX, DXMT/Metal, JIT logs under `Caches/Logs/<session>/`
- 1 Hz FPS / frame-time / `os_proc_available_memory` / `ProcessInfo.thermalState`
- MetricKit crash and hang JSON
- `last-session.json` `endedCleanly=false` at boot, true on background
- **Export debug bundle** → `NSFileCoordinator.forUploading` zip → share sheet
- `device.json` states no tokens; log lines with password / refresh_token / access_token / guard / steamid become `<redacted>`

Not used: syslog daemons, third-party crash reporters, uploading logs off-device.

## Prior art (summary)

Full table: [`docs/PRIOR_ART.md`](PRIOR_ART.md). Claims from Playport / BCD / Tolkara are **unverified** here.

| Project | Lesson we kept | What we did not copy |
|---|---|---|
| Madeira | FEX+Wine ARM64EC+DXMT, 16 KB SMC, Metal 3.1, minidump stub | GPL sources, madeira-d3d12, MemoryHost |
| FEX / Box64 | Hardware TSO; 16 KB host pages kill stock Wine | Box64 as the translator |
| Whisky / CrossOver / Sikarugir | Backend resolver; never recommend a missing dylib | D3DMetal, Rosetta |
| GPTK / D3DMetal | Prefer D3D11 when both DLLs exist | The proprietary payload |
| DXMT / DXVK+MoltenVK | DXMT default; DXVK optional with GS/xfb holes | DXVK as 64-bit default |
| UTM SE | No JIT = not a game runner | QEMU fallback |
| GameNative / Winlator / Mobox | Per-game container profile; ARM64EC native D3D | DXVK+Turnip default |
| **BCD** | Crash auto-tune; A14+ for GS/tess | GPL fork, MSC D3D12, GetMoreRam entitlements |
| **Playport** | 32-bit DXMT does not start; 4 GB high window; thermal is a scale problem; report zip | KosmicKrisp default, their fps numbers, 200 patches |
| **Tolkara** | DXVK+MoltenVK is a real iPad Windows choice; no AC bypass; paid entitlements for RAM | Loading Wine as a Mac AppKit process |
| **CodeWeavers AC note** | Kernel anti-cheat will never load in Wine; Proton Linux EAC is Linux-only | Any bypass |

## What is real vs stubbed

**Real in this tree:** ember launcher (`NavigationSplitView`), Steam IAuthenticationService + CM/CDN (untested live), Keychain tokens, Library→Install→Play gated on JIT, graphics profiles + preflight + env, debug sessions + export zip, HTML previews.

**Stubbed:** Wine + FEX + DXMT are **not linked**. Play records the exe and throws `stubRuntime`. KosmicKrisp, MoltenVK, vkd3d-proton, D3DMetal are not bundled. Live Steam traffic untested. Unsigned IPA is built by GitHub Actions (or a Mac with Xcode 27).

## Previews (2752×2064)

HTML: `docs/previews/launcher.html`. Raster captures (not Simulator) live in `docs/previews/screenshots/`:

library, detail, downloads, signin, guard, qr, account, diagnostics, sessions, import, gpu, settings, mods, controller.

v0.2 adds the Mods manager (zip/7z, backups, load order, Wine DLL overrides,
iOS injection note) and DualSense/Xbox Big Picture focus plus Wine
XInput/DInput mapping. First unsigned IPA is `v0.1.0-unsigned`; this
revision is `v0.2.0-unsigned`.
