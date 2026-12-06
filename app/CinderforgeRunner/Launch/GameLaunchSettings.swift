import Foundation

enum GameResolution: String, Codable, CaseIterable, Identifiable, Sendable {
    case native
    case p720
    case p1080
    case p1440

    var id: String { rawValue }

    var label: String {
        switch self {
        case .native:
            return "Native display"
        case .p720:
            return "1280×720"
        case .p1080:
            return "1920×1080"
        case .p1440:
            return "2560×1440"
        }
    }
}

struct GameLaunchSettings: Codable, Equatable, Sendable {
    var resolution: GameResolution
    var fpsCap: Int
    var dxmtAsync: Bool
    var dxmtMetalHUD: Bool
    var dxmtStrict: Bool

    static let `default` = GameLaunchSettings(
        resolution: .native,
        fpsCap: 60,
        dxmtAsync: true,
        dxmtMetalHUD: false,
        dxmtStrict: false
    )

    static let fpsChoices = [0, 30, 40, 60, 120]

    static func load(appID: UInt32) -> GameLaunchSettings {
        let key = "game-settings-\(appID)"
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(GameLaunchSettings.self, from: data) else {
            return .default
        }
        return decoded
    }

    func save(appID: UInt32) {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: "game-settings-\(appID)")
        }
    }
}
