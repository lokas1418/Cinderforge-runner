# Architecture

Research snapshot for Cinderforge Runner: an iPadOS 27 app that would run **owned** Windows PC games **locally** on an M5 iPad Pro (16 GB, 1 TB). Not streaming.

Bundle ID: `com.cinderforge.runner`. Author: Cinderforge.

## Recommendation

**Fork and extend Madeira** (FEX + Wine ARM64EC, single process, DXMT, existing StikDebug JIT). Do not port DroidDeck. Do not start from Batocera. Do not rewrite the compatibility layer from scratch unless Madeira's licence or direction is unacceptable.

This repository is **not** that fork. It is the overnight research plus a JIT / UI skeleton. The morning test is the JIT probe, not a game.

| Base | Verdict | Why |
|---|---|---|
| **Madeira** | **Recommended** | Already runs unmodified Windows `.exe` files inside one iOS process: FEX translates x86-64, Wine is ARM64EC so Wine itself is native, DXMT draws D3D9/10/11 on Metal, madeira-d3d12 exists for D3D12. JIT talks to StikDebug with `madeira-jit.js`. Steam sign-in, owned-library download, and a Docked Valve client already exist there. Licence: GPL-3.0-or-later plus a Metal Shader Converter exception. |
| **DroidDeck** | **Blocked** | Android app that boots an Arch Linux ARM rootfs, runs Valve's Linux Steam client, Proton/Wine, FEX, and Turnip (Mesa Freedreno) over Qualcomm **KGSL**. Needs `fork`/`exec`, a Linux userspace, Steam/CEF child processes, and a GPU kernel ABI iPadOS does not expose. Apple Silicon is not Adreno; there is no Turnip path. |
| **Batocera** | **Irrelevant** | Linux distribution and emulator packaging. No iPadOS process model, no Metal, no sandbox. |
| **From scratch** | **Only as a UI shell** | Reimplementing FEX + Wine-on-iOS + DXMT is years of work Madeira already did. A new app makes sense as a thin host if we later vendor Madeira as submodules, not as a second translator. |

## How Madeira actually runs a game

```
owned .exe (x86-64)
        │
        ▼
   FEX-Emu  ── JIT into RX pages prepared by StikDebug
        │
        ▼
 Wine ARM64EC (same process; wineserver is a thread)
        │
        ├── DXMT ──────────► Metal  (D3D9/10/11)
        └── madeira-d3d12 ─► Metal  (D3D12, MSC at runtime)
```

iOS forbids `fork`/`exec` of extra binaries. Everything has to live in **one** app process. That is why DroidDeck's Steam desktop does not port, and why Valve's Windows Steam client (`steamwebhelper` / CEF) is a bad fit: CEF wants child processes.

## Steam client honesty

- **Realistic v1 target:** launch a game `.exe` the user imported (Files / USB / SMB) or downloaded as **owned Windows depots**, without embedding the full Steam UI.
- **Madeira Dock** already starts Valve's Windows Steam client inside Wine for games that need it. That is a later integration, not tomorrow.
- **steamwebhelper / CEF:** needs multiple processes. iOS does not allow that. A full Steam Big Picture client is not a realistic in-app port.
- **DRM / anti-cheat:** do not strip, crack, or bypass. Games that require kernel anti-cheat (Easy Anti-Cheat, BattlEye, Vanguard) will not run. Steamless / DRM-free is only for titles the publisher already ships that way. Legal caution: owning a game does not grant the right to break its DRM.

## JIT on iPadOS 27 / TXM

StikDebug (`ProcessInfo+TXM.swift`) treats **every iPadOS 27 device except `iPad8,11` and `iPad8,12` as TXM**. An M5 iPad Pro is TXM.

On TXM, `CS_DEBUGGED` alone is not enough. Each executable region must be prepared through the debugger:

1. Open `stikdebug://enable-jit?bundle-id=&pid=&script-data=` (script is base64 of our bundled `cinderforge-jit.js`).
2. Wait until `csops(CS_OPS_STATUS)` shows `CS_DEBUGGED`.
3. `brk #0xf00d` with `x16 = 1` (`JIT26PrepareRegion`). `x0 = 0` asks the script to `_M` allocate RX.
4. Dual-map an RW alias with `vm_remap` + `vm_protect`.
5. Write code, `sys_icache_invalidate`, execute.
6. `brk #0xf00d` with `x16 = 0` (`JIT26Detach`) after **every initial RX region** is prepared. Later regions cannot be prepared.

`legacy.js` is only for old apps. New apps use the universal protocol. Madeira's `madeira-jit.js` is a Wine-aware variant of the same `brk #0xf00d` dispatch; our PoC script is original and smaller.

LocalDevVPN is required so StikDebug can reach `lockdownd` on the loopback (`10.7.0.1:62078`). Cellular data breaks that loopback.

Signing: the app must have `get-task-allow` from a **development** profile. Free Apple IDs last **7 days**. No private entitlements in this skeleton.

## GPU

Metal only on iPadOS. See `GPU_STACK.md` and `docs/GRAPHICS_EXPLAINED_AR.md`.

v1: **DXMT** for D3D9/10/11. D3D12 later via madeira-d3d12, not Apple's D3DMetal (Mac-only, proprietary, non-commercial redistribution). Vulkan games: MoltenVK on iOS today; KosmicKrisp is macOS-only as of late 2026.

## Memory (16 GB device)

iPadOS does not give the app 16 GB.

| Path | Approximate cap on a 16 GB iPad Pro (public Mac/iPad reports) |
|---|---|
| Default sideload | ~5 GB jetsam |
| `increased-memory-limit` **and** `extended-virtual-addressing` | ~12 GB reported / allocatable in UTM-style tests |

Those two entitlements need a **paid** Apple Developer account and are **not** in this repo's default entitlements (free-account 7-day sideload). Madeira's JIT pool is hundreds of MB and has hit jetsam. 16 KB pages (`0x4000`) are the iOS page size; round every RX region to that.

Thermals: an M5 iPad Pro will clock down under FEX + DXMT. No fan. Expect sustained clocks below a Mac mini M4 running CrossOver.

## Input

- **GameController** for DualSense / Xbox / generic HID. Proven on iOS.
- Touch overlay for games that want a mouse. Madeira already has this.
- Keyboard / trackpad pass-through on iPad is the easy part.

## 16 KB pages, 7-day signing

- Always align JIT and file maps to 16 KB.
- Refresh the development profile weekly on a free Apple ID, or use a paid account (1-year profiles).
- Three sideloaded apps on a free Apple ID.

## Licence posture

Original sources here: **GPL-3.0-or-later**, so a later Madeira merge stays legal. Do not vendor FEX/Wine/DXMT trees; add them as git submodules (`scripts/fetch-deps.sh` lists URLs only). Third-party licences: `LICENSES/THIRD_PARTY.md`.

## Risk list

1. JIT on TXM fails if the script detaches too early or if LocalDevVPN is off.
2. Per-app RAM (~5 GB) kills AAA even if disk fits.
3. Steam CEF / anti-cheat / DRM will never be a complete Steam Deck replacement.
4. Apple's D3DMetal cannot be the iPad GPU path.
5. Geometry shaders / transform feedback are missing in Metal; some D3D9/GL titles break.
6. Free signing expires in 7 days; the app vanishes until refreshed.
7. Security-scoped USB/SMB folders are slower and bookmarks can go stale.
8. This environment never ran on a device.
