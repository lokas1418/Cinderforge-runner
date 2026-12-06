import SwiftUI

struct CoverArt: View {
    var appID: UInt32
    var width: CGFloat = ForgeTheme.coverWidth
    var height: CGFloat = ForgeTheme.coverHeight
    var corner: CGFloat = 10

    var body: some View {
        AsyncImage(url: SteamCDN.libraryCapsuleURL(appID: appID)) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .scaledToFill()
            case .failure:
                AsyncImage(url: SteamCDN.headerImageURL(appID: appID)) { fallback in
                    switch fallback {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        placeholder
                    }
                }
            case .empty:
                placeholder
                    .overlay(ProgressView().tint(ForgeTheme.ember))
            @unknown default:
                placeholder
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }

    private var placeholder: some View {
        LinearGradient(
            colors: [ForgeTheme.elevated, ForgeTheme.surface],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

struct HeroArt: View {
    var appID: UInt32

    var body: some View {
        AsyncImage(url: SteamCDN.libraryHeroURL(appID: appID)) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                AsyncImage(url: SteamCDN.headerImageURL(appID: appID)) { fallback in
                    switch fallback {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        ForgeTheme.elevated
                    }
                }
            }
        }
    }
}

struct CompatibilityBadge: View {
    var status: CompatibilityStatus

    var body: some View {
        Text(status.shortBadge)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundStyle(ForgeTheme.cream)
            .background(color.opacity(0.85), in: Capsule())
    }

    private var color: Color {
        switch status {
        case .dx9to11Likely:
            return ForgeTheme.ok
        case .dx12, .vulkan:
            return ForgeTheme.warn
        case .antiCheatBlocked:
            return ForgeTheme.danger
        case .nativeLinux:
            return Color.blue
        case .unknown:
            return ForgeTheme.muted
        }
    }
}
