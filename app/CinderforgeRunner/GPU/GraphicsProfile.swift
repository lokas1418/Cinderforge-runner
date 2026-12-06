import Foundation

struct GraphicsProfile: Codable, Equatable, Sendable {
    var backend: GraphicsBackend
    var detectedAPI: DetectedWinAPI
    var resolution: GameResolution
    var resolutionScale: Double
    var fpsCap: Int
    var shaderCacheWarmup: Bool
    var asyncCompile: Bool
    var metalHUD: Bool
    var dxmtStrict: Bool
    /// Apple Silicon hardware TSO (FEX ProcessFexHardwareTso).
    var hardwareTSO: Bool
    /// Arm FEX SMC write-traps on the 16 KB host page, not 4 KB.
    var smcTrap16k: Bool
    /// Stub Steam MiniDumpWriteDump so crashhandler64 cannot jetsam us.
    var stubMinidumps: Bool
    /// Metallib language. Must stay 3.1 (Madeira 4.1 startup crash).
    var metalLibLanguage: String
    /// PE machine. 32-bit titles cannot use DXMT (Playport: choosing DXMT stops start).
    var guestArch: GuestArch
    /// Remap the 32-bit 4 GB window above iOS's reserved low 4 GB (Playport).
    var wow64HighWindow: Bool

    static let scaleChoices: [Double] = [0.50, 0.75, 1.00]
    static let fpsChoices = [0, 30, 40, 60, 120]

    static let `default` = GraphicsProfile(
        backend: .dxmtMetal,
        detectedAPI: .unknown,
        resolution: .native,
        resolutionScale: 0.75,
        fpsCap: 60,
        shaderCacheWarmup: true,
        asyncCompile: true,
        metalHUD: false,
        dxmtStrict: false,
        hardwareTSO: true,
        smcTrap16k: true,
        stubMinidumps: true,
        metalLibLanguage: GraphicsPreflight.metalLibLanguage,
        guestArch: .unknown,
        wow64HighWindow: false
    )

    /// Auto-defaults from PE imports. Prefer D3D11 over D3D12 when both
    /// appear (Unity/GPTK: D3D11On12 is missing, DX12 is the broken path).
    static func autoDefault(dlls: [String], arch: GuestArch = .unknown) -> GraphicsProfile {
        let apis = PEImportSniffer.detectedAPIs(dlls: dlls)
        let preferred = PEImportSniffer.preferredAPI(apis)
        var profile = GraphicsProfile.default
        profile.detectedAPI = preferred
        profile.guestArch = arch
        profile.wow64HighWindow = arch.isWow64
        switch preferred {
        case .d3d9:
            profile.backend = arch.isWow64 ? .wined3dGLMetal : .dxmtMetal
            profile.resolutionScale = 1.0
            profile.fpsCap = 60
            profile.shaderCacheWarmup = true
            profile.asyncCompile = !arch.isWow64
        case .d3d10, .d3d11:
            profile.backend = arch.isWow64 ? .wined3dGLMetal : .dxmtMetal
            profile.resolutionScale = 0.75
            profile.fpsCap = 60
            profile.shaderCacheWarmup = true
            profile.asyncCompile = !arch.isWow64
        case .opengl:
            profile.backend = .wined3dGLMetal
            profile.resolutionScale = 1.0
            profile.fpsCap = 60
            profile.asyncCompile = false
        case .d3d12:
            profile.backend = .vkd3dMoltenVK
            profile.resolutionScale = 0.50
            profile.fpsCap = 30
            profile.shaderCacheWarmup = true
            profile.asyncCompile = false
        case .vulkan:
            profile.backend = .unsupported
            profile.fpsCap = 30
            profile.resolutionScale = 0.50
        case .unknown:
            profile.backend = arch.isWow64 ? .wined3dGLMetal : .dxmtMetal
            profile.resolutionScale = 0.75
        }
        return profile
    }

    static func allowedBackends(for api: DetectedWinAPI, arch: GuestArch = .unknown) -> [GraphicsBackend] {
        let backends: [GraphicsBackend]
        switch api {
        case .d3d9:
            backends = [.dxmtMetal, .wined3dGLMetal, .dxvkMoltenVK]
        case .d3d10, .d3d11:
            backends = [.dxmtMetal, .dxvkMoltenVK, .wined3dGLMetal]
        case .d3d12:
            backends = [.vkd3dMoltenVK]
        case .opengl:
            backends = [.wined3dGLMetal]
        case .vulkan:
            backends = [.unsupported]
        case .unknown:
            backends = [.dxmtMetal, .wined3dGLMetal]
        }
        // Playport: 32-bit games that pick DXMT do not start. Keep wined3d /
        // DXVK-over-MoltenVK. KosmicKrisp is not in this IPA.
        if arch.isWow64 {
            let filtered = backends.filter { $0 != .dxmtMetal }
            return filtered.isEmpty ? backends : filtered
        }
        return backends
    }

    /// BCD auto-tunes after a crash. Drop scale and FPS; do not touch backend.
    static func applyCrashAutotune(appID: UInt32) -> GraphicsProfile {
        var profile = load(appID: appID)
        if profile.resolutionScale > 0.50 {
            profile.resolutionScale = 0.50
        }
        if profile.fpsCap == 0 || profile.fpsCap > 30 {
            profile.fpsCap = 30
        }
        profile.asyncCompile = false
        profile.save(appID: appID)
        return profile
    }

    static func load(appID: UInt32) -> GraphicsProfile {
        let key = "graphics-profile-\(appID)"
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(GraphicsProfile.self, from: data) else {
            return .default
        }
        return decoded
    }

    func save(appID: UInt32) {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: "graphics-profile-\(appID)")
        }
    }

    var scaleLabel: String {
        "\(Int(resolutionScale * 100))%"
    }

    var fpsLabel: String {
        fpsCap == 0 ? "Uncapped" : "\(fpsCap) FPS"
    }

    init(
        backend: GraphicsBackend,
        detectedAPI: DetectedWinAPI,
        resolution: GameResolution,
        resolutionScale: Double,
        fpsCap: Int,
        shaderCacheWarmup: Bool,
        asyncCompile: Bool,
        metalHUD: Bool,
        dxmtStrict: Bool,
        hardwareTSO: Bool,
        smcTrap16k: Bool,
        stubMinidumps: Bool,
        metalLibLanguage: String,
        guestArch: GuestArch,
        wow64HighWindow: Bool
    ) {
        self.backend = backend
        self.detectedAPI = detectedAPI
        self.resolution = resolution
        self.resolutionScale = resolutionScale
        self.fpsCap = fpsCap
        self.shaderCacheWarmup = shaderCacheWarmup
        self.asyncCompile = asyncCompile
        self.metalHUD = metalHUD
        self.dxmtStrict = dxmtStrict
        self.hardwareTSO = hardwareTSO
        self.smcTrap16k = smcTrap16k
        self.stubMinidumps = stubMinidumps
        self.metalLibLanguage = metalLibLanguage
        self.guestArch = guestArch
        self.wow64HighWindow = wow64HighWindow
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        backend = try container.decodeIfPresent(GraphicsBackend.self, forKey: .backend) ?? .dxmtMetal
        detectedAPI = try container.decodeIfPresent(DetectedWinAPI.self, forKey: .detectedAPI) ?? .unknown
        resolution = try container.decodeIfPresent(GameResolution.self, forKey: .resolution) ?? .native
        resolutionScale = try container.decodeIfPresent(Double.self, forKey: .resolutionScale) ?? 0.75
        fpsCap = try container.decodeIfPresent(Int.self, forKey: .fpsCap) ?? 60
        shaderCacheWarmup = try container.decodeIfPresent(Bool.self, forKey: .shaderCacheWarmup) ?? true
        asyncCompile = try container.decodeIfPresent(Bool.self, forKey: .asyncCompile) ?? true
        metalHUD = try container.decodeIfPresent(Bool.self, forKey: .metalHUD) ?? false
        dxmtStrict = try container.decodeIfPresent(Bool.self, forKey: .dxmtStrict) ?? false
        hardwareTSO = try container.decodeIfPresent(Bool.self, forKey: .hardwareTSO) ?? true
        smcTrap16k = try container.decodeIfPresent(Bool.self, forKey: .smcTrap16k) ?? true
        stubMinidumps = try container.decodeIfPresent(Bool.self, forKey: .stubMinidumps) ?? true
        metalLibLanguage = try container.decodeIfPresent(String.self, forKey: .metalLibLanguage)
            ?? GraphicsPreflight.metalLibLanguage
        guestArch = try container.decodeIfPresent(GuestArch.self, forKey: .guestArch) ?? .unknown
        wow64HighWindow = try container.decodeIfPresent(Bool.self, forKey: .wow64HighWindow) ?? false
    }
}

extension GameLaunchSettings {
    init(profile: GraphicsProfile) {
        self.init(
            resolution: profile.resolution,
            fpsCap: profile.fpsCap,
            dxmtAsync: profile.asyncCompile,
            dxmtMetalHUD: profile.metalHUD,
            dxmtStrict: profile.dxmtStrict
        )
    }
}
