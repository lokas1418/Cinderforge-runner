import Foundation
import os.log

/// Steam logs must never include passwords, Guard codes, or tokens.
enum SteamLog {
    private static let logger = Logger(subsystem: "com.cinderforge.runner", category: "steam")

    static func event(_ message: String) {
        logger.info("\(message, privacy: .public)")
    }

    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
    }

    static func redact(_ value: String) -> String {
        guard value.count > 8 else {
            return "<redacted>"
        }
        return "<redacted len=\(value.count)>"
    }
}
