import Foundation

/// Wine / FEX / DXMT / MoltenVK environment derived from a graphics
/// profile. Keys only — no account data.
enum RuntimeEnvironment {
    static func variables(
        profile: GraphicsProfile,
        metal: MetalCapabilities,
        sessionID: String,
        dllOverrides: [WineDLLOverride] = [],
        pad: [String: String] = [:]
    ) -> [String: String] {
        let logs = SessionLog.sessionDirectory(id: sessionID)
        var env: [String: String] = [
            "WINEDEBUG": SessionLog.wineDefault,
            "WINEPREFIX": "Documents/WinePrefix",
            "DXMT_LOG_PATH": logs.appendingPathComponent("dxmt.log").path,
            "FEX_OUTPUTLOG": logs.appendingPathComponent("fex.log").path,
            "DXMT_SHADER_CACHE": metal.shaderCacheDirectory,
            "DXMT_METAL_LANGUAGE": profile.metalLibLanguage,
            "METAL_DEVICE_WRAPPER_TYPE": "0",
            "MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS": "1",
            "MVK_CONFIG_RESUME_LOST_DEVICE": "0",
            "DXVK_HUD": "0",
            "DXVK_ASYNC": "0",
            "WINEDLLOVERRIDES": WineDLLOverride.merged(backend: profile.backend, extras: dllOverrides),
            "CINDERFORGE_BACKEND": profile.backend.rawValue,
            "CINDERFORGE_SCALE": String(profile.resolutionScale),
            "CINDERFORGE_FPS": String(profile.fpsCap),
        ]
        if profile.hardwareTSO {
            env["FEX_TSOENABLED"] = "1"
            env["FEX_HOSTTSO"] = "1"
        } else {
            env["FEX_TSOENABLED"] = "0"
        }
        if profile.smcTrap16k {
            env["FEX_SMC_TRAP_PAGE_SIZE"] = "16384"
        }
        if profile.stubMinidumps {
            env["WINE_DISABLE_CRASH_DIALOG"] = "1"
            env["CINDERFORGE_STUB_MINIDUMP"] = "1"
        }
        if profile.metalHUD {
            env["MTL_HUD_ENABLED"] = "1"
            env["DXMT_METAL_HUD"] = "1"
        } else {
            env["MTL_HUD_ENABLED"] = "0"
        }
        if profile.dxmtStrict {
            env["MTL_SHADER_VALIDATION"] = "1"
            env["DXMT_DEBUG"] = "1"
        } else {
            env["MTL_SHADER_VALIDATION"] = "0"
        }
        if profile.asyncCompile {
            env["DXMT_ASYNC_PRESENT"] = "1"
        } else {
            env["DXMT_ASYNC_PRESENT"] = "0"
        }
        if profile.shaderCacheWarmup {
            env["DXMT_SHADER_WARMUP"] = "1"
        }
        if profile.wow64HighWindow {
            env["CINDERFORGE_WOW64_HIGH_WINDOW"] = "1"
        }
        env["CINDERFORGE_GUEST_ARCH"] = profile.guestArch.rawValue
        for (key, value) in pad {
            env[key] = value
        }
        return env
    }

    static func dllOverrides(for backend: GraphicsBackend) -> String {
        switch backend {
        case .dxmtMetal:
            return "d3d9,d3d10,d3d11,dxgi=n,b;d3d12=b"
        case .wined3dGLMetal:
            return "d3d8,d3d9,d3d11,opengl32=b"
        case .dxvkMoltenVK:
            return "d3d9,d3d10,d3d11,dxgi=n;d3d12=b"
        case .vkd3dMoltenVK:
            return "d3d12,d3d12core,dxgi=n"
        case .unsupported:
            return ""
        }
    }

    static func containsSecrets(_ env: [String: String]) -> Bool {
        let blob = env.keys.joined(separator: " ") + env.values.joined(separator: " ")
        let lower = blob.lowercased()
        return lower.contains("password")
            || lower.contains("refresh_token")
            || lower.contains("access_token")
            || lower.contains("guard")
    }
}
