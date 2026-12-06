import SwiftUI

struct LibraryHomeView: View {
    @Bindable var session: AppSession

    private let columns = [
        GridItem(.adaptive(minimum: ForgeTheme.coverWidth, maximum: 220), spacing: 18, alignment: .top),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if let featured = session.featured {
                        hero(featured)
                    } else {
                        emptyHero
                    }
                    libraryGrid
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 40)
            }
            .background(ForgeTheme.background)
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await session.refreshLibrary() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(session.isRefreshing || !session.signedIn)
                }
            }
            .navigationDestination(for: OwnedGame.self) { game in
                GameDetailView(session: session, game: game)
            }
            .task {
                if session.signedIn && session.games.isEmpty {
                    await session.refreshLibrary()
                }
            }
        }
    }

    private func hero(_ game: OwnedGame) -> some View {
        ZStack(alignment: .bottomLeading) {
            HeroArt(appID: game.appID)
                .frame(maxWidth: .infinity, minHeight: 280, maxHeight: 340)
                .clipped()
            LinearGradient(
                colors: [.clear, ForgeTheme.background.opacity(0.95)],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 12) {
                CompatibilityBadge(status: game.compatibility)
                Text(game.name)
                    .font(.system(size: 40, weight: .bold, design: .serif))
                    .foregroundStyle(ForgeTheme.cream)
                HStack(spacing: 12) {
                    NavigationLink(value: game) {
                        Label(installLabel(game), systemImage: "play.fill")
                    }
                    .buttonStyle(ForgePrimaryButtonStyle())
                    if game.windowsDepotBytes > 0 {
                        Text(StorageBudget.formatBytes(game.windowsDepotBytes))
                            .foregroundStyle(ForgeTheme.muted)
                    }
                }
            }
            .padding(28)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(ForgeTheme.hairline, lineWidth: 1)
        )
    }

    private var emptyHero: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(session.signedIn ? "No games yet" : "Sign in to Steam")
                .font(.system(size: 34, weight: .bold, design: .serif))
                .foregroundStyle(ForgeTheme.cream)
            Text(session.signedIn
                 ? "This account has no owned apps, or the library request failed."
                 : "Cinderforge downloads Windows depots you already own, then hands the exe to the Wine/FEX stub after JIT is enabled.")
                .foregroundStyle(ForgeTheme.muted)
            if !session.signedIn {
                Button("Open Settings") {
                    session.route = .settings
                }
                .buttonStyle(ForgePrimaryButtonStyle())
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var libraryGrid: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("COLLECTION")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(ForgeTheme.muted)
            if session.games.isEmpty {
                ContentUnavailableView(
                    session.signedIn ? "Library empty" : "Sign in for cover art",
                    systemImage: "square.stack.3d.up.slash",
                    description: Text("Owned games appear here with Steam library_600x900 capsule art.")
                )
                .foregroundStyle(ForgeTheme.muted)
            } else {
                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(Array(session.games.enumerated()), id: \.element.id) { index, game in
                        NavigationLink(value: game) {
                            VStack(alignment: .leading, spacing: 8) {
                                ZStack(alignment: .topTrailing) {
                                    CoverArt(appID: game.appID)
                                    CompatibilityBadge(status: game.compatibility)
                                        .padding(8)
                                }
                                Text(game.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(ForgeTheme.cream)
                                    .lineLimit(2)
                                    .frame(width: ForgeTheme.coverWidth, alignment: .leading)
                            }
                        }
                        .buttonStyle(.plain)
                        .controllerFocusRing(session.controller.isContentFocused(index))
                    }
                }
            }
        }
    }

    private func installLabel(_ game: OwnedGame) -> String {
        if GameInstallStore.isInstalled(appID: game.appID) {
            return "Play"
        }
        switch session.downloads.state(for: game.appID) {
        case .downloading:
            return "Installing…"
        case .paused:
            return "Resume"
        case .completed:
            return "Play"
        default:
            return "Install"
        }
    }
}
