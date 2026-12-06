import SwiftUI

struct RootSplitView: View {
    @Bindable var session: AppSession

    var body: some View {
        NavigationSplitView {
            SidebarView(session: session)
                .navigationSplitViewColumnWidth(
                    min: 220,
                    ideal: ForgeTheme.sidebarWidth,
                    max: 320
                )
        } detail: {
            Group {
                switch session.route {
                case .library:
                    LibraryHomeView(session: session)
                case .downloads:
                    DownloadQueueView(session: session)
                case .importGames:
                    GameImportPlaceholderView()
                case .graphics:
                    GraphicsStackView(
                        metal: session.metal,
                        jitAttached: session.jit.status == .attached || session.jit.status == .executedOK,
                        probeOK: session.jit.status == .executedOK
                    )
                case .diagnostics:
                    DiagnosticsView(session: session)
                case .settings:
                    SettingsView(session: session)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ForgeTheme.background)
        }
        .navigationSplitViewStyle(.balanced)
        .tint(ForgeTheme.ember)
        .background(ForgeTheme.background)
        .onChange(of: session.scenePhase) { _, phase in
            session.handleScene(phase)
        }
    }
}
