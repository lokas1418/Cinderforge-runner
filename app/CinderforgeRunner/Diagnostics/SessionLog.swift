import Foundation

/// Per-session text logs. Never write tokens, passwords, or Guard codes.
enum SessionLog {
    static let wineDefault = "+timestamp,err+all,fixme-all,warn-all"

    static func directory() -> URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("Logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func sessionDirectory(id: String) -> URL {
        let dir = directory().appendingPathComponent(id, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func append(sessionID: String, file: String, line: String) {
        let url = sessionDirectory(id: sessionID).appendingPathComponent(file)
        let stamped = "\(ISO8601DateFormatter().string(from: Date())) \(sanitize(line))\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(stamped.utf8))
        } else {
            try? Data(stamped.utf8).write(to: url, options: .atomic)
        }
    }

    static func wineEnvironment() -> [String: String] {
        [
            "WINEDEBUG": wineDefault,
            "WINEPREFIX": "Documents/WinePrefix",
            "DXMT_LOG_PATH": "Caches/Logs/current/dxmt.log",
            "FEX_OUTPUTLOG": "Caches/Logs/current/fex.log",
            "METAL_DEVICE_WRAPPER_TYPE": "0",
        ]
    }

    static func sanitize(_ line: String) -> String {
        var text = line
        let forbidden = ["password", "refresh_token", "access_token", "guard", "steamid"]
        let lower = text.lowercased()
        for key in forbidden where lower.contains(key) {
            text = "<redacted>"
            break
        }
        return text
    }
}
