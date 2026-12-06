import CryptoKit
import Foundation

enum DepotChunkError: Error, Equatable {
    case badKey
    case decryptFailed
    case unknownCodec
    case checksumMismatch
    case sizeMismatch
}

enum DepotChunkProcessor {
    static let zstdMagic = Data([0x56, 0x53, 0x5A, 0x61]) // VSZa
    static let vzipMagic = Data([0x56, 0x5A, 0x61]) // VZa
    static let zipMagic = Data([0x50, 0x4B, 0x03, 0x04])

    /// Decrypt (AES-256-ECB IV + AES-256-CBC body), decompress, Adler-32 verify.
    static func process(encrypted: Data, key: Data, uncompressedLength: UInt32, checksum: UInt32) throws -> Data {
        guard key.count == 32, encrypted.count >= 32 else {
            throw DepotChunkError.badKey
        }
        let decrypted = try decrypt(encrypted, key: key)
        let inflated = try decompress(decrypted, uncompressedLength: Int(uncompressedLength))
        if uncompressedLength != 0 && inflated.count != Int(uncompressedLength) {
            throw DepotChunkError.sizeMismatch
        }
        if checksum != 0 {
            let adler = inflated.withUnsafeBytes { buffer -> UInt32 in
                cf_adler32(buffer.bindMemory(to: UInt8.self).baseAddress, inflated.count)
            }
            if adler != checksum {
                throw DepotChunkError.checksumMismatch
            }
        }
        return inflated
    }

    static func decrypt(_ data: Data, key: Data) throws -> Data {
        var iv = Data(count: 16)
        let ivStatus = key.withUnsafeBytes { keyBytes in
            data.withUnsafeBytes { src in
                iv.withUnsafeMutableBytes { dest in
                    cf_aes256_ecb_decrypt(
                        keyBytes.bindMemory(to: UInt8.self).baseAddress,
                        src.bindMemory(to: UInt8.self).baseAddress,
                        16,
                        dest.bindMemory(to: UInt8.self).baseAddress
                    )
                }
            }
        }
        guard ivStatus == 0 else {
            throw DepotChunkError.decryptFailed
        }
        let cipher = data.subdata(in: 16..<data.count)
        var plaintext = Data(count: cipher.count)
        var written = cipher.count
        let status = key.withUnsafeBytes { keyBytes in
            iv.withUnsafeBytes { ivBytes in
                cipher.withUnsafeBytes { src in
                    plaintext.withUnsafeMutableBytes { dest in
                        cf_aes256_cbc_decrypt_pkcs7(
                            keyBytes.bindMemory(to: UInt8.self).baseAddress,
                            ivBytes.bindMemory(to: UInt8.self).baseAddress,
                            src.bindMemory(to: UInt8.self).baseAddress,
                            cipher.count,
                            dest.bindMemory(to: UInt8.self).baseAddress,
                            &written
                        )
                    }
                }
            }
        }
        guard status == 0 else {
            throw DepotChunkError.decryptFailed
        }
        plaintext.count = written
        return plaintext
    }

    static func decompress(_ data: Data, uncompressedLength: Int) throws -> Data {
        if data.starts(with: zstdMagic) {
            return try decompressZstd(data, uncompressedLength: uncompressedLength)
        }
        if data.starts(with: vzipMagic) || (data.count >= 2 && data[0] == 0x56 && data[1] == 0x5A) {
            return try decompressVZip(data, uncompressedLength: uncompressedLength)
        }
        if data.starts(with: zipMagic) {
            return try CompressionUtil.unzipSingleEntry(data)
        }
        throw DepotChunkError.unknownCodec
    }

    private static func decompressZstd(_ data: Data, uncompressedLength: Int) throws -> Data {
        guard data.count > 8 + 15 else {
            throw DepotChunkError.unknownCodec
        }
        let payload = data.subdata(in: 8..<(data.count - 15))
        let decoded = try CompressionUtil.inflateZstd(payload)
        if uncompressedLength > 0 && decoded.count != uncompressedLength {
            throw DepotChunkError.sizeMismatch
        }
        return decoded
    }

    private static func decompressVZip(_ data: Data, uncompressedLength: Int) throws -> Data {
        guard data.count > 7 + 5 + 10 else {
            throw DepotChunkError.unknownCodec
        }
        let properties = data.subdata(in: 7..<12)
        let compressed = data.subdata(in: 12..<(data.count - 10))
        let footerSize = Int(readUInt32(data, data.count - 6))
        let size = uncompressedLength > 0 ? uncompressedLength : footerSize
        return try CompressionUtil.inflateLZMA(properties, compressed: compressed, uncompressedSize: size)
    }

    static func sha1(_ data: Data) -> Data {
        Data(Insecure.SHA1.hash(data: data))
    }
}
