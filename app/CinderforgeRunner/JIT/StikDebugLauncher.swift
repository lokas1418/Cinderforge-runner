import Foundation
import UIKit

enum StikDebugLauncherError: Error, Equatable {
    case scriptMissing
    case invalidURL
    case openFailed
}

/// Opens StikDebug the way Madeira does: `stikdebug://enable-jit` with
/// `bundle-id`, `pid`, and base64 `script-data` from the bundled script.
enum StikDebugLauncher {
    static let canonicalScheme = "stikdebug"
    static let legacyScheme = "stikjit"
    static let scriptResourceName = "cinderforge-jit"
    static let waitTimeout: TimeInterval = 90

    static var scriptData: Data? {
        guard let url = Bundle.main.url(forResource: scriptResourceName, withExtension: "js") else {
            return nil
        }
        return try? Data(contentsOf: url)
    }

    @MainActor
    static var isAvailable: Bool {
        guard let url = URL(string: "\(canonicalScheme)://enable-jit") else {
            return false
        }
        return UIApplication.shared.canOpenURL(url)
    }

    static func enableJITURL(bundleID: String, pid: pid_t, script: Data) -> URL? {
        var components = URLComponents()
        components.scheme = canonicalScheme
        components.host = "enable-jit"
        components.queryItems = [
            URLQueryItem(name: "bundle-id", value: bundleID),
            URLQueryItem(name: "pid", value: String(pid)),
            URLQueryItem(name: "script-data", value: script.base64EncodedString()),
        ]
        return components.url
    }

    @MainActor
    static func enableJIT() async throws {
        guard let bundleID = Bundle.main.bundleIdentifier,
              let script = scriptData,
              let url = enableJITURL(bundleID: bundleID, pid: getpid(), script: script)
        else {
            throw StikDebugLauncherError.scriptMissing
        }

        let opened: Bool = await withCheckedContinuation { continuation in
            UIApplication.shared.open(url, options: [:]) { success in
                continuation.resume(returning: success)
            }
        }
        if !opened {
            throw StikDebugLauncherError.openFailed
        }
    }
}
