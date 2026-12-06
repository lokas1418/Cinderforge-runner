import Foundation
import MetricKit

/// Receives MetricKit crash / hang payloads and writes them next to session logs.
final class MetricKitSubscriber: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = MetricKitSubscriber()

    func start() {
        MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        let dir = SessionLog.directory().appendingPathComponent("metrickit", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for payload in payloads {
            let name = "metric-\(Int(Date().timeIntervalSince1970)).json"
            try? payload.jsonRepresentation().write(to: dir.appendingPathComponent(name))
        }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let dir = SessionLog.directory().appendingPathComponent("metrickit", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for payload in payloads {
            let name = "diagnostic-\(Int(Date().timeIntervalSince1970)).json"
            try? payload.jsonRepresentation().write(to: dir.appendingPathComponent(name))
        }
    }
}
