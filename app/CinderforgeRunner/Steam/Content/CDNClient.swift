import Foundation

struct CDNClient {
    var session: URLSession = SteamHTTP.session()
    var servers: [ContentServer] = []

    mutating func prepare() async throws {
        servers = try await ContentServerDirectory.load(session: session)
    }

    func downloadManifest(depotID: UInt32, manifestID: UInt64, code: UInt64) async throws -> Data {
        var lastError: Error = SteamProtocolError.noServers
        for server in servers.prefix(4) {
            let url = SteamCDN.depotManifestURL(
                host: server.host,
                depotID: depotID,
                manifestID: manifestID,
                code: code
            )
            do {
                let (data, response) = try await session.data(from: url)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    continue
                }
                return data
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    func downloadChunk(depotID: UInt32, shaHex: String) async throws -> Data {
        var lastError: Error = SteamProtocolError.noServers
        for server in servers.prefix(4) {
            let url = SteamCDN.depotChunkURL(host: server.host, depotID: depotID, chunkID: shaHex)
            do {
                let (data, response) = try await session.data(from: url)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    continue
                }
                return data
            } catch {
                lastError = error
            }
        }
        throw lastError
    }
}
