import Foundation

/// Minimal protobuf2 encoder/decoder for Steam3 field numbers.
/// Wire types: 0 varint, 1 64-bit, 2 length-delimited, 5 32-bit.
enum ProtoWire {
    enum Value: Equatable, Sendable {
        case varint(UInt64)
        case fixed64(UInt64)
        case blob(Data)
        case fixed32(UInt32)
    }

    struct Writer {
        private(set) var data = Data()

        mutating func uint64(_ field: Int, _ value: UInt64) {
            guard value != 0 else {
                return
            }
            tag(field, 0)
            appendVarint(value)
        }

        mutating func int32(_ field: Int, _ value: Int32) {
            guard value != 0 else {
                return
            }
            tag(field, 0)
            appendVarint(UInt64(UInt32(bitPattern: value)))
        }

        mutating func uint32(_ field: Int, _ value: UInt32) {
            guard value != 0 else {
                return
            }
            tag(field, 0)
            appendVarint(UInt64(value))
        }

        mutating func bool(_ field: Int, _ value: Bool) {
            guard value else {
                return
            }
            tag(field, 0)
            appendVarint(1)
        }

        mutating func string(_ field: Int, _ value: String) {
            guard !value.isEmpty else {
                return
            }
            blob(field, Data(value.utf8))
        }

        mutating func blob(_ field: Int, _ value: Data) {
            guard !value.isEmpty else {
                return
            }
            tag(field, 2)
            appendVarint(UInt64(value.count))
            data.append(value)
        }

        mutating func fixed64(_ field: Int, _ value: UInt64) {
            guard value != 0 else {
                return
            }
            tag(field, 1)
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }

        mutating func fixed32(_ field: Int, _ value: UInt32) {
            guard value != 0 else {
                return
            }
            tag(field, 5)
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }

        mutating func message(_ field: Int, _ encoded: Data) {
            blob(field, encoded)
        }

        private mutating func tag(_ field: Int, _ wire: UInt64) {
            appendVarint(UInt64(field) << 3 | wire)
        }

        private mutating func appendVarint(_ value: UInt64) {
            var current = value
            repeat {
                var byte = UInt8(current & 0x7F)
                current >>= 7
                if current != 0 {
                    byte |= 0x80
                }
                data.append(byte)
            } while current != 0
        }
    }

    struct Reader {
        let fields: [Int: [Value]]

        init(_ data: Data) {
            var map: [Int: [Value]] = [:]
            var offset = 0
            while offset < data.count {
                guard let (key, next) = Self.readVarint(data, offset) else {
                    break
                }
                offset = next
                let field = Int(key >> 3)
                let wire = key & 0x7
                switch wire {
                case 0:
                    guard let (value, after) = Self.readVarint(data, offset) else {
                        offset = data.count
                        continue
                    }
                    map[field, default: []].append(.varint(value))
                    offset = after
                case 1:
                    guard offset + 8 <= data.count else {
                        offset = data.count
                        continue
                    }
                    let value = data.subdata(in: offset..<(offset + 8)).withUnsafeBytes {
                        UInt64(littleEndian: $0.loadUnaligned(as: UInt64.self))
                    }
                    map[field, default: []].append(.fixed64(value))
                    offset += 8
                case 2:
                    guard let (length, after) = Self.readVarint(data, offset) else {
                        offset = data.count
                        continue
                    }
                    let end = after + Int(length)
                    guard end <= data.count else {
                        offset = data.count
                        continue
                    }
                    map[field, default: []].append(.blob(data.subdata(in: after..<end)))
                    offset = end
                case 5:
                    guard offset + 4 <= data.count else {
                        offset = data.count
                        continue
                    }
                    let value = data.subdata(in: offset..<(offset + 4)).withUnsafeBytes {
                        UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))
                    }
                    map[field, default: []].append(.fixed32(value))
                    offset += 4
                default:
                    offset = data.count
                }
            }
            fields = map
        }

        func uint64(_ field: Int) -> UInt64 {
            switch fields[field]?.last {
            case .varint(let value), .fixed64(let value):
                return value
            case .fixed32(let value):
                return UInt64(value)
            default:
                return 0
            }
        }

        func uint32(_ field: Int) -> UInt32 {
            UInt32(truncatingIfNeeded: uint64(field))
        }

        func int32(_ field: Int) -> Int32 {
            Int32(bitPattern: uint32(field))
        }

        func bool(_ field: Int) -> Bool {
            uint64(field) != 0
        }

        func string(_ field: Int) -> String {
            guard case .blob(let data) = fields[field]?.last else {
                return ""
            }
            return String(data: data, encoding: .utf8) ?? ""
        }

        func blob(_ field: Int) -> Data {
            if case .blob(let data) = fields[field]?.last {
                return data
            }
            return Data()
        }

        func repeatedBlobs(_ field: Int) -> [Data] {
            (fields[field] ?? []).compactMap {
                if case .blob(let data) = $0 {
                    return data
                }
                return nil
            }
        }

        func repeatedUint32(_ field: Int) -> [UInt32] {
            (fields[field] ?? []).compactMap {
                switch $0 {
                case .varint(let value):
                    return UInt32(truncatingIfNeeded: value)
                case .fixed32(let value):
                    return value
                default:
                    return nil
                }
            }
        }

        private static func readVarint(_ data: Data, _ start: Int) -> (UInt64, Int)? {
            var value: UInt64 = 0
            var shift = 0
            var offset = start
            while offset < data.count {
                let byte = data[offset]
                offset += 1
                value |= UInt64(byte & 0x7F) << shift
                if byte & 0x80 == 0 {
                    return (value, offset)
                }
                shift += 7
                if shift > 63 {
                    return nil
                }
            }
            return nil
        }
    }
}

extension Data {
    func cfHexString() -> String {
        map { String(format: "%02x", $0) }.joined()
    }

    static func cfHex(_ string: String) -> Data? {
        let cleaned = string.replacingOccurrences(of: " ", with: "")
        guard cleaned.count.isMultiple(of: 2) else {
            return nil
        }
        var data = Data()
        var index = cleaned.startIndex
        while index < cleaned.endIndex {
            let next = cleaned.index(index, offsetBy: 2)
            guard let byte = UInt8(cleaned[index..<next], radix: 16) else {
                return nil
            }
            data.append(byte)
            index = next
        }
        return data
    }
}
