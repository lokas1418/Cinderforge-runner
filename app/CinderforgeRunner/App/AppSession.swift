import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class AppSession {
    let jit: JITController
    let auth: SteamAuthClient
    let libraryService: SteamOwnedLibraryService
    let downloads: SteamDownloadManager
    let performance = PerformanceRecorder()
    var metal: MetalCapabilities
    var games: [OwnedGame] = []
    var route: SidebarRoute = .library
    var selectedGameID: UInt32?
    var libraryError: String?
    var isRefreshing = false
    var sessionID: String
    var sessionStarted: Date
    var previousSessionCrashed: Bool
    var lastPlayedAppID: UInt32?
    var lastBackend: String?
    var scenePhase: ScenePhase = .active
    var controller = ControllerFocusEngine()
    private var marker: LastSessionMarker

    init(
        jit: JITController = JITController(),
        auth: SteamAuthClient = SteamAuthClient(store: KeychainTokenStore()),
        libraryService: SteamOwnedLibraryService = SteamOwnedLibraryService(),
        downloads: SteamDownloadManager = SteamDownloadManager()
    ) {
        self.jit = jit
        self.auth = auth
        self.libraryService = libraryService
        self.downloads = downloads
        self.metal = MetalCapabilities.probe()
        let started = LastSessionMarker.begin(jitStatus: jit.status.rawValue)
        self.marker = started.marker
        self.sessionID = started.marker.sessionID
        self.sessionStarted = started.marker.startedAt
        self.previousSessionCrashed = started.previousCrashed
        self.lastPlayedAppID = started.marker.lastAppID
        self.lastBackend = started.marker.lastBackend
        libraryService.tokens = auth.tokens
        downloads.tokens = auth.tokens
    }

    var selectedGame: OwnedGame? {
        games.first { $0.appID == selectedGameID } ?? games.first
    }

    var featured: OwnedGame? {
        games.max(by: { $0.playtimeMinutes < $1.playtimeMinutes }) ?? games.first
    }

    var signedIn: Bool {
        if case .signedIn = auth.phase {
            return true
        }
        return false
    }

    func bootstrap() async {
        MetricKitSubscriber.shared.start()
        controller.start()
        jit.refreshFlags()
        metal = MetalCapabilities.probe()
        syncTokens()
        SessionLog.append(sessionID: sessionID, file: "session.log", line: "boot gpu=\(metal.gpuFamily) crashed=\(previousSessionCrashed)")
        let preflight = GraphicsPreflight.run(
            metal: metal,
            jitAttached: jit.status == .attached || jit.status == .executedOK,
            probeOK: jit.status == .executedOK,
            profile: .default
        )
        for item in preflight {
            SessionLog.append(
                sessionID: sessionID,
                file: "session.log",
                line: "preflight \(item.id)=\(item.severity.rawValue) \(item.title)"
            )
        }
        if previousSessionCrashed, let appID = lastPlayedAppID, lastBackend != nil {
            let tuned = GraphicsProfile.applyCrashAutotune(appID: appID)
            SessionLog.append(
                sessionID: sessionID,
                file: "session.log",
                line: "crash autotune app=\(appID) scale=\(tuned.resolutionScale) fps=\(tuned.fpsCap)"
            )
        }
        if signedIn {
            await refreshLibrary()
        }
    }

    func syncTokens() {
        libraryService.tokens = auth.tokens
        downloads.tokens = auth.tokens
    }

    func refreshLibrary() async {
        syncTokens()
        guard signedIn else {
            games = []
            return
        }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            games = try await libraryService.refreshOwnedGames()
            libraryError = nil
        } catch {
            libraryError = "Could not load the owned library."
            SteamLog.error("library refresh failed")
        }
    }

    func handleScene(_ phase: ScenePhase) {
        scenePhase = phase
        switch phase {
        case .background, .inactive:
            marker.markClean()
        case .active:
            break
        @unknown default:
            break
        }
    }

    func recordPlay(appID: UInt32, backend: GraphicsBackend) {
        lastPlayedAppID = appID
        lastBackend = backend.rawValue
        marker.lastAppID = appID
        marker.lastBackend = backend.rawValue
        marker.save()
        SessionLog.append(sessionID: sessionID, file: "session.log", line: "play app=\(appID) backend=\(backend.rawValue)")
    }
}
