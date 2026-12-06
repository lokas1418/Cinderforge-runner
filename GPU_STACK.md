# GPU stack (iPadOS, not Mac)

iPadOS is **not** macOS. There is **no** kernel GPU driver to ship, **no**
desktop Vulkan driver, **no** Rosetta, **no** D3DMetal/GPTK in an IPA, and
the process is jetsam'd around **~5 GB** (about 12 GB only with paid
entitlements this app does not use). Translation is **userspace onto Metal**.

Metal feature check runs at launch (`MetalCapabilities`): GPU family,
unified memory, recommended working set, `os_proc_available_memory`,
argument-buffer tier, and the shader-cache directory
(`Caches/ShaderCache`). Per-game profiles live on the detail page.

## Backend chosen for each Windows API

| Game asks for | Default backend | Why |
|---|---|---|
| **Direct3D 9 / 10 / 11** | **DXMT → Metal** | Only path proven to draw real D3D9/11 games on jailed iOS (Madeira). One hop. No Vulkan. Best fit for 5 GB. |
| **Direct3D 9 fallback** | **wined3d → GL → Metal**, optional **DXVK → MoltenVK → Metal** | If DXMT cannot draw the title. See trade-offs below. Not default. |
| **OpenGL (`opengl32.dll`)** | **wined3d on a GL→Metal layer** | Feasible as a compatibility hack (Source `-dxlevel 81` style). Slow; geometry shaders and transform feedback break because Metal has neither. |
| **Direct3D 12** | **vkd3d-proton → MoltenVK → Metal**, **experimental, likely broken** | Owner-requested experiment. vkd3d-proton wants desktop Vulkan 1.3. MoltenVK is a **subset**. Extra hop + D3D12 heaps blow 5 GB. Do not expect a frame. |
| **Vulkan-native** | **No path** | There is no iPadOS Vulkan driver. MoltenVK is a translation layer, not a driver, and KosmicKrisp is macOS-only. |

**Not used:** Apple D3DMetal / GPTK (Mac evaluation, proprietary, not an
iOS binary). KosmicKrisp (macOS 26+ only). A kernel driver (impossible
on iPadOS).

## DX9 alternatives — trade-offs

| | DXMT → Metal (default) | wined3d → GL → Metal | DXVK → MoltenVK → Metal |
|---|---|---|---|
| Hops | 1 | 2 | 2 |
| Proven on jailed iOS | **Yes** | Partial (old Source) | No public iPad proof |
| Geometry shaders | Avoided / rewritten in DXMT | Break | Break (MoltenVK gap) |
| Memory | Lowest | Medium | High |
| When to pick | Always, first | DXMT fails, or the exe imports `opengl32.dll` | Last resort for D3D9/11 if DXMT is wrong and you accept Vulkan subset bugs |

DXVK-over-MoltenVK is **optional**, not default. MoltenVK remains a
Vulkan *portability* subset: no geometry shaders, weak tessellation,
some 1.3 features missing.

## Auto-defaults from the exe

`PEImportSniffer` reads the import table:

| DLL | Detected API | Auto backend | Scale / FPS |
|---|---|---|---|
| `d3d9.dll` | D3D9 | DXMT | 100% / 60, warmup + async on |
| `d3d10.dll` / `d3d11.dll` | D3D10/11 | DXMT | 75% / 60, warmup + async on |
| `opengl32.dll` (no D3D) | OpenGL | wined3d | 100% / 60, async off |
| `d3d12.dll` | D3D12 | vkd3d-proton (likely broken) | 50% / 30, async off |
| `vulkan-1.dll` only | Vulkan | unsupported | 50% / 30 |

The user can still override on the game detail page. DX12 stays labelled
**Likely broken**.

## Per-game profile fields

- API backend
- Resolution + resolution scale (50 / 75 / 100%)
- FPS cap (0 / 30 / 40 / 60 / 120)
- Shader-cache warm-up
- Async compile on/off
- Metal HUD, DXMT strict validation

Shader cache is **Caches/ShaderCache**, never iCloud. First launch stutters.

## v1 recommendation (unchanged by the DX12 experiment)

1. Ship **DXMT → Metal** for D3D9/10/11.
2. Keep wined3d as the OpenGL / DX9 escape hatch.
3. Do not enable DXVK or vkd3d in the default profile.
4. Never bundle D3DMetal.
5. Never wait on a kernel driver.

## Prior-art overrides (see `docs/PRIOR_ART.md`)

- Prefer **D3D11** when an exe imports both `d3d11.dll` and `d3d12.dll` (Unity / GPTK D3D11On12 hole).
- Pin DXMT metallibs to **Metal 3.1** (Madeira 4.1 startup crash).
- Arm FEX SMC traps on **16 KB** host pages; do not run stock Wine's 4 KB PE loader.
- Enable **hardware TSO** on Apple Silicon; do not copy Box64 software strongmem as the default.
- Stub Steam **MiniDumpWriteDump** so crashhandler64 cannot jetsam the single process.
- Do **not** copy GameNative's DXVK default: they have Turnip; we do not.
- Preflight these at launch (`GraphicsPreflight`) and refuse Play on FAIL.
- **32-bit exe + DXMT = FAIL** (Playport: those titles do not start). Default 32-bit D3D to wined3d.
- **KosmicKrisp-on-iOS** is a Playport claim, not in this IPA. Do not treat it as a kernel Vulkan driver.
- **Tolkara** runs Windows D3D through DXVK+MoltenVK on an M5 iPad (MegaBonk claim). Keep that path optional.
- **Kernel anti-cheat:** block. Wine cannot load it (CodeWeavers 2026-08-31).
