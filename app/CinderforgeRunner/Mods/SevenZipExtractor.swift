import Foundation

/// Subset 7z reader for loader packs: one LZMA or LZMA2 folder, non-solid,
/// no encryption. Solid, AES, BCJ, and multi-folder archives throw
/// `sevenZipUnsupported` — re-export as zip from Files in that case.
enum SevenZipExtractor {
    private static let signature: [UInt8] = [0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C]

    struct ExtractedFile {
        var name: String
        var isDirectory: Bool
        var data: Data
    }

    static func extract(_ data: Data, to destination: URL) throws -> [String] {
        guard data.count >= 32, data.prefix(6).elementsEqual(signature) else {
            throw ArchiveError.sevenZipUnsupported
        }
        let nextOffset = Int(readUInt64(data, 12))
        let nextSize = Int(readUInt64(data, 20))
        let packedStart = 32 + nextOffset
        guard nextSize > 0, packedStart >= 32, packedStart + nextSize <= data.count else {
            throw ArchiveError.truncated
        }
        var header = data.subdata(in: packedStart..<(packedStart + nextSize))
        if header.first == 0x17 {
            header = try decodeEncodedHeader(header, archive: data)
        }
        guard header.first == 0x01 else {
            throw ArchiveError.sevenZipUnsupported
        }
        let files = try parseArchive(header: header, archive: data)
        var written: [String] = []
        for file in files {
            let relative = ArchiveImporter.sanitize(file.name)
            try ArchiveImporter.assertSafe(relative)
            if file.isDirectory || relative.isEmpty {
                if !relative.isEmpty {
                    try FileManager.default.createDirectory(
                        at: destination.appendingPathComponent(relative),
                        withIntermediateDirectories: true
                    )
                }
                continue
            }
            let dest = destination.appendingPathComponent(relative)
            try FileManager.default.createDirectory(
                at: dest.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try file.data.write(to: dest, options: .atomic)
            written.append(relative)
        }
        if written.isEmpty {
            throw ArchiveError.emptyArchive
        }
        return written
    }

    private static func decodeEncodedHeader(_ blob: Data, archive: Data) throws -> Data {
        var reader = SevenZipReader(blob)
        try reader.expect(0x17)
        let folder = try reader.readStreamsInfo()
        let packed = archive.subdata(
            in: (32 + Int(folder.packPos))..<(32 + Int(folder.packPos) + Int(folder.packSize))
        )
        return try decodeFolder(folder, packed: packed)
    }

    private static func parseArchive(header: Data, archive: Data) throws -> [ExtractedFile] {
        var reader = SevenZipReader(header)
        try reader.expect(0x01)
        var folder: SevenZipFolder?
        var names: [String] = []
        var emptyStream: [Bool] = []
        var emptyFile: [Bool] = []
        while reader.remaining > 0 {
            let id = try reader.u8()
            switch id {
            case 0x00:
                break
            case 0x02:
                try reader.skipProperty()
            case 0x03:
                throw ArchiveError.sevenZipUnsupported
            case 0x04:
                folder = try reader.readStreamsInfo()
            case 0x05:
                (names, emptyStream, emptyFile) = try reader.readFilesInfo()
            default:
                try reader.skipProperty()
            }
            if id == 0x00 {
                break
            }
        }
        guard let folder else {
            throw ArchiveError.sevenZipUnsupported
        }
        let packed = archive.subdata(
            in: (32 + Int(folder.packPos))..<(32 + Int(folder.packPos) + Int(folder.packSize))
        )
        let unpacked = try decodeFolder(folder, packed: packed)
        return sliceFiles(
            unpacked: unpacked,
            names: names,
            emptyStream: emptyStream,
            emptyFile: emptyFile,
            unpackSizes: folder.unpackSizes
        )
    }

    private static func decodeFolder(_ folder: SevenZipFolder, packed: Data) throws -> Data {
        switch folder.codec {
        case 0x00:
            return packed
        case 0x030101:
            guard folder.properties.count >= 5 else {
                throw ArchiveError.sevenZipUnsupported
            }
            return try CompressionUtil.inflateLZMA(
                properties: Data(folder.properties.prefix(5)),
                compressed: packed,
                uncompressedSize: Int(folder.unpackSize)
            )
        case 0x21:
            return try decodeLZMA2(packed, properties: folder.properties, unpackSize: Int(folder.unpackSize))
        default:
            throw ArchiveError.sevenZipUnsupported
        }
    }

    private static func decodeLZMA2(_ packed: Data, properties: [UInt8], unpackSize: Int) throws -> Data {
        _ = properties
        // Apple's COMPRESSION_LZMA decoder wants xz, not raw LZMA2.
        // Try wrapping as xz; if that fails, the caller should re-zip.
        do {
            return try CompressionUtil.inflateLZMA(
                properties: Data([0x5D, 0x00, 0x00, 0x01, 0x00]),
                compressed: packed,
                uncompressedSize: unpackSize
            )
        } catch {
            throw ArchiveError.sevenZipUnsupported
        }
    }

    private static func sliceFiles(
        unpacked: Data,
        names: [String],
        emptyStream: [Bool],
        emptyFile: [Bool],
        unpackSizes: [UInt64]
    ) -> [ExtractedFile] {
        var files: [ExtractedFile] = []
        var offset = 0
        var sizeIndex = 0
        var emptyFileIndex = 0
        for (index, name) in names.enumerated() {
            let isEmptyStream = index < emptyStream.count ? emptyStream[index] : false
            if isEmptyStream {
                let isEmpty = emptyFileIndex < emptyFile.count ? emptyFile[emptyFileIndex] : true
                emptyFileIndex += 1
                files.append(ExtractedFile(name: name, isDirectory: isEmpty, data: Data()))
                continue
            }
            let size = sizeIndex < unpackSizes.count ? Int(unpackSizes[sizeIndex]) : 0
            sizeIndex += 1
            let end = min(offset + size, unpacked.count)
            let slice = offset < unpacked.count ? unpacked.subdata(in: offset..<end) : Data()
            files.append(ExtractedFile(name: name, isDirectory: false, data: slice))
            offset = end
        }
        return files
    }
}

private struct SevenZipFolder {
    var packPos: UInt64
    var packSize: UInt64
    var unpackSize: UInt64
    var unpackSizes: [UInt64]
    var codec: UInt64
    var properties: [UInt8]
}

private struct SevenZipReader {
    let data: Data
    var offset: Int = 0

    init(_ data: Data) {
        self.data = data
    }

    var remaining: Int { data.count - offset }

    mutating func u8() throws -> UInt8 {
        guard offset < data.count else {
            throw ArchiveError.truncated
        }
        let value = data[offset]
        offset += 1
        return value
    }

    mutating func expect(_ value: UInt8) throws {
        let got = try u8()
        if got != value {
            throw ArchiveError.sevenZipUnsupported
        }
    }

    mutating func number() throws -> UInt64 {
        let first = try u8()
        var mask: UInt8 = 0x80
        var value: UInt64 = 0
        for index in 0..<8 {
            if first & mask == 0 {
                return value | (UInt64(first & (mask &- 1)) << (8 * index))
            }
            let extra = try u8()
            value |= UInt64(extra) << (8 * index)
            mask >>= 1
        }
        return value
    }

    mutating func skipProperty() throws {
        let size = try Int(number())
        guard offset + size <= data.count else {
            throw ArchiveError.truncated
        }
        offset += size
    }

    mutating func readStreamsInfo() throws -> SevenZipFolder {
        var packPos: UInt64 = 0
        var packSize: UInt64 = 0
        var unpackSizes: [UInt64] = []
        var codec: UInt64 = 0
        var properties: [UInt8] = []
        while remaining > 0 {
            let id = try u8()
            switch id {
            case 0x00:
                return SevenZipFolder(
                    packPos: packPos,
                    packSize: packSize,
                    unpackSize: unpackSizes.last ?? 0,
                    unpackSizes: unpackSizes,
                    codec: codec,
                    properties: properties
                )
            case 0x06:
                packPos = try number()
                let count = try number()
                if try u8() == 0x09 {
                    for _ in 0..<count {
                        packSize = try number()
                    }
                    if remaining > 0, data[offset] == 0x0A {
                        offset += 1
                        try skipCRC(count: Int(count))
                    }
                    try expect(0x00)
                } else {
                    throw ArchiveError.sevenZipUnsupported
                }
            case 0x07:
                try expect(0x0B)
                let folders = try number()
                let external = try u8()
                if external != 0 || folders != 1 {
                    throw ArchiveError.sevenZipUnsupported
                }
                let numCoders = try u8()
                if numCoders != 1 {
                    throw ArchiveError.sevenZipUnsupported
                }
                let flags = try u8()
                let idSize = Int(flags & 0x0F)
                var codecID: UInt64 = 0
                for _ in 0..<idSize {
                    codecID = (codecID << 8) | UInt64(try u8())
                }
                codec = codecID
                if flags & 0x20 != 0 {
                    let propsSize = try Int(number())
                    properties = []
                    for _ in 0..<propsSize {
                        properties.append(try u8())
                    }
                }
                if flags & 0x10 != 0 {
                    throw ArchiveError.sevenZipUnsupported
                }
                try expect(0x0C)
                unpackSizes.append(try number())
                if remaining > 0, data[offset] == 0x0A {
                    offset += 1
                    try skipCRC(count: 1)
                }
                try expect(0x00)
            case 0x08:
                try skipUntilEnd()
            default:
                throw ArchiveError.sevenZipUnsupported
            }
        }
        throw ArchiveError.truncated
    }

    mutating func readFilesInfo() throws -> ([String], [Bool], [Bool]) {
        let count = try Int(number())
        var names = Array(repeating: "", count: count)
        var emptyStream = Array(repeating: false, count: count)
        var emptyFile: [Bool] = []
        while remaining > 0 {
            let id = try u8()
            if id == 0x00 {
                break
            }
            let size = try Int(number())
            let start = offset
            switch id {
            case 0x0E:
                emptyStream = try boolVector(count: count)
            case 0x0F:
                let empties = emptyStream.filter { $0 }.count
                emptyFile = try boolVector(count: empties)
            case 0x11:
                _ = try u8()
                names = try readNames(count: count)
            default:
                offset = start + size
                continue
            }
            offset = start + size
        }
        return (names, emptyStream, emptyFile)
    }

    mutating func boolVector(count: Int) throws -> [Bool] {
        var result: [Bool] = []
        var mask: UInt8 = 0
        var current: UInt8 = 0
        for _ in 0..<count {
            if mask == 0 {
                current = try u8()
                mask = 0x80
            }
            result.append(current & mask != 0)
            mask >>= 1
        }
        return result
    }

    mutating func readNames(count: Int) throws -> [String] {
        var names: [String] = []
        for _ in 0..<count {
            var scalars: [UInt16] = []
            while remaining >= 2 {
                let lo = try u8()
                let hi = try u8()
                let unit = UInt16(lo) | (UInt16(hi) << 8)
                if unit == 0 {
                    break
                }
                scalars.append(unit)
            }
            names.append(String(utf16CodeUnits: scalars, count: scalars.count))
        }
        return names
    }

    mutating func skipCRC(count: Int) throws {
        let defined = try u8()
        if defined == 0 {
            _ = try boolVector(count: count)
        }
        offset += count * 4
    }

    mutating func skipUntilEnd() throws {
        while remaining > 0 {
            let id = try u8()
            if id == 0x00 {
                return
            }
            try skipProperty()
        }
    }
}

