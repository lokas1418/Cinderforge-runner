import Foundation

/// Reads the PE import directory and returns lowercase DLL names.
/// Used to pick a graphics backend from d3d9/d3d11/d3d12/opengl32.
enum PEImportSniffer {
    static func dllNames(from data: Data) -> [String] {
        guard data.count >= 0x40 else {
            return []
        }
        let mz = read16(data, 0)
        guard mz == 0x5A4D else {
            return []
        }
        let lfanew = Int(read32(data, 0x3C))
        guard lfanew >= 0, data.count >= lfanew + 0x18, read32(data, lfanew) == 0x0000_4550 else {
            return []
        }
        let sectionCount = Int(read16(data, lfanew + 6))
        let optionalSize = Int(read16(data, lfanew + 20))
        let optionalStart = lfanew + 24
        guard optionalSize >= 2, data.count >= optionalStart + optionalSize else {
            return []
        }
        let magic = read16(data, optionalStart)
        let isPE32Plus = magic == 0x20B
        let importDirOffset = optionalStart + (isPE32Plus ? 120 : 104)
        guard data.count >= importDirOffset + 8 else {
            return []
        }
        let importRVA = read32(data, importDirOffset)
        let importSize = read32(data, importDirOffset + 4)
        guard importRVA != 0, importSize != 0 else {
            return []
        }
        let sectionsStart = optionalStart + optionalSize
        let sectionStride = 40
        guard data.count >= sectionsStart + sectionCount * sectionStride else {
            return []
        }
        var sections: [(vStart: UInt32, vSize: UInt32, raw: UInt32, rawSize: UInt32)] = []
        for index in 0..<sectionCount {
            let base = sectionsStart + index * sectionStride
            sections.append((
                read32(data, base + 12),
                read32(data, base + 8),
                read32(data, base + 20),
                read32(data, base + 16)
            ))
        }
        guard let importFile = fileOffset(rva: importRVA, sections: sections) else {
            return []
        }
        var names: [String] = []
        var descriptor = Int(importFile)
        while descriptor + 20 <= data.count {
            let nameRVA = read32(data, descriptor + 12)
            let firstThunk = read32(data, descriptor + 16)
            if nameRVA == 0 && firstThunk == 0 {
                break
            }
            if let nameOff = fileOffset(rva: nameRVA, sections: sections),
               let name = cString(data, Int(nameOff)) {
                names.append(name.lowercased())
            }
            descriptor += 20
            if names.count > 256 {
                break
            }
        }
        return names
    }

    static func machine(from data: Data) -> GuestArch {
        guard data.count >= 0x40, read16(data, 0) == 0x5A4D else {
            return .unknown
        }
        let lfanew = Int(read32(data, 0x3C))
        guard lfanew >= 0, data.count >= lfanew + 6, read32(data, lfanew) == 0x0000_4550 else {
            return .unknown
        }
        switch read16(data, lfanew + 4) {
        case 0x014C:
            return .i386
        case 0x8664:
            return .amd64
        case 0xAA64:
            return .arm64
        default:
            return .unknown
        }
    }

    static func looksLikeAntiCheat(dlls: [String]) -> Bool {
        let needles = [
            "easyanticheat", "easyanticheat_eos", "eac_launcher",
            "battleye", "beclient", "beservice",
            "vgk", "vanguard", "ricochet",
            "nprotect", "gameguard", "faceit",
        ]
        for raw in dlls {
            let dll = raw.lowercased()
            for needle in needles where dll.contains(needle) {
                return true
            }
        }
        return false
    }

    static func detectedAPIs(dlls: [String]) -> Set<DetectedWinAPI> {
        var apis: Set<DetectedWinAPI> = []
        for raw in dlls {
            let dll = raw.lowercased()
            if dll == "d3d9.dll" || dll.hasPrefix("d3d9") {
                apis.insert(.d3d9)
            } else if dll == "d3d10.dll" || dll == "d3d10_1.dll" {
                apis.insert(.d3d10)
            } else if dll == "d3d11.dll" {
                apis.insert(.d3d11)
            } else if dll == "d3d12.dll" {
                apis.insert(.d3d12)
            } else if dll == "opengl32.dll" {
                apis.insert(.opengl)
            } else if dll == "vulkan-1.dll" {
                apis.insert(.vulkan)
            }
        }
        return apis
    }

    /// Prefer a working D3D9/11 path over D3D12. Unity and GPTK/D3DMetal
    /// both fall back to D3D11 because D3D11On12 is missing and vkd3d on
    /// MoltenVK is likely broken on iPadOS.
    static func preferredAPI(_ apis: Set<DetectedWinAPI>) -> DetectedWinAPI {
        if apis.contains(.d3d11) {
            return .d3d11
        }
        if apis.contains(.d3d10) {
            return .d3d10
        }
        if apis.contains(.d3d9) {
            return .d3d9
        }
        if apis.contains(.opengl) {
            return .opengl
        }
        if apis.contains(.d3d12) {
            return .d3d12
        }
        if apis.contains(.vulkan) {
            return .vulkan
        }
        return .unknown
    }

    private static func fileOffset(
        rva: UInt32,
        sections: [(vStart: UInt32, vSize: UInt32, raw: UInt32, rawSize: UInt32)]
    ) -> UInt32? {
        for section in sections {
            let size = max(section.vSize, section.rawSize)
            if rva >= section.vStart && rva < section.vStart + size {
                return section.raw + (rva - section.vStart)
            }
        }
        return nil
    }

    private static func cString(_ data: Data, _ start: Int) -> String? {
        guard start >= 0, start < data.count else {
            return nil
        }
        var end = start
        while end < data.count, data[end] != 0, end - start < 96 {
            end += 1
        }
        return String(bytes: data[start..<end], encoding: .ascii)
    }

    private static func read16(_ data: Data, _ offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func read32(_ data: Data, _ offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
