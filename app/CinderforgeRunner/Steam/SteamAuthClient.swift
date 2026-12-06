import Foundation
import Observation

/// Real IAuthenticationService client (credentials + Guard + QR).
@MainActor
@Observable
final class SteamAuthClient: SteamAuthService {
    private(set) var phase: SteamAuthPhase = .signedOut
    private(set) var tokens: SteamTokens?

    private let store: SteamTokenStore
    private let session: URLSession
    private let apiRoot: URL

    private var pendingAccount = ""
    private var pendingClientID: String = ""
    private var pendingSteamID: UInt64 = 0
    private var pendingRequestID = Data()
    private var qrInterval: TimeInterval = 5
    private var pollTask: Task<Void, Never>?

    init(
        store: SteamTokenStore,
        session: URLSession = SteamHTTP.session(),
        apiRoot: URL = URL(string: "https://api.steampowered.com")!
    ) {
        self.store = store
        self.session = session
        self.apiRoot = apiRoot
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
        do {
            let rsa = try await passwordRSAKey(accountName: name)
            let encrypted = try SteamRSA.encryptPassword(
                password,
                modulusHex: rsa.modulus,
                exponentHex: rsa.exponent
            )
            let began = try await beginCredentials(
                accountName: name,
                encryptedPassword: encrypted,
                timestamp: rsa.timestamp
            )
            pendingClientID = began.clientID
            pendingSteamID = began.steamID
            pendingRequestID = began.requestID
            qrInterval = began.interval
            if let confirmation = began.guardKind {
                phase = .awaitingGuard(kind: confirmation)
                throw SteamAuthError.guardRequired(confirmation)
            }
            try await pollUntilTokens()
        } catch let error as SteamAuthError {
            if case .guardRequired = error {
                throw error
            }
            phase = .failed(message: Self.publicMessage(error))
            throw error
        } catch {
            phase = .failed(message: "Steam sign-in failed.")
            SteamLog.error("credential begin failed")
            throw SteamAuthError.network
        }
    }

    func submitGuardCode(_ code: String, kind: SteamGuardKind) async throws {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw SteamAuthError.guardRejected
        }
        do {
            try await updateGuard(code: trimmed, kind: kind)
            try await pollUntilTokens()
        } catch let error as SteamAuthError {
            phase = .failed(message: Self.publicMessage(error))
            throw error
        }
    }

    func startQRLogin() async throws -> SteamQRChallenge {
        phase = .signingIn
        do {
            let began = try await beginQR()
            pendingClientID = began.clientID
            pendingRequestID = began.requestID
            qrInterval = began.interval
            pendingAccount = ""
            pendingSteamID = 0
            phase = .awaitingQR(challengeURL: began.challengeURL)
            let challenge = SteamQRChallenge(
                challengeURL: began.challengeURL,
                clientID: began.clientID,
                requestID: began.requestID,
                interval: began.interval
            )
            startQRPolling()
            return challenge
        } catch {
            phase = .failed(message: "Could not start QR login.")
            throw SteamAuthError.network
        }
    }

    func pollQRLogin() async throws {
        try await pollUntilTokens()
    }

    func cancel() {
        pollTask?.cancel()
        pollTask = nil
        if case .signedIn = phase {
            return
        }
        phase = .signedOut
        clearPending()
    }

    func signOut() {
        pollTask?.cancel()
        pollTask = nil
        try? store.delete()
        tokens = nil
        clearPending()
        phase = .signedOut
    }

    private func startQRPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            guard let self else {
                return
            }
            while !Task.isCancelled {
                do {
                    try await self.pollUntilTokens(once: true)
                    if case .signedIn = self.phase {
                        return
                    }
                } catch {
                    if Task.isCancelled {
                        return
                    }
                }
                let delay = max(self.qrInterval, 2)
                try? await Task.sleep(for: .seconds(delay))
            }
        }
    }

    private func pollUntilTokens(once: Bool = false) async throws {
        let deadline = Date().addingTimeInterval(once ? 2 : 90)
        while Date() < deadline {
            try Task.checkCancellation()
            let status = try await pollStatus()
            if let tokens = status {
                try store.save(tokens)
                self.tokens = tokens
                phase = .signedIn(accountName: tokens.accountName)
                pollTask?.cancel()
                return
            }
            if once {
                return
            }
            try await Task.sleep(for: .seconds(max(qrInterval, 1)))
        }
        throw SteamAuthError.qrExpired
    }

    private struct RSAKey {
        var modulus: String
        var exponent: String
        var timestamp: String
    }

    private struct BeginResult {
        var clientID: String
        var requestID: Data
        var steamID: UInt64
        var interval: TimeInterval
        var guardKind: SteamGuardKind?
        var challengeURL: String = ""
    }

    private func passwordRSAKey(accountName: String) async throws -> RSAKey {
        var components = URLComponents(
            url: apiRoot.appending(path: "/IAuthenticationService/GetPasswordRSAPublicKey/v1/"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [URLQueryItem(name: "account_name", value: accountName)]
        guard let url = components?.url else {
            throw SteamAuthError.network
        }
        let json = try await getJSON(url)
        let response = json["response"] as? [String: Any] ?? json
        guard let modulus = response["publickey_mod"] as? String,
              let exponent = response["publickey_exp"] as? String,
              let timestamp = response["timestamp"] as? String else {
            throw SteamAuthError.rsa
        }
        return RSAKey(modulus: modulus, exponent: exponent, timestamp: timestamp)
    }

    private func beginCredentials(
        accountName: String,
        encryptedPassword: String,
        timestamp: String
    ) async throws -> BeginResult {
        let body: [String: String] = [
            "account_name": accountName,
            "encrypted_password": encryptedPassword,
            "encryption_timestamp": timestamp,
            "remember_login": "true",
            "persistence": "1",
            "website_id": "Client",
            "device_friendly_name": "Cinderforge",
            "platform_type": "1",
        ]
        let json = try await postForm(
            path: "/IAuthenticationService/BeginAuthSessionViaCredentials/v1/",
            fields: body
        )
        return try parseBegin(json)
    }

    private func beginQR() async throws -> BeginResult {
        let json = try await postForm(
            path: "/IAuthenticationService/BeginAuthSessionViaQR/v1/",
            fields: [
                "device_friendly_name": "Cinderforge",
                "platform_type": "1",
                "website_id": "Client",
            ]
        )
        return try parseBegin(json)
    }

    private func updateGuard(code: String, kind: SteamGuardKind) async throws {
        let codeType = kind == .email ? "2" : "3"
        let json = try await postForm(
            path: "/IAuthenticationService/UpdateAuthSessionWithSteamGuardCode/v1/",
            fields: [
                "client_id": pendingClientID,
                "steamid": String(pendingSteamID),
                "code": code,
                "code_type": codeType,
            ]
        )
        let response = json["response"] as? [String: Any] ?? json
        if let eresult = intValue(response["eresult"]), eresult > 1 {
            throw SteamAuthError.guardRejected
        }
    }

    private func pollStatus() async throws -> SteamTokens? {
        let requestB64 = pendingRequestID.base64EncodedString()
        let json = try await postForm(
            path: "/IAuthenticationService/PollAuthSessionStatus/v1/",
            fields: [
                "client_id": pendingClientID,
                "request_id": requestB64,
            ]
        )
        let response = json["response"] as? [String: Any] ?? json
        if let next = stringValue(response["new_client_id"]) {
            pendingClientID = next
        }
        if let url = stringValue(response["new_challenge_url"]), case .awaitingQR = phase {
            phase = .awaitingQR(challengeURL: url)
        }
        guard let refresh = stringValue(response["refresh_token"]), !refresh.isEmpty else {
            return nil
        }
        let access = stringValue(response["access_token"]) ?? ""
        let account = stringValue(response["account_name"]) ?? pendingAccount
        let steamID = pendingSteamID != 0
            ? pendingSteamID
            : (SteamJWT.steamID(from: refresh) ?? 0)
        guard !account.isEmpty, steamID != 0 else {
            throw SteamAuthError.server("Missing account from poll")
        }
        return SteamTokens(
            accountName: account,
            refreshToken: refresh,
            accessToken: access,
            steamID: steamID
        )
    }

    private func parseBegin(_ json: [String: Any]) throws -> BeginResult {
        let response = json["response"] as? [String: Any] ?? json
        let clientID = stringValue(response["client_id"]) ?? ""
        let steamID = uint64Value(response["steamid"])
        let interval = TimeInterval(doubleValue(response["interval"]) ?? 5)
        let requestID = dataValue(response["request_id"]) ?? Data()
        let challenge = stringValue(response["challenge_url"]) ?? ""
        var guardKind: SteamGuardKind?
        if let confirmations = response["allowed_confirmations"] as? [[String: Any]] {
            for item in confirmations {
                let type = intValue(item["confirmation_type"]) ?? intValue(item["confirmationtype"]) ?? 0
                switch type {
                case 2:
                    guardKind = .email
                case 3:
                    guardKind = .mobileAuthenticator
                default:
                    break
                }
            }
        }
        if clientID.isEmpty {
            throw SteamAuthError.server("BeginAuthSession returned no client_id")
        }
        return BeginResult(
            clientID: clientID,
            requestID: requestID,
            steamID: steamID,
            interval: interval,
            guardKind: guardKind,
            challengeURL: challenge
        )
    }

    private func getJSON(_ url: URL) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        return try await sendJSON(request)
    }

    private func postForm(path: String, fields: [String: String]) async throws -> [String: Any] {
        let url = apiRoot.appending(path: path)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formBody(fields)
        return try await sendJSON(request)
    }

    private func sendJSON(_ request: URLRequest) async throws -> [String: Any] {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SteamAuthError.network
        }
        let object = try JSONSerialization.jsonObject(with: data)
        guard let json = object as? [String: Any] else {
            throw SteamAuthError.network
        }
        return json
    }

    private func formBody(_ fields: [String: String]) -> Data {
        let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+="))
        let pairs = fields.map { key, value in
            let encodedKey = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let encodedValue = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(encodedKey)=\(encodedValue)"
        }
        return Data(pairs.joined(separator: "&").utf8)
    }

    private func clearPending() {
        pendingAccount = ""
        pendingClientID = ""
        pendingSteamID = 0
        pendingRequestID = Data()
    }

    private static func publicMessage(_ error: SteamAuthError) -> String {
        switch error {
        case .invalidCredentials:
            return "Account name or password was rejected."
        case .guardRequired:
            return "Steam Guard code required."
        case .guardRejected:
            return "Steam Guard code was rejected."
        case .qrExpired:
            return "QR login expired. Start again."
        case .network:
            return "Could not reach Steam."
        case .keychain:
            return "Could not store the refresh token."
        case .cancelled:
            return "Cancelled."
        case .rsa:
            return "Could not encrypt the password."
        case .server(let message):
            return message
        }
    }
}

func stringValue(_ value: Any?) -> String? {
    if let value = value as? String {
        return value
    }
    if let value = value as? NSNumber {
        return value.stringValue
    }
    return nil
}

func intValue(_ value: Any?) -> Int? {
    if let value = value as? Int {
        return value
    }
    if let value = value as? NSNumber {
        return value.intValue
    }
    if let value = value as? String {
        return Int(value)
    }
    return nil
}

func uint64Value(_ value: Any?) -> UInt64 {
    if let value = value as? UInt64 {
        return value
    }
    if let value = value as? NSNumber {
        return value.uint64Value
    }
    if let value = value as? String, let parsed = UInt64(value) {
        return parsed
    }
    return 0
}

func doubleValue(_ value: Any?) -> Double? {
    if let value = value as? Double {
        return value
    }
    if let value = value as? NSNumber {
        return value.doubleValue
    }
    if let value = value as? String {
        return Double(value)
    }
    return nil
}

func dataValue(_ value: Any?) -> Data? {
    if let value = value as? Data {
        return value
    }
    if let value = value as? String, let data = Data(base64Encoded: value) {
        return data
    }
    return nil
}
