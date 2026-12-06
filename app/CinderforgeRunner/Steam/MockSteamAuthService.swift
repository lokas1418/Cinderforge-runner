import Foundation
import Observation

/// Preview-only fake. Never used by the running app. Guard code `12345` succeeds.
@MainActor
@Observable
final class MockSteamAuthService: SteamAuthService {
    private(set) var phase: SteamAuthPhase = .signedOut
    private(set) var tokens: SteamTokens?
    private let store: SteamTokenStore
    private var pendingAccount: String = ""
    private var qrPolls: Int = 0

    init(store: SteamTokenStore = MemoryTokenStore()) {
        self.store = store
        if let existing = try? store.load() {
            tokens = existing
            phase = .signedIn(accountName: existing.accountName)
        }
    }

    func signIn(accountName: String, password: String) async throws {
        let name = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !password.isEmpty else {
            phase = .failed(message: "Account name and password are required.")
            throw SteamAuthError.invalidCredentials
        }
        pendingAccount = name
        phase = .signingIn
        try await Task.sleep(for: .milliseconds(200))
        phase = .awaitingGuard(kind: .mobileAuthenticator)
        throw SteamAuthError.guardRequired(.mobileAuthenticator)
    }

    func submitGuardCode(_ code: String, kind: SteamGuardKind) async throws {
        _ = kind
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed == "12345" else {
            phase = .failed(message: "Steam Guard code was rejected (preview mock).")
            throw SteamAuthError.guardRejected
        }
        let saved = SteamTokens(
            accountName: pendingAccount.isEmpty ? "preview" : pendingAccount,
            refreshToken: "preview-refresh",
            accessToken: "preview-access",
            steamID: 76_561_197_960_265_728
        )
        try store.save(saved)
        tokens = saved
        phase = .signedIn(accountName: saved.accountName)
    }

    func startQRLogin() async throws -> SteamQRChallenge {
        qrPolls = 0
        let challenge = SteamQRChallenge(
            challengeURL: "https://s.team/q/preview-cinderforge-login",
            clientID: "preview-client",
            requestID: Data("preview".utf8),
            interval: 1
        )
        phase = .awaitingQR(challengeURL: challenge.challengeURL)
        return challenge
    }

    func pollQRLogin() async throws {
        qrPolls += 1
        try await Task.sleep(for: .milliseconds(300))
        if qrPolls < 2 {
            return
        }
        let saved = SteamTokens(
            accountName: "preview",
            refreshToken: "preview-refresh",
            accessToken: "preview-access",
            steamID: 76_561_197_960_265_728
        )
        try store.save(saved)
        tokens = saved
        phase = .signedIn(accountName: saved.accountName)
    }

    func cancel() {
        if case .signedIn = phase {
            return
        }
        phase = .signedOut
        pendingAccount = ""
        qrPolls = 0
    }

    func signOut() {
        try? store.delete()
        tokens = nil
        pendingAccount = ""
        qrPolls = 0
        phase = .signedOut
    }
}
