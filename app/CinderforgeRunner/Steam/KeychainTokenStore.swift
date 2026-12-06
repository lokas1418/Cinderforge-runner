import Foundation
import Security

/// Refresh/access tokens go in the Keychain, never Documents or logs.
@MainActor
final class KeychainTokenStore: SteamTokenStore {
    static let service = "com.cinderforge.runner.steam.tokens"

    func save(_ tokens: SteamTokens) throws {
        try delete()
        let payload = try JSONEncoder().encode(EncodableTokens(tokens))
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: tokens.accountName,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: payload,
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw SteamAuthError.keychain
        }
    }

    func load() throws -> SteamTokens? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecReturnData as String: true,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess,
              let item = result as? [String: Any],
              let data = item[kSecValueData as String] as? Data
        else {
            throw SteamAuthError.keychain
        }
        return try JSONDecoder().decode(EncodableTokens.self, from: data).tokens
    }

    func delete() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SteamAuthError.keychain
        }
    }
}

private struct EncodableTokens: Codable {
    var accountName: String
    var refreshToken: String
    var accessToken: String
    var steamID: UInt64

    init(_ tokens: SteamTokens) {
        accountName = tokens.accountName
        refreshToken = tokens.refreshToken
        accessToken = tokens.accessToken
        steamID = tokens.steamID
    }

    var tokens: SteamTokens {
        SteamTokens(
            accountName: accountName,
            refreshToken: refreshToken,
            accessToken: accessToken,
            steamID: steamID
        )
    }
}

/// In-memory store for SwiftUI previews and host tests. Not for device use.
@MainActor
final class MemoryTokenStore: SteamTokenStore {
    private var tokens: SteamTokens?

    func save(_ tokens: SteamTokens) throws {
        self.tokens = tokens
    }

    func load() throws -> SteamTokens? {
        tokens
    }

    func delete() throws {
        tokens = nil
    }
}
