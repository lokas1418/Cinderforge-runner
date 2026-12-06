import SwiftUI

@main
struct CinderforgeRunnerApp: App {
    @State private var session = AppSession()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootSplitView(session: session)
                .preferredColorScheme(.dark)
                .onOpenURL { _ in
                    session.jit.refreshFlags()
                }
                .task {
                    await session.bootstrap()
                }
                .onChange(of: scenePhase) { _, phase in
                    session.scenePhase = phase
                    session.handleScene(phase)
                }
        }
    }
}
