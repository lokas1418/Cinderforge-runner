import Foundation

actor SteamCMClient {
    private let connection = SteamCMConnection()
    private let http = SteamHTTP.session()
    private var steamID: UInt64 = 0
    private var sessionID: Int32 = 0
    private var cellID: UInt32 = 0
    private var nextJob: UInt64 = 1
    private var jobs: [UInt64: CheckedContinuation<SteamMessageCodec.Incoming, Error>] = [:]
    private var logonWait: CheckedContinuation<SteamEResult, Error>?
    private var licenseWait: CheckedContinuation<[UInt32], Error>?
    private var picsWait: CheckedContinuation<[PICSAppBuffer], Error>?
    private var heartbeatTask: Task<Void, Never>?

    func logon(tokens: SteamTokens) async throws {
        try await connection.connect(session: http)
        await connection.setHandler { [weak self] data in
            Task {
                do {
                    try await self?.handle(data)
                } catch {
                    SteamLog.error("CM handler failed")
                }
            }
        }
        steamID = tokens.steamID
        try await connection.send(SteamMessageCodec.clientHello())
        let result: SteamEResult = try await sendAndWait(
            payload: SteamMessageCodec.clientLogon(
                refreshToken: tokens.refreshToken,
                steamID: tokens.steamID,
                accountName: tokens.accountName,
                cellID: cellID
            )
        ) { continuation in
            self.logonWait = continuation
        }
        guard result.isSuccess else {
            throw SteamProtocolError.logonFailed(result)
        }
        SteamLog.event("CM logon ok")
        startHeartbeat()
    }

    func waitForLicenses() async throws -> [UInt32] {
        if let existing = licenseWait {
            _ = existing
        }
        return try await withCheckedThrowingContinuation { cont in
            licenseWait = cont
        }
    }

    func appInfo(appIDs: [UInt32]) async throws -> [AppInfoRecord] {
        let buffers: [PICSAppBuffer] = try await sendAndWait(
            payload: SteamMessageCodec.picsProductInfo(appIDs: appIDs, accessTokens: [:])
        ) { continuation in
            self.picsWait = continuation
        }
        return buffers.map { buffer in
            var record = BinaryVDF.parseAppInfo(buffer.buffer, appID: buffer.appID)
            if record.name.isEmpty {
                record.name = "App \(buffer.appID)"
            }
            return record
        }
    }

    func depotKey(depotID: UInt32, appID: UInt32) async throws -> Data {
        let job = allocateJob()
        var header = CMsgProtoBufHeader()
        header.steamID = steamID
        header.clientSessionID = sessionID
        header.jobIDSource = job
        var writer = ProtoWire.Writer()
        writer.uint32(1, depotID)
        writer.uint32(2, appID)
        let payload = SteamMessageCodec.encode(
            eMsg: .clientGetDepotDecryptionKey,
            header: header,
            body: writer.data
        )
        let incoming: SteamMessageCodec.Incoming = try await sendAndWait(payload: payload) { continuation in
            self.jobs[job] = continuation
        }
        let parsed = SteamMessageCodec.parseDepotKey(incoming.body)
        guard parsed.result.isSuccess, parsed.key.count == 32 else {
            throw SteamProtocolError.logonFailed(parsed.result)
        }
        return parsed.key
    }

    func manifestRequestCode(appID: UInt32, depotID: UInt32, manifestID: UInt64) async throws -> UInt64 {
        let job = allocateJob()
        let body = SteamMessageCodec.manifestRequestCodeBody(
            appID: appID,
            depotID: depotID,
            manifestID: manifestID
        )
        let encoded = SteamMessageCodec.serviceMethod(
            method: .getManifestRequestCode,
            body: body,
            steamID: steamID,
            sessionID: sessionID,
            jobID: job
        )
        let incoming: SteamMessageCodec.Incoming = try await sendAndWait(payload: encoded) { continuation in
            self.jobs[job] = continuation
        }
        return SteamMessageCodec.parseManifestRequestCode(incoming.body)
    }

    func disconnect() async {
        heartbeatTask?.cancel()
        failAll(SteamProtocolError.disconnected)
        await connection.disconnect()
    }

    private func allocateJob() -> UInt64 {
        let job = nextJob
        nextJob += 1
        return job
    }

    private func handle(_ data: Data) async throws {
        let incoming = try SteamMessageCodec.decode(data)
        if incoming.eMsg == SteamEMsg.multi.rawValue {
            for inner in SteamMessageCodec.parseMulti(incoming.body) {
                try await handle(inner)
            }
            return
        }
        if incoming.header.jobIDTarget != 0,
           incoming.header.jobIDTarget != SteamProtocolConstants.anonymousJobID,
           let wait = jobs.removeValue(forKey: incoming.header.jobIDTarget) {
            wait.resume(returning: incoming)
            return
        }
        switch SteamEMsg(rawValue: incoming.eMsg) {
        case .clientLogOnResponse:
            sessionID = incoming.header.clientSessionID
            if incoming.header.steamID != 0 {
                steamID = incoming.header.steamID
            }
            let parsed = SteamMessageCodec.parseLogonResponse(incoming.body)
            cellID = parsed.cellID
            finish(&logonWait, parsed.result)
        case .clientLicenseList:
            finish(&licenseWait, SteamMessageCodec.parseLicensePackageIDs(incoming.body))
        case .clientPICSProductInfoResponse:
            finish(&picsWait, SteamMessageCodec.parsePICSApps(incoming.body))
        case .clientGetDepotDecryptionKeyResponse,
             .serviceMethodResponse,
             .serviceMethod,
             .clientHeartBeat,
             .clientHello,
             .clientLogon,
             .clientLogOff,
             .clientLoggedOff,
             .clientPICSProductInfoRequest,
             .clientPICSAccessTokenRequest,
             .clientPICSAccessTokenResponse,
             .clientGetDepotDecryptionKey,
             .multi,
             .serviceMethodCallFromClient:
            break
        case nil:
            break
        }
    }

    private func finish<T: Sendable>(_ slot: inout CheckedContinuation<T, Error>?, _ value: T) {
        guard let wait = slot else {
            return
        }
        slot = nil
        wait.resume(returning: value)
    }

    /// Arm the continuation on this actor, then send. Creating the wait
    /// Task here (actor-isolated) avoids a sending-closure data race.
    private func sendAndWait<T: Sendable>(
        payload: Data,
        arm: @escaping (CheckedContinuation<T, Error>) -> Void
    ) async throws -> T {
        let pending = Task<T, Error> {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<T, Error>) in
                arm(cont)
            }
        }
        do {
            try await connection.send(payload)
            return try await pending.value
        } catch {
            failAll(error)
            pending.cancel()
            throw error
        }
    }

    private func failAll(_ error: Error) {
        if let wait = logonWait {
            logonWait = nil
            wait.resume(throwing: error)
        }
        if let wait = licenseWait {
            licenseWait = nil
            wait.resume(throwing: error)
        }
        if let wait = picsWait {
            picsWait = nil
            wait.resume(throwing: error)
        }
        let pendingJobs = jobs
        jobs.removeAll()
        for (_, wait) in pendingJobs {
            wait.resume(throwing: error)
        }
    }

    private func startHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                try? await self?.connection.send(SteamMessageCodec.heartBeat())
            }
        }
    }
}
