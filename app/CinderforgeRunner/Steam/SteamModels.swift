import Foundation

enum SteamGuardKind: String, Equatable, Sendable, CaseIterable {
    case email
    case mobileAuthenticator
}

enum SteamAuthPhase: Equatable, Sendable {
    case signedOut
    case signingIn
    case awaitingGuard(kind: SteamGuardKind)
    case awaitingQR(challengeURL: String)
    case signedIn(accountName: String)
    case failed(message: String)
}

struct SteamTokens: Equatable, Sendable {
    var accountName: String
    var refreshToken: String
    var accessToken: String
    var steamID: UInt64
}

struct SteamQRChallenge: Equatable, Sendable {
    var challengeURL: String
    var clientID: String
    var requestID: Data
    var interval: TimeInterval
}

enum SteamAuthError: Error, Equatable {
    case invalidCredentials
    case guardRequired(SteamGuardKind)
    case guardRejected
    case qrExpired
    case network
    case keychain
    case cancelled
    case rsa
    case server(String)
}

struct OwnedGame: Identifiable, Equatable, Hashable, Sendable {
    var id: UInt32 { appID }
    var appID: UInt32
    var name: String
    var playtimeMinutes: UInt32
    var windowsDepotBytes: UInt64
    var compatibility: CompatibilityStatus
    var headerImagePath: String
    var executableRelativePath: String
}

enum CompatibilityStatus: String, Equatable, Sendable, CaseIterable {
    case unknown
    case dx9to11Likely
    case dx12
    case antiCheatBlocked
    case vulkan
    case nativeLinux

    var label: String {
        switch self {
        case .unknown:
            return "Unknown"
        case .dx9to11Likely:
            return "DX9–11 likely"
        case .dx12:
            return "DX12"
        case .antiCheatBlocked:
            return "Anti-cheat blocked"
        case .vulkan:
            return "Vulkan"
        case .nativeLinux:
            return "Native Linux"
        }
    }

    var shortBadge: String {
        switch self {
        case .unknown:
            return "—"
        case .dx9to11Likely:
            return "DX9/11"
        case .dx12:
            return "DX12"
        case .antiCheatBlocked:
            return "Anti-cheat"
        case .vulkan:
            return "Vulkan"
        case .nativeLinux:
            return "Linux"
        }
    }
}

enum SteamCDN {
    static let storeHost = "cdn.cloudflare.steamstatic.com"
    static let apiHost = "api.steampowered.com"

    static func headerImageURL(appID: UInt32) -> URL {
        URL(string: "https://\(storeHost)/steam/apps/\(appID)/header.jpg")!
    }

    static func libraryCapsuleURL(appID: UInt32) -> URL {
        URL(string: "https://\(storeHost)/steam/apps/\(appID)/library_600x900.jpg")!
    }

    static func libraryHeroURL(appID: UInt32) -> URL {
        URL(string: "https://\(storeHost)/steam/apps/\(appID)/library_hero.jpg")!
    }

    static func pageBackgroundURL(appID: UInt32) -> URL {
        URL(string: "https://\(storeHost)/steam/apps/\(appID)/page_bg_generated_v6b.jpg")!
    }

    /// Depot chunk GET used by SteamKit2 / DepotDownloader after CM auth.
    /// Chunks are encrypted; ownership is enforced by the depot key + CDN token,
    /// not by this URL shape.
    static func depotChunkURL(host: String, depotID: UInt32, chunkID: String, token: String? = nil) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/depot/\(depotID)/chunk/\(chunkID.lowercased())"
        if let token, !token.isEmpty {
            components.query = token.hasPrefix("?") ? String(token.dropFirst()) : token
        }
        return components.url!
    }

    static func depotManifestURL(
        host: String,
        depotID: UInt32,
        manifestID: UInt64,
        code: UInt64 = 0,
        token: String? = nil
    ) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        if code > 0 {
            components.path = "/depot/\(depotID)/manifest/\(manifestID)/5/\(code)"
        } else {
            components.path = "/depot/\(depotID)/manifest/\(manifestID)/5"
        }
        if let token, !token.isEmpty {
            components.query = token.hasPrefix("?") ? String(token.dropFirst()) : token
        }
        return components.url!
    }

    static func gamesRoot() -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return documents.appendingPathComponent("Games", isDirectory: true)
    }

    static func installDirectory(appID: UInt32) -> URL {
        gamesRoot().appendingPathComponent(String(appID), isDirectory: true)
    }
}

struct WindowsDepot: Equatable, Sendable {
    var depotID: UInt32
    var manifestID: UInt64
    var size: UInt64
    var oslist: String
}

struct AppInfoRecord: Equatable, Sendable {
    var appID: UInt32
    var name: String
    var executable: String
    var launchAPI: String
    var tags: Set<String>
    var depots: [WindowsDepot]
    var bytes: UInt64
}
