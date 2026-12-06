import Foundation

struct StorageBudget: Equatable, Sendable {
    var deviceCapacityBytes: UInt64
    var osAndOtherAppsBytes: UInt64
    var winePrefixBytes: UInt64
    var shaderCacheBytes: UInt64
    var reservedHeadroomBytes: UInt64

    var usableForGamesBytes: Int64 {
        Int64(deviceCapacityBytes)
            - Int64(osAndOtherAppsBytes)
            - Int64(winePrefixBytes)
            - Int64(shaderCacheBytes)
            - Int64(reservedHeadroomBytes)
    }

    func remaining(afterGameBytes gameBytes: UInt64) -> Int64 {
        usableForGamesBytes - Int64(gameBytes)
    }

    static let ipadPro1TBEstimate = StorageBudget(
        deviceCapacityBytes: 1_000_000_000_000,
        osAndOtherAppsBytes: 80_000_000_000,
        winePrefixBytes: 8_000_000_000,
        shaderCacheBytes: 8_000_000_000,
        reservedHeadroomBytes: 20_000_000_000
    )

    static func formatBytes(_ bytes: UInt64) -> String {
        let value = Double(bytes)
        if value >= 1_000_000_000_000 {
            return String(format: "%.1f TB", value / 1_000_000_000_000)
        }
        if value >= 1_000_000_000 {
            return String(format: "%.1f GB", value / 1_000_000_000)
        }
        if value >= 1_000_000 {
            return String(format: "%.0f MB", value / 1_000_000)
        }
        return "\(bytes) B"
    }

    static func typicalGameBand(_ bytes: UInt64) -> String {
        switch bytes {
        case 0..<10_000_000_000:
            return "indie"
        case 10_000_000_000..<60_000_000_000:
            return "AA"
        default:
            return "AAA"
        }
    }
}
