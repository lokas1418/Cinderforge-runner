import Foundation
import Metal

struct MetalCapabilities: Equatable, Sendable {
    var deviceName: String
    var gpuFamily: String
    var hasUnifiedMemory: Bool
    var recommendedWorkingSetBytes: UInt64
    var currentAllocatedBytes: UInt64
    var availableProcessBytes: UInt64
    var shaderCacheDirectory: String
    var supportsApple7: Bool
    var supportsApple8: Bool
    var supportsApple9: Bool
    var argumentBuffersTier: String
    var hostPageSize: Int
    var metalLibLanguage: String
    var supportsMeshShaders: Bool
    var warning: String?

    static func probe(device: MTLDevice? = MTLCreateSystemDefaultDevice()) -> MetalCapabilities {
        let cache = shaderCacheURL()
        try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        guard let device else {
            return MetalCapabilities(
                deviceName: "none",
                gpuFamily: "unknown",
                hasUnifiedMemory: false,
                recommendedWorkingSetBytes: 0,
                currentAllocatedBytes: 0,
                availableProcessBytes: cf_available_memory(),
                shaderCacheDirectory: cache.path,
                supportsApple7: false,
                supportsApple8: false,
                supportsApple9: false,
                argumentBuffersTier: "0",
                hostPageSize: GraphicsPreflight.hostPageSize(),
                metalLibLanguage: GraphicsPreflight.metalLibLanguage,
                supportsMeshShaders: false,
                warning: "No Metal device. Games cannot draw."
            )
        }
        let apple7 = device.supportsFamily(.apple7)
        let apple8 = device.supportsFamily(.apple8)
        let apple9 = device.supportsFamily(.apple9)
        let family: String
        if apple9 {
            family = "Apple9+"
        } else if apple8 {
            family = "Apple8"
        } else if apple7 {
            family = "Apple7"
        } else {
            family = "Apple (pre-7)"
        }
        let recommended = UInt64(device.recommendedMaxWorkingSetSize)
        let available = cf_available_memory()
        var warning: String?
        if recommended > 0 && recommended < 6_000_000_000 {
            warning = "Working set is under 6 GB. iPadOS jetsam will kill AAA D3D12 heaps. Keep DXMT, 75% scale, 60 FPS."
        }
        if !device.hasUnifiedMemory {
            warning = "Device did not report unified memory. Unexpected on Apple Silicon."
        }
        return MetalCapabilities(
            deviceName: device.name,
            gpuFamily: family,
            hasUnifiedMemory: device.hasUnifiedMemory,
            recommendedWorkingSetBytes: recommended,
            currentAllocatedBytes: UInt64(device.currentAllocatedSize),
            availableProcessBytes: available,
            shaderCacheDirectory: cache.path,
            supportsApple7: apple7,
            supportsApple8: apple8,
            supportsApple9: apple9,
            argumentBuffersTier: device.argumentBuffersSupport == .tier2 ? "2" : "1",
            hostPageSize: GraphicsPreflight.hostPageSize(),
            metalLibLanguage: GraphicsPreflight.metalLibLanguage,
            supportsMeshShaders: apple7,
            warning: warning
        )
    }

    static func shaderCacheURL() -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return caches.appendingPathComponent("ShaderCache", isDirectory: true)
    }
}
