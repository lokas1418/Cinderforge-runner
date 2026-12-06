import SwiftUI

/// Ember-on-near-black palette for the big-picture launcher.
enum ForgeTheme {
    static let background = Color(red: 0.043, green: 0.043, blue: 0.051)
    static let surface = Color(red: 0.102, green: 0.090, blue: 0.086)
    static let elevated = Color(red: 0.145, green: 0.118, blue: 0.102)
    static let hairline = Color.white.opacity(0.08)
    static let ember = Color(red: 0.910, green: 0.365, blue: 0.016)
    static let emberSoft = Color(red: 1.0, green: 0.45, blue: 0.14)
    static let cream = Color(red: 0.957, green: 0.929, blue: 0.894)
    static let muted = Color(red: 0.659, green: 0.596, blue: 0.533)
    static let ok = Color(red: 0.47, green: 0.78, blue: 0.42)
    static let warn = Color(red: 0.95, green: 0.72, blue: 0.22)
    static let danger = Color(red: 0.90, green: 0.28, blue: 0.22)

    static let sidebarWidth: CGFloat = 268
    static let coverWidth: CGFloat = 180
    static let coverHeight: CGFloat = 270
}

enum SidebarRoute: String, Hashable, CaseIterable, Identifiable, Sendable {
    case library
    case downloads
    case importGames
    case graphics
    case diagnostics
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .library:
            return "Library"
        case .downloads:
            return "Downloads"
        case .importGames:
            return "Import"
        case .graphics:
            return "Graphics"
        case .diagnostics:
            return "Diagnostics"
        case .settings:
            return "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .library:
            return "square.grid.2x2.fill"
        case .downloads:
            return "arrow.down.circle.fill"
        case .importGames:
            return "folder.badge.plus"
        case .graphics:
            return "cube.transparent"
        case .diagnostics:
            return "stethoscope"
        case .settings:
            return "gearshape.fill"
        }
    }
}

struct ForgePrimaryButtonStyle: ButtonStyle {
    var enabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(ForgeTheme.cream)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(enabled ? ForgeTheme.ember : ForgeTheme.elevated)
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct ForgeSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(ForgeTheme.cream)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(ForgeTheme.hairline, lineWidth: 1)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(ForgeTheme.elevated)
                    )
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}
