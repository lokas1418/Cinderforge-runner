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
        .safeAreaInset(edge: .bottom) {
            ControllerChromeBar(engine: session.controller)
        }
        .onChange(of: session.scenePhase) { _, phase in
            session.handleScene(phase)
        }
        .onChange(of: session.controller.selectPressed) { _, _ in
            session.controller.consumeButtons(session: session)
        }
        .onChange(of: session.controller.backPressed) { _, _ in
            session.controller.consumeButtons(session: session)
        }
        .onChange(of: session.controller.shoulderDelta) { _, _ in
            session.controller.consumeButtons(session: session)
        }
        .onChange(of: session.controller.dpadX) { _, _ in
            session.controller.consumeDpad(session: session)
        }
        .onChange(of: session.controller.dpadY) { _, _ in
            session.controller.consumeDpad(session: session)
        }
    }
}
