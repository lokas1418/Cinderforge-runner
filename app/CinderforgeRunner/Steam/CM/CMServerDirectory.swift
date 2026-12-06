import Foundation

struct SteamCMEndpoint: Equatable, Sendable {
    var endpoint: String
    var url: URL
}

enum CMServerDirectory {
    static func load(session: URLSession, cellID: UInt32 = 0) async throws -> [SteamCMEndpoint] {
        var components = URLComponents(string: "https://api.steampowered.com/ISteamDirectory/GetCMListForConnect/v1/")
        components?.queryItems = [
            URLQueryItem(name: "cellid", value: String(cellID)),
            URLQueryItem(name: "maxcount", value: "20"),
        ]
        guard let url = components?.url else {
            throw SteamProtocolError.noServers
        }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SteamProtocolError.noServers
        }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        let responseBody = json["response"] as? [String: Any] ?? json
        let list = responseBody["serverlist"] as? [[String: Any]] ?? []
        var endpoints: [SteamCMEndpoint] = []
        for item in list {
            let type = stringValue(item["type"]) ?? ""
            let endpoint = stringValue(item["endpoint"]) ?? ""
            guard type == "websockets" || type == "china", !endpoint.isEmpty else {
                continue
            }
            if let url = websocketURL(endpoint: endpoint) {
                endpoints.append(SteamCMEndpoint(endpoint: endpoint, url: url))
            }
        }
        if endpoints.isEmpty {
            throw SteamProtocolError.noServers
        }
        return endpoints
    }

    static func websocketURL(endpoint: String) -> URL? {
        let trimmed = endpoint.replacingOccurrences(of: "wss://", with: "")
        var components = URLComponents()
        components.scheme = "wss"
        if let slash = trimmed.firstIndex(of: "/") {
            let hostPort = String(trimmed[..<slash])
            applyHostPort(&components, hostPort)
            components.path = String(trimmed[slash...])
        } else {
            applyHostPort(&components, trimmed)
            components.path = "/cmsocket/"
        }
        return components.url
    }

    private static func applyHostPort(_ components: inout URLComponents, _ hostPort: String) {
        if let colon = hostPort.lastIndex(of: ":"), let port = Int(hostPort[hostPort.index(after: colon)...]) {
            components.host = String(hostPort[..<colon])
            components.port = port
        } else {
            components.host = hostPort
        }
    }
}

struct ContentServer: Equatable, Sendable {
    var host: String
    var httpsPort: Int
}

enum ContentServerDirectory {
    static func load(session: URLSession, cellID: UInt32 = 0) async throws -> [ContentServer] {
        var components = URLComponents(string: "https://api.steampowered.com/IContentServerDirectoryService/GetServersForSteamPipe/v1/")
        components?.queryItems = [URLQueryItem(name: "cell_id", value: String(cellID))]
        guard let url = components?.url else {
            throw SteamProtocolError.noServers
        }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SteamProtocolError.noServers
        }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        let body = json["response"] as? [String: Any] ?? json
        let servers = body["servers"] as? [[String: Any]] ?? []
        var result: [ContentServer] = []
        for item in servers {
            let host = stringValue(item["vhost"]) ?? stringValue(item["host"]) ?? ""
            guard !host.isEmpty else {
                continue
            }
            let https = intValue(item["https_port"]) ?? 443
            result.append(ContentServer(host: host, httpsPort: https))
        }
        if result.isEmpty {
            result = [ContentServer(host: "fastly.cdn.steampipe.steamcontent.com", httpsPort: 443)]
        }
        return result
    }
}
