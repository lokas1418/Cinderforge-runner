import Foundation

enum WineLaunchError: Error, Equatable {
    case jitRequired
    case missingExecutable
    case preflightFailed(String)
    case antiCheatBlocked
    case stubRuntime
}

struct WineLaunchRequest: Equatable, Sendable {
    var exe: URL
    var appID: UInt32
    var profile: GraphicsProfile
    var settings: GameLaunchSettings
    var padKind: PadKind
    var touchpadMouse: Bool
}

/// Hands the owned Windows exe to the (not yet linked) Wine/FEX runtime.
/// Launch is gated on CS_DEBUGGED / the return-42 probe, then on graphics
/// preflight. FEX+Wine+DXMT themselves are still a stub.
enum WineLaunchStub {
    static func canLaunch(status: JITDisplayStatus) -> Bool {
        switch status {
        case .attached, .executedOK:
            return true
        case .noJIT, .failed, .noDebugger:
            return false
        }
    }

    static func launch(
        _ request: WineLaunchRequest,
        status: JITDisplayStatus,
        metal: MetalCapabilities,
        sessionID: String
    ) throws {
        guard canLaunch(status: status) || cf_jit_cs_debugged() else {
            throw WineLaunchError.jitRequired
        }
        guard FileManager.default.fileExists(atPath: request.exe.path) else {
            throw WineLaunchError.missingExecutable
        }
        let items = GraphicsPreflight.run(
            metal: metal,
            jitAttached: cf_jit_cs_debugged() || canLaunch(status: status),
            probeOK: status == .executedOK,
            profile: request.profile
        )
        if let blocker = GraphicsPreflight.blocking(items).first {
            throw WineLaunchError.preflightFailed(blocker.detail)
        }
        let mods = ModStore.load(appID: request.appID)
        let env = RuntimeEnvironment.variables(
            profile: request.profile,
            metal: metal,
            sessionID: sessionID,
            dllOverrides: mods.dllOverrides,
            pad: WineGamepadBridge.launchEnvironment(
                kind: request.padKind,
                touchpadMouse: request.touchpadMouse
            )
        )
        LastLaunchStore.record(request, env: env)
        // FEX + Wine ARM64EC + DXMT are not linked in this tree. The call
        // records the exe, profile, and env so a later runtime can exec
        // in-process.
        throw WineLaunchError.stubRuntime
    }
}

enum LastLaunchStore {
    static func record(_ request: WineLaunchRequest, env: [String: String] = [:]) {
        UserDefaults.standard.set(request.exe.path, forKey: "last-launch-exe")
        UserDefaults.standard.set(Int(request.appID), forKey: "last-launch-appid")
        UserDefaults.standard.set(request.profile.backend.rawValue, forKey: "last-launch-backend")
        if let data = try? JSONEncoder().encode(env) {
            UserDefaults.standard.set(data, forKey: "last-launch-env")
        }
        SteamLog.event("play queued app=\(request.appID) backend=\(request.profile.backend.rawValue)")
    }

    static func lastPath() -> String? {
        UserDefaults.standard.string(forKey: "last-launch-exe")
    }
}
