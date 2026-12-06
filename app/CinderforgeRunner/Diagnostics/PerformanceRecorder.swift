import Foundation
import UIKit

struct PerformanceSample: Codable, Equatable, Sendable {
    var at: Date
    var fps: Double
    var frameTimeMs: Double
    var availableMemoryBytes: UInt64
    var thermal: String
}

/// Frame-time / FPS / memory / thermal trail for the debug bundle.
@MainActor
final class PerformanceRecorder {
    private(set) var samples: [PerformanceSample] = []
    private var lastFrame: CFTimeInterval = 0
    private var frames: Int = 0
    private var windowStart: CFTimeInterval = 0
    private let maxSamples = 600

    func recordFrame(now: CFTimeInterval = CACurrentMediaTime()) {
        if windowStart == 0 {
            windowStart = now
            lastFrame = now
            return
        }
        let dt = max(now - lastFrame, 0.0001)
        lastFrame = now
        frames += 1
        if now - windowStart < 1 {
            return
        }
        let fps = Double(frames) / (now - windowStart)
        frames = 0
        windowStart = now
        let sample = PerformanceSample(
            at: Date(),
            fps: fps,
            frameTimeMs: dt * 1000,
            availableMemoryBytes: cf_available_memory(),
            thermal: Self.thermalLabel(ProcessInfo.processInfo.thermalState)
        )
        samples.append(sample)
        if samples.count > maxSamples {
            samples.removeFirst(samples.count - maxSamples)
        }
    }

    func write(to url: URL) throws {
        let data = try JSONEncoder().encode(samples)
        try data.write(to: url, options: .atomic)
    }

    nonisolated static func thermalLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal:
            return "nominal"
        case .fair:
            return "fair"
        case .serious:
            return "serious"
        case .critical:
            return "critical"
        @unknown default:
            return "unknown"
        }
    }
}
