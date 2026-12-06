import Foundation

/// Authentication surface for the SwiftUI login screen.
///
/// Production implementation talks to Valve's public IAuthenticationService
/// over HTTPS (RSA password, Steam Guard, QR). Refresh tokens live only in
/// the Keychain. The CM WebSocket session is a separate client used after
/// tokens exist.
@MainActor
protocol SteamAuthService: AnyObject {
    var phase: SteamAuthPhase { get }
    var tokens: SteamTokens? { get }
    func signIn(accountName: String, password: String) async throws
    func submitGuardCode(_ code: String, kind: SteamGuardKind) async throws
    func startQRLogin() async throws -> SteamQRChallenge
    func pollQRLogin() async throws
    func cancel()
    func signOut()
}

@MainActor
protocol SteamTokenStore: AnyObject {
    func save(_ tokens: SteamTokens) throws
    func load() throws -> SteamTokens?
    func delete() throws
}
