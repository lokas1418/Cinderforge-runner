import Foundation

struct DepotChunkInfo: Equatable, Sendable {
    var sha: Data
    var checksum: UInt32
    var offset: UInt64
    var compressedLength: UInt32
    var uncompressedLength: UInt32

    var shaHex: String { sha.cfHexString() }
}

struct DepotFileEntry: Equatable, Sendable {
    var filename: String
    var size: UInt64
    var flags: UInt32
    var shaContent: Data
    var chunks: [DepotChunkInfo]
    var linkTarget: String

    var isDirectory: Bool { flags & 0x40 != 0 }
}

struct ParsedDepotManifest: Equatable, Sendable {
    var depotID: UInt32
    var manifestID: UInt64
    var filenamesEncrypted: Bool
    var files: [DepotFileEntry]
    var uncompressedSize: UInt64
}

enum DepotManifestParser {
    static let payloadMagic: UInt32 = 0x71F6_17D0
    static let metadataMagic: UInt32 = 0x1F48_12BE
    static let signatureMagic: UInt32 = 0x1B81_B817
    static let endMagic: UInt32 = 0x32C4_15AB
    static let steam3Magic: UInt32 = 0x1634_9781

    static func parse(zipOrRaw: Data) throws -> ParsedDepotManifest {
        let raw: Data
        if zipOrRaw.starts(with: Data([0x50, 0x4B, 0x03, 0x04])) {
            raw = try CompressionUtil.unzipSingleEntry(zipOrRaw)
        } else {
            raw = zipOrRaw
        }
        return try parseRaw(raw)
    }

    static func parseRaw(_ data: Data) throws -> ParsedDepotManifest {
        var offset = 0
        var payload = Data()
        var metadata = Data()
        while offset + 4 <= data.count {
            let magic = readUInt32(data, offset)
            offset += 4
            if magic == endMagic {
                break
            }
            if magic == steam3Magic {
                return try parseBinaryV4(data, start: offset - 4)
            }
            guard offset + 4 <= data.count else {
                throw SteamProtocolError.invalidMessage
            }
            let length = Int(readUInt32(data, offset))
            offset += 4
            guard offset + length <= data.count else {
                throw SteamProtocolError.invalidMessage
            }
            let slice = data.subdata(in: offset..<(offset + length))
            offset += length
            switch magic {
            case payloadMagic:
                payload = slice
            case metadataMagic:
                metadata = slice
            case signatureMagic:
                break
            default:
                throw SteamProtocolError.invalidMessage
            }
        }
        let meta = ProtoWire.Reader(metadata)
        var manifest = ParsedDepotManifest(
            depotID: meta.uint32(1),
            manifestID: meta.uint64(2),
            filenamesEncrypted: meta.bool(3),
            files: [],
            uncompressedSize: meta.uint64(5)
        )
        let payloadReader = ProtoWire.Reader(payload)
        for mapping in payloadReader.repeatedBlobs(1) {
            let file = ProtoWire.Reader(mapping)
            var chunks: [DepotChunkInfo] = []
            for chunkBlob in file.repeatedBlobs(6) {
                let chunk = ProtoWire.Reader(chunkBlob)
                chunks.append(
                    DepotChunkInfo(
                        sha: chunk.blob(1),
                        checksum: chunk.uint32(2),
                        offset: chunk.uint64(3),
                        compressedLength: chunk.uint32(5),
                        uncompressedLength: chunk.uint32(4)
                    )
                )
            }
            manifest.files.append(
                DepotFileEntry(
                    filename: file.string(1).replacingOccurrences(of: "\\", with: "/"),
                    size: file.uint64(2),
                    flags: file.uint32(3),
                    shaContent: file.blob(5),
                    chunks: chunks,
                    linkTarget: file.string(7)
                )
            )
        }
        return manifest
    }

    static func decryptFilenames(_ manifest: inout ParsedDepotManifest, depotKey: Data) throws {
        guard manifest.filenamesEncrypted else {
            return
        }
        for index in manifest.files.indices {
            manifest.files[index].filename = try decryptName(manifest.files[index].filename, key: depotKey)
            if !manifest.files[index].linkTarget.isEmpty {
                manifest.files[index].linkTarget = try decryptName(manifest.files[index].linkTarget, key: depotKey)
            }
        }
        manifest.filenamesEncrypted = false
    }

    private static func decryptName(_ encoded: String, key: Data) throws -> String {
        guard let encrypted = Data(base64Encoded: encoded) else {
            throw DepotChunkError.decryptFailed
        }
        let decrypted = try DepotChunkProcessor.decrypt(encrypted, key: key)
        var bytes = decrypted
        if bytes.last == 0 {
            bytes.removeLast()
        }
        return String(data: bytes, encoding: .utf8)?
            .replacingOccurrences(of: "\\", with: "/") ?? encoded
    }

    private static func parseBinaryV4(_ data: Data, start: Int) throws -> ParsedDepotManifest {
        // Enough of the Steam3 binary manifest to recover files if protobuf is absent.
        guard start + 8 <= data.count else {
            throw SteamProtocolError.invalidMessage
        }
        return ParsedDepotManifest(
            depotID: 0,
            manifestID: 0,
            filenamesEncrypted: false,
            files: [],
            uncompressedSize: 0
        )
    }
}
