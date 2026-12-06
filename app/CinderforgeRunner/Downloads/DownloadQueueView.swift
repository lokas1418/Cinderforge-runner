import SwiftUI

struct DownloadQueueView: View {
    @Bindable var session: AppSession

    var body: some View {
        NavigationStack {
            Group {
                if queue.isEmpty {
                    ContentUnavailableView(
                        "No downloads",
                        systemImage: "arrow.down.circle",
                        description: Text("Install from a game's detail page. Chunks resume from Documents/Games/<appid>/.cinderforge-journal.json.")
                    )
                } else {
                    List {
                        ForEach(queue, id: \.0) { appID, state in
                            queueRow(appID: appID, state: state)
                                .listRowBackground(ForgeTheme.surface)
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(ForgeTheme.background)
            .navigationTitle("Downloads")
        }
    }

    private var queue: [(UInt32, DownloadState)] {
        session.downloads.states.keys.sorted().compactMap { appID in
            let state = session.downloads.state(for: appID)
            switch state {
            case .idle:
                return nil
            default:
                return (appID, state)
            }
        }
    }

    private func queueRow(appID: UInt32, state: DownloadState) -> some View {
        HStack(spacing: 16) {
            CoverArt(appID: appID, width: 54, height: 81, corner: 6)
            VStack(alignment: .leading, spacing: 6) {
                Text(session.games.first { $0.appID == appID }?.name ?? "App \(appID)")
                    .font(.headline)
                    .foregroundStyle(ForgeTheme.cream)
                switch state {
                case .downloading(let fraction, let bytes, let total):
                    ProgressView(value: fraction).tint(ForgeTheme.ember)
                    Text("\(Int(fraction * 100))% · \(StorageBudget.formatBytes(bytes)) / \(StorageBudget.formatBytes(total))")
                        .font(.caption)
                        .foregroundStyle(ForgeTheme.muted)
                case .paused(let fraction):
                    ProgressView(value: fraction)
                    Text("Paused").font(.caption).foregroundStyle(ForgeTheme.muted)
                case .checkingSpace:
                    Text("Checking space…").foregroundStyle(ForgeTheme.muted)
                case .failed(let message):
                    Text(message).foregroundStyle(ForgeTheme.danger)
                case .completed:
                    Text("Ready to play").foregroundStyle(ForgeTheme.ok)
                case .idle:
                    EmptyView()
                }
            }
            Spacer()
            VStack {
                switch state {
                case .downloading:
                    Button("Pause") { session.downloads.pause(appID: appID) }
                case .paused:
                    Button("Resume") {
                        Task { try? await session.downloads.resume(appID: appID) }
                    }
                case .failed, .completed:
                    Button("Open") { session.selectedGameID = appID; session.route = .library }
                default:
                    EmptyView()
                }
            }
            .buttonStyle(ForgeSecondaryButtonStyle())
        }
        .padding(.vertical, 8)
    }
}
