import Foundation

/// WebSocket transport to a Steam CM. TLS replaces ChannelEncrypt.
/// Each binary frame is one complete Steam3 message. Subprotocol must be `steamdataport`.
actor SteamCMConnection {
    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private var handler: (@Sendable (Data) -> Void)?

    func connect(session: URLSession) async throws {
        disconnect()
        let servers = try await CMServerDirectory.load(session: session)
        var lastError: Error = SteamProtocolError.noServers
        for server in servers.prefix(5) {
            do {
                try await open(server.url, session: session)
                SteamLog.event("CM websocket connected")
                return
            } catch {
                lastError = error
                SteamLog.event("CM websocket failed one endpoint")
            }
        }
        throw lastError
    }

    func send(_ data: Data) async throws {
        guard let task, task.state == .running else {
            throw SteamProtocolError.disconnected
        }
        try await task.send(.data(data))
    }

    func setHandler(_ handler: @escaping @Sendable (Data) -> Void) {
        self.handler = handler
    }

    func disconnect() {
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        session?.invalidateAndCancel()
        session = nil
    }

    private func open(_ url: URL, session parent: URLSession) async throws {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        let session = URLSession(configuration: config)
        self.session = session
        let task = session.webSocketTask(with: url, protocols: ["steamdataport"])
        self.task = task
        task.resume()
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            task.sendPing { error in
                if let error {
                    cont.resume(throwing: error)
                } else {
                    cont.resume()
                }
            }
        }
        scheduleReceive(task)
    }

    private func scheduleReceive(_ task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            Task { await self?.received(result, from: task) }
        }
    }

    private func received(_ result: Result<URLSessionWebSocketTask.Message, Error>, from task: URLSessionWebSocketTask) {
        guard self.task === task else {
            return
        }
        switch result {
        case .success(let message):
            switch message {
            case .data(let data):
                handler?(data)
            case .string:
                break
            @unknown default:
                break
            }
            scheduleReceive(task)
        case .failure:
            disconnect()
        }
    }
}
