import Foundation

/// Userspace translation only. iPadOS has no kernel GPU driver, no
/// D3DMetal/GPTK, no Rosetta, and MoltenVK is a Vulkan *subset*.
enum GraphicsBackend: String, Codable, CaseIterable, Identifiable, Sendable {
    case dxmtMetal
    case wined3dGLMetal
    case dxvkMoltenVK
    case vkd3dMoltenVK
    case unsupported

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dxmtMetal:
            return "DXMT → Metal"
        case .wined3dGLMetal:
            return "wined3d → GL → Metal"
        case .dxvkMoltenVK:
            return "DXVK → MoltenVK → Metal"
        case .vkd3dMoltenVK:
            return "vkd3d-proton → MoltenVK → Metal"
        case .unsupported:
            return "No path"
        }
    }

    var shortLabel: String {
        switch self {
        case .dxmtMetal:
            return "DXMT"
        case .wined3dGLMetal:
            return "wined3d"
        case .dxvkMoltenVK:
            return "DXVK"
        case .vkd3dMoltenVK:
            return "vkd3d"
        case .unsupported:
            return "None"
        }
    }

    var covers: String {
        switch self {
        case .dxmtMetal:
            return "Direct3D 9 / 10 / 11 (default)"
        case .wined3dGLMetal:
            return "OpenGL, and DX9 as a fallback"
        case .dxvkMoltenVK:
            return "Direct3D 9 / 11 via Vulkan (optional)"
        case .vkd3dMoltenVK:
            return "Direct3D 12 (experimental)"
        case .unsupported:
            return "No viable iPadOS translation"
        }
    }

    var status: BackendStatus {
        switch self {
        case .dxmtMetal:
            return .defaultPath
        case .wined3dGLMetal:
            return .fallback
        case .dxvkMoltenVK:
            return .optional
        case .vkd3dMoltenVK:
            return .experimentalBroken
        case .unsupported:
            return .blocked
        }
    }

    var detail: String {
        switch self {
        case .dxmtMetal:
            return "Default. Madeira's proven D3D9/10/11 → Metal path. No Vulkan in the middle. Fits the ~5 GB jetsam budget better than a DXVK stack."
        case .wined3dGLMetal:
            return "Wine's own D3D/GL, then a GL→Metal layer (or wined3d's GL on top of MoltenVK/Zink). Practical for old OpenGL titles and as a DX9 escape hatch when DXMT fails. Slower; geometry-shader / transform-feedback games break."
        case .dxvkMoltenVK:
            return "Optional DX9/11 alternative. Extra hop (D3D→Vulkan→Metal). MoltenVK is a subset: no geometry shaders, weak tessellation. Higher memory. Keep off unless DXMT cannot draw the title."
        case .vkd3dMoltenVK:
            return "Experimental and likely broken on iPadOS. vkd3d-proton expects a desktop Vulkan 1.3 device. MoltenVK is portability-only, there is no iPadOS Vulkan driver, and D3D12 heaps blow the 5 GB limit. Marked broken until proven otherwise."
        case .unsupported:
            return "Native Vulkan-only or anti-cheat GPU hooks have no iPadOS path."
        }
    }
}

enum BackendStatus: String, Equatable, Sendable {
    case defaultPath
    case fallback
    case optional
    case experimentalBroken
    case blocked

    var badge: String {
        switch self {
        case .defaultPath:
            return "Default"
        case .fallback:
            return "Fallback"
        case .optional:
            return "Optional"
        case .experimentalBroken:
            return "Likely broken"
        case .blocked:
            return "Blocked"
        }
    }
}

enum GuestArch: String, Codable, Equatable, Sendable, CaseIterable {
    case i386
    case amd64
    case arm64
    case unknown

    var id: String { rawValue }

    var label: String {
        switch self {
        case .i386:
            return "32-bit x86"
        case .amd64:
            return "64-bit x86-64"
        case .arm64:
            return "ARM64"
        case .unknown:
            return "Unknown"
        }
    }

    var isWow64: Bool {
        self == .i386
    }
}

enum DetectedWinAPI: String, Codable, Equatable, Sendable, CaseIterable {
    case d3d9
    case d3d10
    case d3d11
    case d3d12
    case opengl
    case vulkan
    case unknown

    var label: String {
        switch self {
        case .d3d9:
            return "Direct3D 9"
        case .d3d10:
            return "Direct3D 10"
        case .d3d11:
            return "Direct3D 11"
        case .d3d12:
            return "Direct3D 12"
        case .opengl:
            return "OpenGL"
        case .vulkan:
            return "Vulkan"
        case .unknown:
            return "Unknown"
        }
    }
}
