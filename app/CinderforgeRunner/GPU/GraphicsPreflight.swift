import Darwin
import Foundation

enum PreflightSeverity: String, Equatable, Sendable {
    case ok
    case warn
    case fail
}

struct PreflightItem: Equatable, Identifiable, Sendable {
    var id: String
    var title: String
    var severity: PreflightSeverity
    var detail: String
}

/// Launch-time checks grounded in Madeira, FEX, UTM SE, Winlator, and
/// DXMT failures — not Mac GPTK assumptions.
enum GraphicsPreflight {
    static let expectedHostPageSize = 16_384
    static let jetsamWarnBytes: UInt64 = 6_000_000_000
    static let metalLibLanguage = "3.1"

    static func hostPageSize() -> Int {
        let size = sysconf(Int32(_SC_PAGESIZE))
        return size > 0 ? Int(size) : expectedHostPageSize
    }

    static func run(
        metal: MetalCapabilities,
        jitAttached: Bool,
        probeOK: Bool,
        profile: GraphicsProfile
    ) -> [PreflightItem] {
        var items: [PreflightItem] = []

        if jitAttached {
            items.append(PreflightItem(
                id: "jit",
                title: "JIT / W^X",
                severity: probeOK ? .ok : .warn,
                detail: probeOK
                    ? "CS_DEBUGGED is set. FEX may dual-map RX/RW 16 KB pages."
                    : "Debugger attached but the return-42 probe has not passed. UTM SE showed interpreter-only is unusable for games — run the probe before Play."
            ))
        } else {
            items.append(PreflightItem(
                id: "jit",
                title: "JIT / W^X",
                severity: .fail,
                detail: "No CS_DEBUGGED. iPadOS W^X blocks FEX/Box64 code pages. Enable StikDebug (not a QEMU/UTM SE path)."
            ))
        }

        let page = hostPageSize()
        if page == expectedHostPageSize {
            items.append(PreflightItem(
                id: "pagesize",
                title: "Host page size 16 KB",
                severity: .ok,
                detail: "Expected on Apple Silicon iPad. FEX SMC write-traps must arm the whole 16 KB host page, not a 4 KB guest page (Madeira/Project Zomboid stale JIT)."
            ))
        } else {
            items.append(PreflightItem(
                id: "pagesize",
                title: "Host page size \(page) B",
                severity: .warn,
                detail: "Wine's native 4 KB PE loader rejects 16 KB hosts. Translation must stay on FEX ARM64EC, not a stock wineserver."
            ))
        }

        if metal.supportsApple7 {
            items.append(PreflightItem(
                id: "metal-family",
                title: "GPU family \(metal.gpuFamily)",
                severity: .ok,
                detail: "Apple7+ exposes mesh shaders so DXMT can emulate D3D11 geometry/tessellation. Below Apple7 those stages have no Metal path."
            ))
        } else {
            items.append(PreflightItem(
                id: "metal-family",
                title: "GPU family \(metal.gpuFamily)",
                severity: .fail,
                detail: "Need Apple7 or newer for DXMT mesh-shader GS/tess. This device cannot draw those D3D11 titles."
            ))
        }

        if metal.hasUnifiedMemory {
            items.append(PreflightItem(
                id: "uma",
                title: "Unified memory",
                severity: .ok,
                detail: "Apple Silicon UMA. DXMT textures share the same ~5 GB jetsam budget as FEX code caches."
            ))
        } else {
            items.append(PreflightItem(
                id: "uma",
                title: "Unified memory",
                severity: .warn,
                detail: "Device did not report UMA. Unexpected on an M-series iPad."
            ))
        }

        if metal.recommendedWorkingSetBytes > 0 && metal.recommendedWorkingSetBytes < jetsamWarnBytes {
            items.append(PreflightItem(
                id: "jetsam",
                title: "Working set under 6 GB",
                severity: .warn,
                detail: "iPadOS jetsam will kill D3D12 heaps and DXVK residency. Keep DXMT, 75% scale, 60 FPS. Madeira's MemoryHost extension is not in this IPA."
            ))
        } else {
            items.append(PreflightItem(
                id: "jetsam",
                title: "Working set",
                severity: .ok,
                detail: "Reported working set \(metal.recommendedWorkingSetBytes) bytes."
            ))
        }

        let cache = MetalCapabilities.shaderCacheURL()
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: cache.path, isDirectory: &isDir), isDir.boolValue {
            items.append(PreflightItem(
                id: "shader-cache",
                title: "Shader cache",
                severity: .ok,
                detail: "Writable at \(cache.lastPathComponent). First-run stalls without warm-up (DXMT/DXVK lesson)."
            ))
        } else {
            items.append(PreflightItem(
                id: "shader-cache",
                title: "Shader cache",
                severity: .fail,
                detail: "Caches/ShaderCache is missing. Pipeline compiles will hitch every launch."
            ))
        }

        if profile.metalLibLanguage == Self.metalLibLanguage {
            items.append(PreflightItem(
                id: "metallib",
                title: "Metal lib language \(profile.metalLibLanguage)",
                severity: .ok,
                detail: "Pinned to 3.1. Madeira 0.1.0 shipped 4.1 metallibs and every D3D9/11 game failed on iOS 26 ('language version 4.1 not supported')."
            ))
        } else {
            items.append(PreflightItem(
                id: "metallib",
                title: "Metal lib language \(profile.metalLibLanguage)",
                severity: .fail,
                detail: "Use Metal 3.1. 4.1 metallibs crash at startup on anything older than iOS 27's compiler."
            ))
        }

        items.append(PreflightItem(
            id: "d3dmetal",
            title: "D3DMetal / GPTK",
            severity: .ok,
            detail: "Not bundled. Whisky/CrossOver prefer D3DMetal on Mac; it is a proprietary Mac evaluation binary and is not an iPadOS dylib."
        ))

        if profile.hardwareTSO {
            items.append(PreflightItem(
                id: "tso",
                title: "Hardware TSO",
                severity: .ok,
                detail: "Apple Silicon can enter x86 TSO. FEX ARM64EC should set ProcessFexHardwareTso. Software TSO on vectors is a large slowdown; Box64 STRONGMEM is the fallback, not the default here."
            ))
        } else {
            items.append(PreflightItem(
                id: "tso",
                title: "Hardware TSO off",
                severity: .warn,
                detail: "x86 games race on ARM weak ordering. Only disable TSO for a known-good single-thread title."
            ))
        }

        if profile.guestArch.isWow64 && profile.backend == .dxmtMetal {
            items.append(PreflightItem(
                id: "wow64-dxmt",
                title: "32-bit + DXMT",
                severity: .fail,
                detail: "Playport (unverified here): 32-bit titles that pick DXMT do not start. iOS owns the low 4 GB. Use wined3d or DXVK. KosmicKrisp is not in this IPA."
            ))
        } else if profile.guestArch.isWow64 && profile.wow64HighWindow {
            items.append(PreflightItem(
                id: "wow64-window",
                title: "32-bit high window",
                severity: .ok,
                detail: "Will remap the guest 4 GB window above iOS's reserved low 4 GB (Playport technique). Unverified on this device."
            ))
        }

        switch ProcessInfo.processInfo.thermalState {
        case .serious, .critical:
            items.append(PreflightItem(
                id: "thermal",
                title: "Thermal throttle",
                severity: .warn,
                detail: "Playport's Witcher 3 notes (unverified here): after ~55 s the SoC parks P-cores. Drop to 50% scale / 30 FPS. Resolution is the lever, not a new backend."
            ))
        case .nominal, .fair:
            break
        @unknown default:
            break
        }

        switch profile.backend {
        case .vkd3dMoltenVK:
            items.append(PreflightItem(
                id: "dx12",
                title: "D3D12 backend",
                severity: .fail,
                detail: "vkd3d-proton → MoltenVK is experimental and likely broken (no iPad Vulkan driver, no geometry shaders, 5 GB heaps). Playport claims D3D12 via KosmicKrisp; that driver is not vendored here. Madeira/BCD use a custom Metal D3D12, also not this path."
            ))
        case .dxvkMoltenVK:
            items.append(PreflightItem(
                id: "dxvk",
                title: "DXVK → MoltenVK",
                severity: .warn,
                detail: "Tolkara's Windows path on M5 (MegaBonk claim, unverified here). Playport's default is DXVK → KosmicKrisp, not MoltenVK; they say they patched GS/xfb into KosmicKrisp. MoltenVK still lacks those. Optional last resort."
            ))
        case .unsupported:
            items.append(PreflightItem(
                id: "nopath",
                title: "No graphics path",
                severity: .fail,
                detail: "Native Vulkan or GPU anti-cheat has no iPadOS translation. Kernel anti-cheat will not run in Wine (CodeWeavers)."
            ))
        case .dxmtMetal, .wined3dGLMetal:
            items.append(PreflightItem(
                id: "backend",
                title: profile.backend.label,
                severity: .ok,
                detail: profile.backend.detail
            ))
        }

        return items
    }

    static func blocking(_ items: [PreflightItem]) -> [PreflightItem] {
        items.filter { $0.severity == .fail }
    }
}
