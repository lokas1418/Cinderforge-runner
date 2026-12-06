import Foundation

enum PEMachine: Equatable, Sendable {
    case i386
    case amd64
    case arm64
    case unknown(UInt16)

    var label: String {
        switch self {
        case .i386:
            return "x86 (32-bit)"
        case .amd64:
            return "x86-64"
        case .arm64:
            return "ARM64"
        case .unknown(let raw):
            return String(format: "unknown (0x%04x)", raw)
        }
    }
}

struct ImportedGame: Equatable, Identifiable, Sendable {
    var id: String { relativePath.lowercased() }
    var displayName: String
    var relativePath: String
    var machine: PEMachine
    var fileSize: UInt64
}

enum PEHeaderSniffer {
    static let dosMagic: UInt16 = 0x5A4D // MZ
    static let peSignature: UInt32 = 0x0000_4550 // PE\0\0
    static let machineI386: UInt16 = 0x014C
    static let machineAMD64: UInt16 = 0x8664
    static let machineARM64: UInt16 = 0xAA64

    /// Reads only the DOS stub + COFF machine. Pure and host-testable.
    static func machine(from data: Data) -> PEMachine? {
        guard data.count >= 0x40 else {
            return nil
        }
        let mz = readUInt16LE(data, 0)
        guard mz == dosMagic else {
            return nil
        }
        let lfanew = Int(readUInt32LE(data, 0x3C))
        guard lfanew >= 0, data.count >= lfanew + 6 else {
            return nil
        }
        let sig = readUInt32LE(data, lfanew)
        guard sig == peSignature else {
            return nil
        }
        let machine = readUInt16LE(data, lfanew + 4)
        switch machine {
        case machineI386:
            return .i386
        case machineAMD64:
            return .amd64
        case machineARM64:
            return .arm64
        default:
            return .unknown(machine)
        }
    }

    private static func readUInt16LE(_ data: Data, _ offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readUInt32LE(_ data: Data, _ offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
