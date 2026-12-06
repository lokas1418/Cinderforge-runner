import Foundation
import UIKit

enum DebugBundleExporter {
    struct Manifest: Codable {
        var createdAt: Date
        var sessionID: String
        var appVersion: String
        var systemVersion: String
        var model: String
        var thermal: String
        var availableMemoryBytes: UInt64
        var gpuFamily: String
        var gpuName: String
        var shaderCacheDirectory: String
        var jitStatus: String
        var lastAppID: UInt32?
        var lastBackend: String?
        var wineDebug: String
        var previousSessionCrashed: Bool
        var note: String
    }

    static func buildZip(
        sessionID: String,
        jitStatus: String,
        metal: MetalCapabilities,
        lastAppID: UInt32?,
        lastBackend: String?,
        previousCrashed: Bool,
        samplesURL: URL?
    ) throws -> URL {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("cinderforge-debug-\(sessionID)", isDirectory: true)
        try? FileManager.default.removeItem(at: temp)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)

        let manifest = Manifest(
            createdAt: Date(),
            sessionID: sessionID,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0",
            systemVersion: UIDevice.current.systemVersion,
            model: machineIdentifier(),
            thermal: PerformanceRecorder.thermalLabel(ProcessInfo.processInfo.thermalState),
            availableMemoryBytes: cf_available_memory(),
            gpuFamily: metal.gpuFamily,
            gpuName: metal.deviceName,
            shaderCacheDirectory: metal.shaderCacheDirectory,
            jitStatus: jitStatus,
            lastAppID: lastAppID,
            lastBackend: lastBackend,
            wineDebug: SessionLog.wineDefault,
            previousSessionCrashed: previousCrashed,
            note: "No Steam tokens, passwords, or account names are included."
        )
        let manifestData = try JSONEncoder().encode(manifest)
        try manifestData.write(to: temp.appendingPathComponent("device.json"))

        let logs = SessionLog.sessionDirectory(id: sessionID)
        if FileManager.default.fileExists(atPath: logs.path) {
            try? FileManager.default.copyItem(at: logs, to: temp.appendingPathComponent("logs"))
        }
        let metric = SessionLog.directory().appendingPathComponent("metrickit")
        if FileManager.default.fileExists(atPath: metric.path) {
            try? FileManager.default.copyItem(at: metric, to: temp.appendingPathComponent("metrickit"))
        }
        if let samplesURL, FileManager.default.fileExists(atPath: samplesURL.path) {
            try? FileManager.default.copyItem(
                at: samplesURL,
                to: temp.appendingPathComponent("performance.json")
            )
        }
        if let marker = try? Data(contentsOf: LastSessionMarker.url()) {
            try marker.write(to: temp.appendingPathComponent("last-session.json"))
        }

        let zipURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("cinderforge-debug-\(sessionID).zip")
        try? FileManager.default.removeItem(at: zipURL)
        try zipFolder(temp, to: zipURL)
        return zipURL
    }

    private static func machineIdentifier() -> String {
        var info = utsname()
        uname(&info)
        return withUnsafePointer(to: &info.machine) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
    }

    private static func zipFolder(_ folder: URL, to zipURL: URL) throws {
        var error: NSError?
        var coordinatorError: NSError?
        NSFileCoordinator().coordinate(
            readingItemAt: folder,
            options: .forUploading,
            error: &error
        ) { zipish in
            do {
                try FileManager.default.copyItem(at: zipish, to: zipURL)
            } catch let caught as NSError {
                coordinatorError = caught
            }
        }
        if let error {
            throw error
        }
        if let coordinatorError {
            throw coordinatorError
        }
        if !FileManager.default.fileExists(atPath: zipURL.path) {
            throw CocoaError(.fileWriteUnknown)
        }
    }
}
