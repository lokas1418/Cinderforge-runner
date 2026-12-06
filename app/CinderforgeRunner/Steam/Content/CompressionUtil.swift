import Compression
import Foundation

enum CompressionUtilError: Error, Equatable {
    case decodeFailed
    case unknownCodec
    case truncated
}

enum CompressionUtil {
    static func inflateZlib(_ data: Data) throws -> Data {
        try decode(data, algorithm: COMPRESSION_ZLIB, fallbackRawDeflate: true)
    }

    static func inflateZstd(_ data: Data) throws -> Data {
        // 0x405 is COMPRESSION_ZSTD. The C macro is not always re-exported
        // into Swift's Compression overlay on iPhoneOS 27.
        try decode(data, algorithm: compression_algorithm(rawValue: 0x405), fallbackRawDeflate: false)
    }

    static func inflateLZMA(_ properties: Data, compressed: Data, uncompressedSize: Int) throws -> Data {
        // Steam VZip is raw LZMA with a 5-byte properties header, not an xz container.
        var xz = Data()
        xz.append(contentsOf: [0xFD, 0x37, 0x7A, 0x58, 0x5A, 0x00, 0x00, 0x04, 0xE6, 0xD6, 0xB4, 0x46])
        var props = properties
        if props.count >= 5 {
            xz.append(props.prefix(5))
        }
        var size = UInt64(uncompressedSize).littleEndian
        withUnsafeBytes(of: &size) { xz.append(contentsOf: $0) }
        xz.append(compressed)
        xz.append(contentsOf: [0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x59, 0x5A])
        if let decoded = try? decode(xz, algorithm: COMPRESSION_LZMA, fallbackRawDeflate: false),
           decoded.count == uncompressedSize {
            return decoded
        }
        throw CompressionUtilError.decodeFailed
    }

    static func unzipSingleEntry(_ data: Data) throws -> Data {
        guard data.count >= 30, readUInt32(data, 0) == 0x0403_4B50 else {
            throw CompressionUtilError.truncated
        }
        let method = readUInt16(data, 8)
        let compressedSize = Int(readUInt32(data, 18))
        let nameLength = Int(readUInt16(data, 26))
        let extraLength = Int(readUInt16(data, 28))
        let dataStart = 30 + nameLength + extraLength
        guard dataStart + compressedSize <= data.count else {
            throw CompressionUtilError.truncated
        }
        let payload = data.subdata(in: dataStart..<(dataStart + compressedSize))
        switch method {
        case 0:
            return payload
        case 8:
            return try inflateRawDeflate(payload)
        default:
            throw CompressionUtilError.unknownCodec
        }
    }

    static func inflateRawDeflate(_ data: Data) throws -> Data {
        var wrapped = Data([0x78, 0x01])
        wrapped.append(data)
        return try inflateZlib(wrapped)
    }

    private static func decode(_ data: Data, algorithm: compression_algorithm, fallbackRawDeflate: Bool) throws -> Data {
        var capacity = max(data.count * 8, 64)
        for _ in 0..<6 {
            var output = Data(count: capacity)
            let written = output.withUnsafeMutableBytes { dest in
                data.withUnsafeBytes { src -> Int in
                    guard let destBase = dest.bindMemory(to: UInt8.self).baseAddress,
                          let srcBase = src.bindMemory(to: UInt8.self).baseAddress else {
                        return 0
                    }
                    return compression_decode_buffer(
                        destBase,
                        capacity,
                        srcBase,
                        data.count,
                        nil,
                        algorithm
                    )
                }
            }
            if written > 0 && written <= capacity {
                output.count = written
                return output
            }
            capacity *= 2
        }
        if fallbackRawDeflate, data.first != 0x78 {
            return try inflateRawDeflate(data)
        }
        throw CompressionUtilError.decodeFailed
    }
}
