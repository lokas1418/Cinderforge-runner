import Foundation

/// Valve binary KeyValues as returned in PICS appinfo buffers.
enum BinaryVDF {
    enum Node: Equatable, Sendable {
        case object([String: Node])
        case string(String)
        case int32(Int32)
        case uint64(UInt64)
        case none

        subscript(_ key: String) -> Node {
            if case .object(let map) = self {
                return map[key] ?? .none
            }
            return .none
        }

        var string: String {
            switch self {
            case .string(let value):
                return value
            case .int32(let value):
                return String(value)
            case .uint64(let value):
                return String(value)
            default:
                return ""
            }
        }

        var uint32: UInt32 {
            switch self {
            case .int32(let value):
                return UInt32(bitPattern: value)
            case .uint64(let value):
                return UInt32(truncatingIfNeeded: value)
            case .string(let value):
                return UInt32(value) ?? 0
            default:
                return 0
            }
        }

        var uint64: UInt64 {
            switch self {
            case .uint64(let value):
                return value
            case .int32(let value):
                return UInt64(UInt32(bitPattern: value))
            case .string(let value):
                return UInt64(value) ?? 0
            default:
                return 0
            }
        }

        var object: [String: Node] {
            if case .object(let map) = self {
                return map
            }
            return [:]
        }
    }

    static func parse(_ data: Data) -> Node {
        if let text = String(data: data, encoding: .utf8), text.contains("\"appid\"") || text.contains("\"common\"") {
            return parseText(text)
        }
        var offset = 0
        if data.first == 0x00 {
            offset = 1
        }
        return readObject(data, &offset)
    }

    static func parseAppInfo(_ data: Data, appID: UInt32) -> AppInfoRecord {
        let root = parse(data)
        let app = root["appinfo"].object.isEmpty ? root : root["appinfo"]
        let common = app["common"]
        let config = app["config"]
        let depotsNode = app["depots"]
        var tags = Set<String>()
        for (key, value) in common["genres"].object {
            tags.insert(value.string.isEmpty ? key : value.string)
        }
        let eac = common["eac_runtime"].string
        let battleye = common["battleye_runtime"].string
        if !eac.isEmpty { tags.insert("easy anti-cheat") }
        if !battleye.isEmpty { tags.insert("battleye") }
        if common["name"].string.lowercased().contains("vac") {
            tags.insert("anticheat")
        }
        var launchAPI = ""
        var executable = ""
        for (_, launch) in config["launch"].object {
            let exe = launch["executable"].string
            if executable.isEmpty, !exe.isEmpty {
                executable = exe.replacingOccurrences(of: "\\", with: "/")
            }
            let configOS = launch["config"]["oslist"].string.lowercased()
            if configOS.contains("windows") || configOS.isEmpty {
                if executable.isEmpty {
                    executable = exe.replacingOccurrences(of: "\\", with: "/")
                }
            }
        }
        let oslist = common["oslist"].string.lowercased()
        if oslist.contains("linux") && !oslist.contains("windows") {
            tags.insert("linux")
            tags.insert("native")
        }
        var depots: [WindowsDepot] = []
        for (key, depot) in depotsNode.object {
            guard let depotID = UInt32(key) else {
                continue
            }
            let oslist = depot["config"]["oslist"].string.lowercased()
            if !oslist.isEmpty && !oslist.contains("windows") {
                continue
            }
            if !depot["dlcappid"].string.isEmpty {
                continue
            }
            let manifestID = depot["manifests"]["public"].uint64
            if manifestID == 0 {
                continue
            }
            let size = depot["maxsize"].uint64
            depots.append(
                WindowsDepot(
                    depotID: depotID,
                    manifestID: manifestID,
                    size: size,
                    oslist: oslist.isEmpty ? "windows" : oslist
                )
            )
        }
        if launchAPI.isEmpty {
            let lower = (common["name"].string + tags.joined()).lowercased()
            if lower.contains("direct3d 12") || lower.contains("dx12") {
                launchAPI = "d3d12"
            } else if lower.contains("direct3d") {
                launchAPI = "d3d11"
            }
        }
        let bytes = depots.reduce(UInt64(0)) { $0 + $1.size }
        return AppInfoRecord(
            appID: appID,
            name: common["name"].string,
            executable: executable,
            launchAPI: launchAPI,
            tags: tags,
            depots: depots,
            bytes: bytes
        )
    }

    private static func readObject(_ data: Data, _ offset: inout Int) -> Node {
        var map: [String: Node] = [:]
        while offset < data.count {
            let type = data[offset]
            offset += 1
            if type == 0x08 {
                break
            }
            let name = readCString(data, &offset)
            switch type {
            case 0x00:
                map[name] = readObject(data, &offset)
            case 0x01, 0x05:
                map[name] = .string(readCString(data, &offset))
            case 0x02:
                guard offset + 4 <= data.count else {
                    return .object(map)
                }
                map[name] = .int32(Int32(bitPattern: readUInt32(data, offset)))
                offset += 4
            case 0x07:
                guard offset + 8 <= data.count else {
                    return .object(map)
                }
                map[name] = .uint64(readUInt64(data, offset))
                offset += 8
            default:
                map[name] = .none
            }
        }
        return .object(map)
    }

    private static func readCString(_ data: Data, _ offset: inout Int) -> String {
        let start = offset
        while offset < data.count && data[offset] != 0 {
            offset += 1
        }
        let slice = data.subdata(in: start..<offset)
        if offset < data.count {
            offset += 1
        }
        return String(data: slice, encoding: .utf8) ?? ""
    }

    private static func parseText(_ text: String) -> Node {
        // Very small quoted-KV reader for the text form of appinfo.
        var tokens: [String] = []
        var current = ""
        var inQuote = false
        for character in text {
            if character == "\"" {
                if inQuote {
                    tokens.append(current)
                    current = ""
                    inQuote = false
                } else {
                    inQuote = true
                }
            } else if inQuote {
                current.append(character)
            }
        }
        var index = 0
        func parseObject() -> Node {
            var map: [String: Node] = [:]
            while index < tokens.count {
                let key = tokens[index]
                index += 1
                if key == "{" {
                    continue
                }
                if key == "}" {
                    break
                }
                if index < tokens.count, tokens[index] == "{" {
                    index += 1
                    map[key] = parseObject()
                } else if index < tokens.count {
                    map[key] = .string(tokens[index])
                    index += 1
                }
            }
            return .object(map)
        }
        return parseObject()
    }
}
