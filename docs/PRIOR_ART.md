# Prior art — what we learned, and what changed here

Research only. Nothing in this file is a copy of another project's source.
Each row is: project → lesson → the concrete change in Cinderforge.

## DirectX version, in one table

| API | What actually works on a jailed iPad | What Mac tools do | What Android wrappers do | Cinderforge default |
|---|---|---|---|---|
| **D3D9** | Madeira's DXMT fork (Acevedo D3D9 frontend) draws real titles. Upstream 3Shain DXMT is D3D10/11 only. | Sikarugir defaults D9VK (Vulkan). CrossOver/wined3d for old DX. | GameNative **DXVK** (Turnip exists). | **DXMT → Metal**. wined3d GL→Metal and DXVK→MoltenVK are fallbacks, not default. |
| **D3D10/11** | Madeira DXMT is the only public iOS proof. DXMT emulates GS/tess with **Metal mesh shaders** (Apple7+). | Whisky: D3DMetal if GPTK payload is on disk, else DXMT, else DXVK. CrossOver: per-bottle DXMT / D3DMetal / DXVK / wined3d. | DXVK default because Adreno has a real Vulkan driver. | **DXMT → Metal**, 75% scale, 60 FPS, shader warm-up on. |
| **D3D12** | Madeira wrote **madeira-d3d12** (DXIL → Metal Shader Converter), not vkd3d. Mac D3DMetal is the only widely used D3D12→Metal. vkd3d-proton needs desktop Vulkan 1.3. | GPTK/D3DMetal. Unity often **falls back to D3D11** because D3D11On12 is missing. | VKD3D-Proton + Turnip. | **vkd3d-proton → MoltenVK, experimental, likely broken.** Auto-detect **prefers D3D11** if the exe also imports `d3d11.dll`. |
| **OpenGL** | Madeira patched wined3d/WGL for iOS; 32-bit image bases must not sit under 4 GB. | wined3d. | wined3d fallback. | **wined3d → GL → Metal**. Async compile off. |
| **Vulkan native** | No iPadOS Vulkan *kernel* driver. MoltenVK is a subset. Playport **claims** an iOS port of Mesa **KosmicKrisp** (unverified here) that they use as the default Vulkan-on-Metal path. Tolkara documents DXVK+MoltenVK for Windows on M5. | MoltenVK on Mac with holes (no GS, weak xfb) unless a patched ICD. | Turnip/Vortek **is** a driver. | **No path in this IPA.** KosmicKrisp is not vendored. DXVK→MoltenVK stays optional. |

## Crash / failure causes we now preflight

| Cause | Who hit it | Mitigation in this tree |
|---|---|---|
| **W^X / no JIT** | UTM SE (interpreter = unusable). FEX/Box64 need RW then RX pages. Madeira dual-maps debugger RX + `vm_remap` RW. TXM only authorises pages a debugger actually touched. | Play hard-fails without CS_DEBUGGED. Probe must return 42. No QEMU path. |
| **16 KB host pages** | Stock Wine: `page size is 16k but Wine requires 4k`. FEX SMC traps on 4 KB missed writes on iOS (Project Zomboid C1, Escapists 2 Mono) → infinite stale JIT. | Stay on FEX ARM64EC. Default `smcTrap16k` / `FEX_SMC_TRAP_PAGE_SIZE=16384`. Preflight records host page size. |
| **TSO vs ARM weak order** | FEX ARM64EC now sets `ProcessFexHardwareTso` on Apple Silicon. Box64 `STRONGMEM` is software and slow. GameNative: software TSO can be ~10× on vector traffic. | Default `hardwareTSO=true`, `FEX_HOSTTSO=1`. Toggle on the game page for the rare single-thread title. |
| **~5 GB jetsam** | Madeira MemoryHost XPC experiment; Steam `MiniDumpWriteDump` pauses every thread and jetsams the process. DXVK residency + D3D12 heaps die first. | No MemoryHost (not in this IPA). Stub minidumps by default. DX11 at 75% / 60 FPS. DX12 at 50% / 30. Working-set warning under 6 GB. |
| **Shader compile stalls** | DXMT/DXVK first-run hitch. Madeira 0.2.0 added D3D12 shader caching. | `Caches/ShaderCache`, warm-up **on**, async compile **on** for DXMT, **off** for vkd3d/wined3d. |
| **Metal language 4.1 metallib** | Madeira 0.1.0/0.1.1: every 64-bit D3D11 and 32-bit D3D9/11 failed on iOS 26 (`language version 4.1 which is not supported`). Fixed by targeting **Metal 3.1**. | Profile field `metalLibLanguage=3.1`. Preflight fails any other value. `DXMT_METAL_LANGUAGE=3.1`. |
| **Missing Metal features** | DXMT GS/tess need mesh shaders (Apple7+ / Metal 3). MoltenVK: no geometry shaders, weak tessellation, no transform feedback → Witcher 3 invisible enemies. | Preflight requires Apple7. DXVK is optional and labelled. Mesh-shader flag shown on the GPU screen. |
| **D3DMetal not in the IPA** | Whisky recommends D3DMetal only if the GPTK payload is **on disk**; otherwise it silently fell through to wined3d and D3D11 never painted. Sikarugir: D3DMetal licence forbids shipping it in a commercial iOS app. | Never recommend D3DMetal. Preflight row states it is absent **on purpose**. |
| **DX12 as default when Unity imports both** | Whisky GPTK test: Unity DX12 renderer needs D3D11On12, which D3DMetal does not provide → silent D3D11. | `PEImportSniffer.preferredAPI` picks **d3d11 before d3d12**. |
| **Single process** | iOS cannot spawn wineserver. Madeira runs wineserver as a thread. DXVK GitHub: iOS is one process. | Launch stub is in-process only. No helper exe. |
| **Android Vulkan default does not transfer** | GameNative `DEFAULT_DXWRAPPER=dxvk` because Turnip/Vortek talk to the Adreno kernel. | Invert that default: **DXMT**, not DXVK. Document why in GPU_STACK.md. |
| **32-bit + DXMT will not start** | Playport 0.3.0: 32-bit games run only on Vulkan/KosmicKrisp; picking DXMT stops start. iOS owns the low 4 GB where Win32 images want to live. | Auto-default 32-bit D3D9/11 to **wined3d**. Preflight **FAIL** if `guestArch=i386` and backend is DXMT. `wow64HighWindow` env. |
| **Thermal clamp, not the backend** | Playport Witcher 3 4.x evidence: after ~55 s P-cores park at 1.2 GHz; ~22 fps. Resolution (720→600 rows) is the lever. WFE-for-PAUSE raised mean fps but multiplied >150 ms frames. | Thermal preflight WARN. Crash/thermal autotune to 50% / 30 FPS. Do not flip to vkd3d because the title is slow. |
| **Kernel anti-cheat in Wine** | CodeWeavers (Johnson, 2026-08-31): Wine is userspace; kernel AC will **never** load. Proton EAC/BattlEye Linux builds are publisher opt-in and Linux-only. Helldivers 2 working is an accident. Circumvention would invite bans. | `CompatibilityClassifier` + PE import sniff. Play throws `antiCheatBlocked`. No bypass. |
| **Increased Memory Limit vs ~3 GB** | Playport: 6–8 GB with the entitlement, ~3.3 GB without; RDR2/W3 need it. BCD/GetMoreRam same trick. Tolkara: paid team required for increased-memory + extended VA. | This IPA does **not** ship private entitlements. GPU screen warns under 6 GB. Owner-side sideload only. |
| **Post-crash auto-tune** | BCD: per-game settings tune themselves after a crash; auto-tune then Send Log. | `GraphicsProfile.applyCrashAutotune` on dirty last-session: 50% scale, 30 FPS, async off. |

## Project by project

### Madeira (FEX + Wine ARM64EC + DXMT on iOS)

- **What worked:** Unmodified Windows games in one IPA on iOS 26+. Wine 11 ARM64EC so only the game is translated. DXMT for D3D9/10/11 (D3D9 frontend from dacevedo12). StikDebug / CS_DEBUGGED JIT. Dual-mapped 16 KB JIT pool.
- **What broke:** Metal 4.1 shader library on iOS 26; 4 KB SMC traps on 16 KB pages; Steam minidumps; jetsam on large 64-bit titles; D3D12 needed a **custom** Metal runtime, not vkd3d.
- **Change here:** Copy the **architecture**, not the GPL sources. DXMT is the D3D9/11 default. Metallib 3.1. 16 KB SMC traps. Minidump stub. D3D12 is *not* madeira-d3d12 in v1 (owner asked for vkd3d-proton experimental instead) and is marked likely broken.

### FEX-Emu

- **What worked:** ARM64EC + WoW64 so Wine DLLs are native. Hardware TSO on Apple Silicon (`NtSetInformationProcess` / `ProcessFexHardwareTso`). Dual-map JIT (`FEXCore::DualMap::WriteOffset`).
- **What broke:** Vector TSO software emulation was so expensive FEX turned it off by default except on Apple hardware TSO. SMC invalidation must match host page size.
- **Change here:** `FEX_TSOENABLED=1` and `FEX_HOSTTSO=1` in `RuntimeEnvironment`. `FEX_SMC_TRAP_PAGE_SIZE=16384`. FEX log path in the debug bundle.

### Box64 (incl. Wine/Box64EC)

- **What worked:** Dynarec + wrapped native GL/Vulkan on Linux/Android. `BOX64_DYNAREC_STRONGMEM` for software TSO. 16 KB Android 15 builds exist.
- **What broke:** Native Wine on a 16 KB kernel prints `Wine requires 4k pages` and returns `c000007b`. Hardware TSO on M1 was **not** implemented in Box64 at the time of the DXVK-on-M1 thread; they planned to turn it on with strongmem=1. Not the iOS default translator (Madeira/FEX is).
- **Change here:** Do not attempt a Box64+stock-Wine boot on iPadOS. Document 16 KB as a hard Wine-native failure. TSO comes from FEX hardware, not Box64 strongmem.

### Whisky / CrossOver / Kegworks (Sikarugir)

- **What worked:** Per-bottle backend picker. Whisky `GraphicsBackendResolver`: D3DMetal **only if the payload exists**, else DXMT, else DXVK. Chromium launchers cannot paint on D3DMetal so they force DXVK. CrossOver 25: Auto / DXMT / D3DMetal / DXVK / wined3d. Sikarugir: DXMT default for D3D10/11, D9VK for D3D8/9, D3DMetal toggle, CNC-DDRAW, WineD3D for DX7-.
- **What broke:** Recommending D3DMetal without the dylib → silent wined3d, black D3D11. D3DMetal licence is evaluation / non-commercial for shipping. Rosetta is required on Mac wrappers — **there is no Rosetta on iPadOS**.
- **Change here:** Same resolver idea, iPad edition: never D3DMetal, DXMT first, DXVK optional, wined3d for GL. Per-game profile instead of per-bottle. No Rosetta in the plan.

### Apple Game Porting Toolkit / D3DMetal

- **What worked on Mac:** Best D3D12→Metal evaluation path. D3D11 also. GPTK 4 is what CrossOver 26 and Whisky GPTK engines wrap.
- **What broke / does not apply:** Not an iOS binary. Restrictive licence. Unity DX12 → needs D3D11On12 → falls back to D3D11. Still not a kernel driver.
- **Change here:** Explicit "D3DMetal absent on purpose" preflight. Prefer D3D11 imports over D3D12. Do not vendor GPTK.

### DXMT (3Shain) and DXVK-over-MoltenVK

- **What worked:** DXMT: D3D10/11 → AIR, GS/tess via mesh shaders, 32- and 64-bit, Wine 8+. Madeira iOS fork adds D3D9 and winemetal. DXVK: the right default **when a real Vulkan driver exists**.
- **What broke:** Upstream DXMT is macOS-oriented (`winemac.so`). MoltenVK discussion #1402: no GS, no xfb, DX9 DXVK-CX missing features, vkd3d "likely isn't even possible." doitsujin/dxvk#4886: DXVK on iOS is not possible (no Vulkan, one process, no JIT, 16 KB pages).
- **Change here:** DXMT default. DXVK labelled optional with those holes. vkd3d labelled likely broken. Preflight mesh-shader check.

### UTM SE on iPad

- **What worked:** App Store interpreter can boot DOS / old Windows at slideshow speed.
- **What broke:** No JIT → "gaming on UTM SE is not happening." Hypervisor was removed from iPadOS after 16.3.1 for normal apps. Even JIT QEMU is far slower than userspace FEX and still a full VM.
- **Change here:** No UTM/QEMU fallback in Play. JIT is a hard gate, not a performance nicety.

### Winlator / GameNative / Mobox (Android)

- **What worked:** Container = prefix + emulator + DX wrapper + GPU driver. GameNative defaults: **FEXCore + ARM64EC Wine + DXVK + Vortek/Turnip**. DXVK is native ARM64 on ARM64EC so draw-call translation is not itself emulated. Per-game env vars. Turnip exists because the OEM Vulkan driver is often wrong for Wine.
- **What broke if copied blindly:** Their DXVK default assumes a kernel Vulkan driver. iPadOS has none. Android allows anonymous JIT (`execmem`); iPadOS does not without a debugger. 16 KB Android 15 is solved in their Proton-Wine; iPadOS 16 KB still kills **unpatched** Wine.
- **Change here:** Steal the **container/profile** idea (backend, scale, FPS, env) and the ARM64EC insight. Invert the DX wrapper default. Keep wined3d as the incompatibility escape hatch, same as they do.

### BCD (`thebcd69/bcd-games`, Madeira fork)

Claims (unverified here; marketing + tester Discord lists): Crysis 2, GTA V, Spider-Man Remastered, RDR2, Witcher 3 1.32, dozens more on A17/M-series. Treat as a compatibility *rumour mill*, not a test matrix.

- **Graphics choice:** Same as Madeira: **DXMT for D3D9/10/11**, **own D3D12 + Metal Shader Converter** (not vkd3d). Geometry shaders / tessellation need **A14+**; A12 and older unsupported. Tuned per-game settings, crash auto-tune, Send Log.
- **Failure modes:** StikDebug missed 8/109 JIT memory requests vs 0/248 for BCD's own helper (their release notes). 3-app free-ID limit → LiveContainer. Without Increased Memory Limit, heavy titles die. Dark Souls III freezes in combat; Sekiro combat crashes; Metro tessellation off.
- **Change here:** Do **not** copy GPL sources. Copy the **crash autotune** idea and the A14/mesh-shader floor (already Apple7 preflight). Keep D3D12 as owner-requested vkd3d experimental, not BCD's MSC runtime.

### Playport (`playport.dev` / `playportdev/playport`)

Claims (unverified here; their own evidence docs, one A19 Pro iPhone on iOS 27): Portal 2 DX9 ~60 fps at 720p; Hollow Knight DXMT 60 fps 720p; Witcher 3 Remastered DX12 ~22 fps hot; RDR2 Story; WoW via Battle.net. **Not independently reproduced in this repository or on an iPad.**

- **Graphics choice (the important part):** Default is **Vulkan on KosmicKrisp** (Mesa Vulkan-for-Metal **ported to iOS**, they say), then DXVK for D3D8–11, vkd3d-proton for D3D12, Zink for OpenGL. **DXMT is optional** for D3D10/11 only. They claim 200+ patches including **geometry shaders and transform feedback in KosmicKrisp** and feature level 12_0 in vkd3d-proton — exactly the MoltenVK holes.
- **32-bit:** iOS keeps the low 4 GB. They give each 32-bit game a 4 GB window higher up and translate every access. **32-bit titles cannot use DXMT** (picking it stops start). Portal 2 is DX9 → DXVK → KosmicKrisp.
- **Failure modes:** Heat parks P-cores (~55 s on W3); Increased Memory Limit required for RDR2/W3; long loads; highlight colour bugs on RDR2; WFE-for-x86-PAUSE raised mean fps but 5× more >150 ms frames so they withdrew it. JIT helper is an app extension; LocalDevVPN + pairing.
- **Change here:** Do not vendor KosmicKrisp (not in this tree; licence/port unreviewed). Do not make DXVK the 64-bit default. **Do** refuse DXMT on i386, remap flag `wow64HighWindow`, treat thermal as a scale problem, keep a report-a-problem zip (already `DebugBundleExporter`). Mark Playport fps numbers as **unverified**.

### Tolkara (`tolkara.org` / `tolkara/tolkara`)

Claims (unverified here; M5 iPad Pro, iPadOS 27, paid developer signing): WoW Classic/Forever is a **native macOS arm64** client (not Windows) at 50% render scale; Heroes III Windows x86 via Wine+FEX; MegaBonk Windows x86-64 via **Wine+FEX+DXVK**; Steam for Windows starts in ~5 min with popup rendering bugs; Cyberpunk macOS ~1 fps, memory.

- **Graphics choice:** Windows D3D → **DXVK and MoltenVK**, with Wine for macOS loaded as an unmodified arm64 Mac program through Tolkara's Mach-O/AppKit translator. That is a **different** stack than Madeira's in-process iOS Wine+DXMT. Local signing cannot run JIT, so **Windows games need Developer service or External JIT**. External JIT "not yet run on a device."
- **Failure modes:** Developer-service JIT prep ~3 MB/s (33 s for Heroes III). Free Apple ID cannot sign increased-memory / extended VA / network extension. They refuse anti-cheat workarounds and trainers. Steam client is an experiment.
- **Change here:** DXVK→MoltenVK remains **optional**, now with a real iPad project that chose it (MegaBonk). Do not load Wine as a Mac app through AppKit shims — Cinderforge stays in-process iOS like Madeira/Playport. Paid-account entitlements stay out of this IPA. No anti-cheat bypass, matching their policy and CodeWeavers.

### CodeWeavers — why kernel anti-cheat will not work (2026-08-31)

Meredith Johnson, CrossOver product: Wine is **entirely userspace**. Kernel anti-cheat needs a kernel module Wine cannot load. A few titles (Helldivers 2, Marvel Rivals) happen to run — accident, not a Wine feature. Proton EAC/BattlEye work when **the publisher ships a Linux anti-cheat** for Steam Deck; that binary is Linux-only and opt-in, so it does not help Mac **or iPadOS**. Circumventing would fight the publisher and invite bans.

- **Change here:** Library badge `antiCheatBlocked`. PE import sniff for EasyAntiCheat/BattlEye/Vanguard/Ricochet. Play throws `WineLaunchError.antiCheatBlocked` with that explanation. No rename-the-exe tricks, no "launch without EAC" helper.

## Defaults baked into code

| Knob | Default | File |
|---|---|---|
| D3D9/10/11 backend (64-bit) | DXMT → Metal | `GraphicsProfile.autoDefault` |
| D3D9/10/11 backend (32-bit) | wined3d → GL → Metal | same; DXMT forbidden |
| D3D12 backend | vkd3d-proton, likely broken | same |
| OpenGL backend | wined3d GL→Metal | same |
| Import priority | d3d11 > d3d10 > d3d9 > opengl > d3d12 > vulkan | `PEImportSniffer.preferredAPI` |
| D3D11 scale / FPS | 75% / 60 | `GraphicsProfile` |
| D3D12 scale / FPS | 50% / 30 | same |
| Shader warm-up | on | same |
| Async compile | on for DXMT, off otherwise | same |
| Hardware TSO | on | `RuntimeEnvironment` |
| 16 KB SMC traps | on | same |
| Stub minidumps | on | same |
| Metal language | 3.1 | `GraphicsPreflight.metalLibLanguage` |
| WINEDEBUG | `+timestamp,err+all,fixme-all,warn-all` | `SessionLog` |
| Play gate | JIT + preflight blockers | `WineLaunchStub` |
| 32-bit DXMT | FAIL | `GraphicsPreflight` |
| 32-bit 4 GB window | `CINDERFORGE_WOW64_HIGH_WINDOW=1` | `RuntimeEnvironment` |
| Dirty last-session | 50% scale, 30 FPS, async off | `GraphicsProfile.applyCrashAutotune` |
| Kernel anti-cheat | Block, never bypass | `CompatibilityClassifier` / Play |
