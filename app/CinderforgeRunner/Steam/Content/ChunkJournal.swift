import Foundation

struct ChunkJournal: Codable, Equatable, Sendable {
    var appID: UInt32
    var completedChunkSHA: [String]
    var bytesWritten: UInt64
    var totalBytes: UInt64
    var paused: Bool

    static func url(appID: UInt32) -> URL {
        SteamCDN.installDirectory(appID: appID).appendingPathComponent(".cinderforge-journal.json")
    }

    static func load(appID: UInt32) -> ChunkJournal {
        let path = url(appID: appID)
        guard let data = try? Data(contentsOf: path),
              let decoded = try? JSONDecoder().decode(ChunkJournal.self, from: data) else {
            return ChunkJournal(appID: appID, completedChunkSHA: [], bytesWritten: 0, totalBytes: 0, paused: false)
        }
        return decoded
    }

    func save() throws {
        let directory = SteamCDN.installDirectory(appID: appID)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(self)
        try data.write(to: ChunkJournal.url(appID: appID), options: .atomic)
    }

    static func markComplete(appID: UInt32) {
        let marker = SteamCDN.installDirectory(appID: appID).appendingPathComponent(".cinderforge-complete")
        try? Data().write(to: marker)
    }

    static func isComplete(appID: UInt32) -> Bool {
        FileManager.default.fileExists(atPath: SteamCDN.installDirectory(appID: appID).appendingPathComponent(".cinderforge-complete").path)
    }
}

enum GameInstallStore {
    static func isInstalled(appID: UInt32) -> Bool {
        ChunkJournal.isComplete(appID: appID)
    }

    static func findExecutable(appID: UInt32, preferredRelative: String) -> URL? {
        let root = SteamCDN.installDirectory(appID: appID)
        if !preferredRelative.isEmpty {
            let candidate = root.appendingPathComponent(preferredRelative)
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else {
            return nil
        }
        var fallback: URL?
        while let url = enumerator.nextObject() as? URL {
            guard url.pathExtension.lowercased() == "exe" else {
                continue
            }
            let name = url.lastPathComponent.lowercased()
            if name.contains("unins") || name.contains("redist") || name.contains("setup") {
                continue
            }
            if fallback == nil {
                fallback = url
            }
            if name.contains("game") || name.contains("start") || name.contains("bin") {
                return url
            }
        }
        return fallback
    }
}
