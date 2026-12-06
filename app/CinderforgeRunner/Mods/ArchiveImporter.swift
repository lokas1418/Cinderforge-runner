import Foundation

enum ArchiveError: Error, Equatable {
    case truncated
    case unsupportedMethod
    case pathEscape
    case emptyArchive
    case sevenZipUnsupported
}

/// Accepts .zip and .7z from Files.
/// Zip (full) and 7z (LZMA/LZMA2, non-solid, no encryption) extractors.
/// Overwritten game files are backed up by ModStore, not here.
enum ArchiveImporter {
    static func extract(archive: URL, to destination: URL) throws -> [String] {
        let data = try Data(contentsOf: archive)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        if isZip(data) {
            return try extractZip(data, to: destination)
        }
        if isSevenZip(data) {
            return try SevenZipExtractor.extract(data, to: destination)
        }
        throw ArchiveError.unsupportedMethod
    }

    static func isZip(_ data: Data) -> Bool {
        data.count >= 4 && readUInt32(data, 0) == 0x0403_4B50
    }

    static func isSevenZip(_ data: Data) -> Bool {
        data.count >= 6
            && data[0] == 0x37
            && data[1] == 0x7A
            && data[2] == 0xBC
            && data[3] == 0xAF
            && data[4] == 0x27
            && data[5] == 0x1C
    }

    static func extractZip(_ data: Data, to destination: URL) throws -> [String] {
        var offset = 0
        var written: [String] = []
        while offset + 30 <= data.count {
            let signature = readUInt32(data, offset)
            if signature == 0x0201_4B50 || signature == 0x0605_4B50 {
                break
            }
            guard signature == 0x0403_4B50 else {
                throw ArchiveError.truncated
            }
            let flags = readUInt16(data, offset + 6)
            let method = readUInt16(data, offset + 8)
            let compressedSize = Int(readUInt32(data, offset + 18))
            let nameLength = Int(readUInt16(data, offset + 26))
            let extraLength = Int(readUInt16(data, offset + 28))
            let nameStart = offset + 30
            let dataStart = nameStart + nameLength + extraLength
            guard dataStart <= data.count else {
                throw ArchiveError.truncated
            }
            let nameBytes = data.subdata(in: nameStart..<(nameStart + nameLength))
            let rawName = String(data: nameBytes, encoding: .utf8)
                ?? String(data: nameBytes, encoding: .isoLatin1)
                ?? "file"
            let relative = sanitize(rawName)
            if flags & 0x8 != 0 {
                throw ArchiveError.unsupportedMethod
            }
            if relative.hasSuffix("/") || compressedSize == 0 && rawName.hasSuffix("/") {
                let dir = destination.appendingPathComponent(relative)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                offset = dataStart + compressedSize
                continue
            }
            guard dataStart + compressedSize <= data.count else {
                throw ArchiveError.truncated
            }
            let payload = data.subdata(in: dataStart..<(dataStart + compressedSize))
            let decoded: Data
            switch method {
            case 0:
                decoded = payload
            case 8:
                decoded = try CompressionUtil.inflateRawDeflate(payload)
            default:
                throw ArchiveError.unsupportedMethod
            }
            let dest = destination.appendingPathComponent(relative)
            try FileManager.default.createDirectory(
                at: dest.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try decoded.write(to: dest, options: .atomic)
            written.append(relative)
            offset = dataStart + compressedSize
        }
        if written.isEmpty {
            throw ArchiveError.emptyArchive
        }
        return written
    }

    static func sanitize(_ name: String) -> String {
        let trimmed = name.replacingOccurrences(of: "\\", with: "/")
        let parts = trimmed.split(separator: "/").filter { $0 != "." && $0 != ".." }
        return parts.joined(separator: "/")
    }

    static func assertSafe(_ relative: String) throws {
        if relative.isEmpty || relative.hasPrefix("/") || relative.contains("..") {
            throw ArchiveError.pathEscape
        }
    }
}
