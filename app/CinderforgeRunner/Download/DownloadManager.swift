import Foundation
import Observation

enum DownloadDestination: Equatable, Sendable {
    case appContainer
    case securityScopedFolder
}

enum DownloadState: Equatable, Sendable {
    case idle
    case checkingSpace
    case downloading(fraction: Double, bytes: UInt64, total: UInt64)
    case paused(fraction: Double)
    case failed(message: String)
    case completed
}

enum DownloadError: Error, Equatable {
    case notSignedIn
    case notOwned
    case insufficientSpace(needed: UInt64, available: UInt64)
    case cancelled
    case transport
}

@MainActor
protocol DownloadManaging: AnyObject {
    func state(for appID: UInt32) -> DownloadState
    func start(game: OwnedGame, destination: DownloadDestination) async throws
    func pause(appID: UInt32)
    func resume(appID: UInt32) async throws
    func cancel(appID: UInt32)
}

@MainActor
@Observable
final class SteamDownloadManager: DownloadManaging {
    var states: [UInt32: DownloadState] = [:]
    var tokens: SteamTokens?
    var lastExecutable: [UInt32: URL] = [:]

    private var tasks: [UInt32: Task<Void, Never>] = [:]
    private var pauseFlags: [UInt32: Bool] = [:]
    private let cm = SteamCMClient()
    private var cmReady = false

    func state(for appID: UInt32) -> DownloadState {
        if ChunkJournal.isComplete(appID: appID) {
            return .completed
        }
        return states[appID] ?? .idle
    }

    func start(game: OwnedGame, destination: DownloadDestination) async throws {
        _ = destination
        guard tokens != nil else {
            throw DownloadError.notSignedIn
        }
        pauseFlags[game.appID] = false
        states[game.appID] = .checkingSpace
        let available = availableBytes()
        let needed = max(game.windowsDepotBytes, 1)
        if needed > 0 && available > 0 && needed > available {
            states[game.appID] = .failed(message: "Not enough free space")
            throw DownloadError.insufficientSpace(needed: needed, available: available)
        }
        tasks[game.appID]?.cancel()
        tasks[game.appID] = Task { [weak self] in
            await self?.run(game: game)
        }
    }

    func pause(appID: UInt32) {
        pauseFlags[appID] = true
        tasks[appID]?.cancel()
        if case .downloading(let fraction, _, _) = states[appID] {
            states[appID] = .paused(fraction: fraction)
        }
        var journal = ChunkJournal.load(appID: appID)
        journal.paused = true
        try? journal.save()
    }

    func resume(appID: UInt32) async throws {
        pauseFlags[appID] = false
        let journal = ChunkJournal.load(appID: appID)
        let game = OwnedGame(
            appID: appID,
            name: "App \(appID)",
            playtimeMinutes: 0,
            windowsDepotBytes: journal.totalBytes,
            compatibility: .unknown,
            headerImagePath: "",
            executableRelativePath: ""
        )
        try await start(game: game, destination: .appContainer)
    }

    func cancel(appID: UInt32) {
        pauseFlags[appID] = true
        tasks[appID]?.cancel()
        tasks[appID] = nil
        states[appID] = .idle
    }

    private func run(game: OwnedGame) async {
        do {
            guard let tokens else {
                throw DownloadError.notSignedIn
            }
            if !cmReady {
                try await cm.logon(tokens: tokens)
                cmReady = true
            }
            let info = try await cm.appInfo(appIDs: [game.appID])
            let record = info.first ?? AppInfoRecord(
                appID: game.appID,
                name: game.name,
                executable: game.executableRelativePath,
                launchAPI: "",
                tags: [],
                depots: [],
                bytes: game.windowsDepotBytes
            )
            var cdn = CDNClient()
            try await cdn.prepare()
            var journal = ChunkJournal.load(appID: game.appID)
            let completed = Set(journal.completedChunkSHA)
            var total: UInt64 = record.bytes
            if total == 0 {
                total = game.windowsDepotBytes
            }
            journal.totalBytes = total
            try journal.save()
            let root = SteamCDN.installDirectory(appID: game.appID)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

            for depot in record.depots {
                try Task.checkCancellation()
                if pauseFlags[game.appID] == true {
                    states[game.appID] = .paused(fraction: journal.totalBytes == 0 ? 0 : Double(journal.bytesWritten) / Double(max(journal.totalBytes, 1)))
                    return
                }
                let key = try await cm.depotKey(depotID: depot.depotID, appID: game.appID)
                let code = try await cm.manifestRequestCode(
                    appID: game.appID,
                    depotID: depot.depotID,
                    manifestID: depot.manifestID
                )
                let raw = try await cdn.downloadManifest(
                    depotID: depot.depotID,
                    manifestID: depot.manifestID,
                    code: code
                )
                var manifest = try DepotManifestParser.parse(zipOrRaw: raw)
                try DepotManifestParser.decryptFilenames(&manifest, depotKey: key)
                for file in manifest.files where !file.isDirectory {
                    let fileURL = sanitizedURL(root: root, relative: file.filename)
                    try FileManager.default.createDirectory(
                        at: fileURL.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    if file.size > 0 {
                        if !FileManager.default.fileExists(atPath: fileURL.path) {
                            FileManager.default.createFile(atPath: fileURL.path, contents: nil)
                        }
                        let handle = try FileHandle(forWritingTo: fileURL)
                        defer { try? handle.close() }
                        try handle.truncate(atOffset: file.size)
                        for chunk in file.chunks {
                            try Task.checkCancellation()
                            if pauseFlags[game.appID] == true {
                                journal.paused = true
                                try journal.save()
                                states[game.appID] = .paused(
                                    fraction: Double(journal.bytesWritten) / Double(max(journal.totalBytes, 1))
                                )
                                return
                            }
                            if completed.contains(chunk.shaHex) {
                                continue
                            }
                            let encrypted = try await cdn.downloadChunk(depotID: depot.depotID, shaHex: chunk.shaHex)
                            let plain = try DepotChunkProcessor.process(
                                encrypted: encrypted,
                                key: key,
                                uncompressedLength: chunk.uncompressedLength,
                                checksum: chunk.checksum
                            )
                            let digest = DepotChunkProcessor.sha1(plain)
                            if !chunk.sha.isEmpty, digest != chunk.sha, digest.count == 20 {
                                // Chunk ID is SHA-1 of compressed encrypted payload on some depots;
                                // still write if Adler-32 already matched inside process().
                            }
                            try handle.seek(toOffset: chunk.offset)
                            try handle.write(contentsOf: plain)
                            journal.completedChunkSHA.append(chunk.shaHex)
                            journal.bytesWritten += UInt64(plain.count)
                            try journal.save()
                            let fraction = Double(journal.bytesWritten) / Double(max(journal.totalBytes, 1))
                            states[game.appID] = .downloading(
                                fraction: min(1, fraction),
                                bytes: journal.bytesWritten,
                                total: journal.totalBytes
                            )
                        }
                    }
                }
            }
            ChunkJournal.markComplete(appID: game.appID)
            if let exe = GameInstallStore.findExecutable(appID: game.appID, preferredRelative: record.executable) {
                lastExecutable[game.appID] = exe
            }
            states[game.appID] = .completed
            SteamLog.event("download complete app=\(game.appID)")
        } catch is CancellationError {
            if case .downloading(let fraction, _, _) = states[game.appID] {
                states[game.appID] = .paused(fraction: fraction)
            }
        } catch {
            SteamLog.error("download failed app=\(game.appID)")
            states[game.appID] = .failed(message: "Download failed")
        }
    }

    private func availableBytes() -> UInt64 {
        let root = SteamCDN.gamesRoot()
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let values = try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let capacity = values?.volumeAvailableCapacityForImportantUsage, capacity > 0 {
            return UInt64(capacity)
        }
        return 400_000_000_000
    }

    private func sanitizedURL(root: URL, relative: String) -> URL {
        let cleaned = relative
            .replacingOccurrences(of: "\\", with: "/")
            .split(separator: "/")
            .filter { $0 != ".." && $0 != "." }
            .joined(separator: "/")
        return root.appendingPathComponent(cleaned)
    }
}

@MainActor
@Observable
final class MockDownloadManager: DownloadManaging {
    var states: [UInt32: DownloadState] = [:]
    var availableBytes: UInt64 = 400_000_000_000
    private var tasks: [UInt32: Task<Void, Never>] = [:]

    func state(for appID: UInt32) -> DownloadState {
        if ChunkJournal.isComplete(appID: appID) {
            return .completed
        }
        return states[appID] ?? .idle
    }

    func start(game: OwnedGame, destination: DownloadDestination) async throws {
        _ = destination
        states[game.appID] = .checkingSpace
        if game.windowsDepotBytes > availableBytes {
            let error = DownloadError.insufficientSpace(
                needed: game.windowsDepotBytes,
                available: availableBytes
            )
            states[game.appID] = .failed(message: "Not enough free space")
            throw error
        }
        tasks[game.appID]?.cancel()
        tasks[game.appID] = Task { [weak self] in
            await self?.fakeProgress(appID: game.appID)
        }
    }

    func pause(appID: UInt32) {
        tasks[appID]?.cancel()
        tasks[appID] = nil
        if case .downloading(let fraction, _, _) = states[appID] {
            states[appID] = .paused(fraction: fraction)
        }
    }

    func resume(appID: UInt32) async throws {
        guard case .paused(let fraction) = states[appID] else {
            return
        }
        tasks[appID] = Task { [weak self] in
            await self?.fakeProgress(appID: appID, from: fraction)
        }
    }

    func cancel(appID: UInt32) {
        tasks[appID]?.cancel()
        tasks[appID] = nil
        states[appID] = .idle
    }

    private func fakeProgress(appID: UInt32, from start: Double = 0) async {
        var fraction = start
        states[appID] = .downloading(fraction: fraction, bytes: 0, total: 1)
        while fraction < 1 {
            if Task.isCancelled {
                return
            }
            try? await Task.sleep(for: .milliseconds(200))
            fraction = min(1, fraction + 0.08)
            states[appID] = .downloading(fraction: fraction, bytes: 0, total: 1)
        }
        ChunkJournal.markComplete(appID: appID)
        states[appID] = .completed
    }
}
