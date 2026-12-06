import Foundation

struct LastSessionMarker: Codable, Equatable, Sendable {
    var sessionID: String
    var startedAt: Date
    var endedCleanly: Bool
    var lastAppID: UInt32?
    var lastBackend: String?
    var jitStatus: String

    static func url() -> URL {
        let app = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        return app.appendingPathComponent("last-session.json")
    }

    static func load() -> LastSessionMarker? {
        guard let data = try? Data(contentsOf: url()) else {
            return nil
        }
        return try? JSONDecoder().decode(LastSessionMarker.self, from: data)
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            try? data.write(to: LastSessionMarker.url(), options: .atomic)
        }
    }

    static func begin(jitStatus: String) -> (marker: LastSessionMarker, previousCrashed: Bool) {
        let previous = load()
        let crashed = previous.map { !$0.endedCleanly } ?? false
        let marker = LastSessionMarker(
            sessionID: ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-"),
            startedAt: Date(),
            endedCleanly: false,
            lastAppID: previous?.lastAppID,
            lastBackend: previous?.lastBackend,
            jitStatus: jitStatus
        )
        marker.save()
        return (marker, crashed)
    }

    mutating func markClean() {
        endedCleanly = true
        save()
    }
}
