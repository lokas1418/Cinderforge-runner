import Foundation

/// Per-game WINEDLLOVERRIDES entries. Loader mods (REFramework, BepInEx,
/// ReShade-style) typically need native-before-builtin on the hook DLL.
struct WineDLLOverride: Codable, Equatable, Identifiable, Sendable {
    var dll: String
    /// Wine order string, e.g. `native,builtin` or `builtin`.
    var order: String
    var enabled: Bool

    var id: String { dll.lowercased() }

    var wineClause: String {
        "\(dll)=\(wineOrderToken)"
    }

    var wineOrderToken: String {
        let parts = order.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        let mapped = parts.map { token -> String in
            switch token {
            case "native", "n":
                return "n"
            case "builtin", "b":
                return "b"
            case "disabled", "", " ":
                return ""
            default:
                return String(token.prefix(1))
            }
        }
        return mapped.filter { !$0.isEmpty }.joined(separator: ",")
    }

    static let loaderPresets: [WineDLLOverride] = [
        WineDLLOverride(dll: "dinput8", order: "native,builtin", enabled: true),
        WineDLLOverride(dll: "winhttp", order: "native,builtin", enabled: false),
        WineDLLOverride(dll: "version", order: "native,builtin", enabled: false),
        WineDLLOverride(dll: "d3d11", order: "native,builtin", enabled: false),
        WineDLLOverride(dll: "d3d9", order: "native,builtin", enabled: false),
        WineDLLOverride(dll: "dxgi", order: "native,builtin", enabled: false),
        WineDLLOverride(dll: "winmm", order: "native,builtin", enabled: false),
        WineDLLOverride(dll: "dsound", order: "native,builtin", enabled: false),
    ]

    static func merged(backend: GraphicsBackend, extras: [WineDLLOverride]) -> String {
        var clauses: [String] = []
        let backendClause = RuntimeEnvironment.dllOverrides(for: backend)
        if !backendClause.isEmpty {
            clauses.append(backendClause)
        }
        for extra in extras where extra.enabled && !extra.dll.isEmpty {
            clauses.append(extra.wineClause)
        }
        return clauses.joined(separator: ";")
    }
}
