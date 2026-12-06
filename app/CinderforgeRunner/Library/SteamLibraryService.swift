import Foundation

@MainActor
protocol SteamLibraryService: AnyObject {
    func refreshOwnedGames() async throws -> [OwnedGame]
}

@MainActor
final class SteamOwnedLibraryService: SteamLibraryService {
    private let session: URLSession
    var tokens: SteamTokens?

    init(session: URLSession = SteamHTTP.session()) {
        self.session = session
    }

    func refreshOwnedGames() async throws -> [OwnedGame] {
        guard let tokens else {
            throw DownloadError.notSignedIn
        }
        var components = URLComponents(
            url: URL(string: "https://api.steampowered.com/IPlayerService/GetOwnedGames/v1/")!,
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [
            URLQueryItem(name: "access_token", value: tokens.accessToken),
            URLQueryItem(name: "steamid", value: String(tokens.steamID)),
            URLQueryItem(name: "include_appinfo", value: "1"),
            URLQueryItem(name: "include_played_free_games", value: "1"),
        ]
        guard let url = components?.url else {
            throw SteamAuthError.network
        }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SteamAuthError.network
        }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        let body = json["response"] as? [String: Any] ?? [:]
        let games = body["games"] as? [[String: Any]] ?? []
        return games.compactMap { item in
            let appID = UInt32(uint64Value(item["appid"]))
            guard appID != 0 else {
                return nil
            }
            let name = stringValue(item["name"]) ?? "App \(appID)"
            let playtime = UInt32(uint64Value(item["playtime_forever"]))
            return OwnedGame(
                appID: appID,
                name: name,
                playtimeMinutes: playtime,
                windowsDepotBytes: 0,
                compatibility: CompatibilityClassifier.classify(name: name, tags: [], launchAPI: nil),
                headerImagePath: SteamCDN.headerImageURL(appID: appID).absoluteString,
                executableRelativePath: ""
            )
        }
        .sorted { lhs, rhs in
            if lhs.playtimeMinutes == rhs.playtimeMinutes {
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
            return lhs.playtimeMinutes > rhs.playtimeMinutes
        }
    }
}

@MainActor
final class MockSteamLibraryService: SteamLibraryService {
    func refreshOwnedGames() async throws -> [OwnedGame] {
        MockSteamLibraryService.sampleGames
    }

    static let sampleGames: [OwnedGame] = [
        OwnedGame(
            appID: 620,
            name: "Portal 2",
            playtimeMinutes: 1800,
            windowsDepotBytes: 8_000_000_000,
            compatibility: CompatibilityClassifier.classify(name: "Portal 2", tags: ["Direct3D 9"], launchAPI: "d3d9"),
            headerImagePath: SteamCDN.headerImageURL(appID: 620).absoluteString,
            executableRelativePath: "portal2.exe"
        ),
        OwnedGame(
            appID: 524220,
            name: "NieR:Automata",
            playtimeMinutes: 600,
            windowsDepotBytes: 45_000_000_000,
            compatibility: CompatibilityClassifier.classify(name: "NieR:Automata", tags: ["Direct3D 11"], launchAPI: "d3d11"),
            headerImagePath: SteamCDN.headerImageURL(appID: 524220).absoluteString,
            executableRelativePath: ""
        ),
        OwnedGame(
            appID: 1174180,
            name: "Red Dead Redemption 2",
            playtimeMinutes: 120,
            windowsDepotBytes: 120_000_000_000,
            compatibility: CompatibilityClassifier.classify(
                name: "Red Dead Redemption 2",
                tags: ["Direct3D 12"],
                launchAPI: "d3d12"
            ),
            headerImagePath: SteamCDN.headerImageURL(appID: 1174180).absoluteString,
            executableRelativePath: ""
        ),
        OwnedGame(
            appID: 730,
            name: "Counter-Strike 2",
            playtimeMinutes: 40,
            windowsDepotBytes: 30_000_000_000,
            compatibility: CompatibilityClassifier.classify(
                name: "Counter-Strike 2",
                tags: ["VAC", "anticheat"],
                launchAPI: "vulkan"
            ),
            headerImagePath: SteamCDN.headerImageURL(appID: 730).absoluteString,
            executableRelativePath: ""
        ),
        OwnedGame(
            appID: 1145360,
            name: "Hades",
            playtimeMinutes: 900,
            windowsDepotBytes: 3_000_000_000,
            compatibility: CompatibilityClassifier.classify(name: "Hades", tags: ["Direct3D 11"], launchAPI: "d3d11"),
            headerImagePath: SteamCDN.headerImageURL(appID: 1145360).absoluteString,
            executableRelativePath: ""
        ),
    ]
}
