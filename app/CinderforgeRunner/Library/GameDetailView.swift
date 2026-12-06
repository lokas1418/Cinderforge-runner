import SwiftUI

struct GameDetailView: View {
    @Bindable var session: AppSession
    var game: OwnedGame
    @State private var settings = GameLaunchSettings.default
    @State private var graphics = GraphicsProfile.default
    @State private var alert: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                ZStack(alignment: .bottomLeading) {
                    HeroArt(appID: game.appID)
                        .frame(maxWidth: .infinity, minHeight: 260, maxHeight: 320)
                        .clipped()
                    LinearGradient(
                        colors: [.clear, ForgeTheme.background],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    HStack(alignment: .bottom, spacing: 20) {
                        CoverArt(appID: game.appID, width: 140, height: 210)
                        VStack(alignment: .leading, spacing: 10) {
                            CompatibilityBadge(status: game.compatibility)
                            Text(game.name)
                                .font(.system(size: 36, weight: .bold, design: .serif))
                                .foregroundStyle(ForgeTheme.cream)
                            Text("App \(game.appID)  ·  \(sizeLabel)")
                                .foregroundStyle(ForgeTheme.muted)
                            actionRow
                        }
                    }
                    .padding(24)
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                progressSection
                settingsSection
                notes
            }
            .padding(28)
        }
        .background(ForgeTheme.background)
        .navigationTitle(game.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            settings = GameLaunchSettings.load(appID: game.appID)
            graphics = GraphicsProfile.load(appID: game.appID)
            let allowed = GraphicsProfile.allowedBackends(
                for: graphics.detectedAPI,
                arch: graphics.guestArch
            )
            if !allowed.contains(graphics.backend), let first = allowed.first {
                graphics.backend = first
                graphics.save(appID: game.appID)
            }
        }
        .alert("Cinderforge", isPresented: Binding(
            get: { alert != nil },
            set: { if !$0 { alert = nil } }
        )) {
            Button("OK", role: .cancel) { alert = nil }
        } message: {
            Text(alert ?? "")
        }
    }

    private var sizeLabel: String {
        if game.windowsDepotBytes > 0 {
            return StorageBudget.formatBytes(game.windowsDepotBytes) + " Windows depot"
        }
        return "Size from PICS at install"
    }

    private var actionRow: some View {
        HStack(spacing: 12) {
            Button {
                Task { await primaryAction() }
            } label: {
                Label(primaryTitle, systemImage: primaryIcon)
            }
            .buttonStyle(ForgePrimaryButtonStyle(enabled: primaryEnabled))
            .disabled(!primaryEnabled)

            if case .downloading = session.downloads.state(for: game.appID) {
                Button("Pause") {
                    session.downloads.pause(appID: game.appID)
                }
                .buttonStyle(ForgeSecondaryButtonStyle())
            }
            if case .paused = session.downloads.state(for: game.appID) {
                Button("Cancel", role: .destructive) {
                    session.downloads.cancel(appID: game.appID)
                }
                .buttonStyle(ForgeSecondaryButtonStyle())
            }
            NavigationLink {
                GameModsView(appID: game.appID, gameName: game.name)
            } label: {
                Label("Mods", systemImage: "puzzlepiece.extension")
            }
            .buttonStyle(ForgeSecondaryButtonStyle())
        }
    }

    @ViewBuilder
    private var progressSection: some View {
        switch session.downloads.state(for: game.appID) {
        case .checkingSpace:
            ProgressView("Checking free space…")
                .tint(ForgeTheme.ember)
        case .downloading(let fraction, let bytes, let total):
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: fraction)
                    .tint(ForgeTheme.ember)
                Text("\(Int(fraction * 100))%  ·  \(StorageBudget.formatBytes(bytes)) of \(StorageBudget.formatBytes(total))")
                    .font(.caption)
                    .foregroundStyle(ForgeTheme.muted)
            }
        case .paused(let fraction):
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: fraction)
                    .tint(ForgeTheme.muted)
                Text("Paused at \(Int(fraction * 100))%")
                    .foregroundStyle(ForgeTheme.muted)
            }
        case .failed(let message):
            Text(message).foregroundStyle(ForgeTheme.danger)
        case .completed, .idle:
            EmptyView()
        }
    }

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("GRAPHICS PROFILE")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(ForgeTheme.muted)
            VStack(alignment: .leading, spacing: 14) {
                LabeledContent("Detected API", value: graphics.detectedAPI.label)
                LabeledContent("Guest arch", value: graphics.guestArch.label)
                Picker("Backend", selection: $graphics.backend) {
                    ForEach(GraphicsProfile.allowedBackends(for: graphics.detectedAPI, arch: graphics.guestArch)) { backend in
                        Text(backend.label).tag(backend)
                    }
                }
                if graphics.backend == .vkd3dMoltenVK {
                    Text("DX12 via vkd3d-proton → MoltenVK is experimental and likely broken on iPadOS (no desktop Vulkan, 5 GB jetsam).")
                        .font(.footnote)
                        .foregroundStyle(ForgeTheme.warn)
                }
                Picker("Resolution", selection: $graphics.resolution) {
                    ForEach(GameResolution.allCases) { value in
                        Text(value.label).tag(value)
                    }
                }
                Picker("Resolution scale", selection: $graphics.resolutionScale) {
                    ForEach(GraphicsProfile.scaleChoices, id: \.self) { value in
                        Text("\(Int(value * 100))%").tag(value)
                    }
                }
                Picker("FPS cap", selection: $graphics.fpsCap) {
                    ForEach(GraphicsProfile.fpsChoices, id: \.self) { value in
                        Text(value == 0 ? "Uncapped" : "\(value) FPS").tag(value)
                    }
                }
                Toggle("Shader cache warm-up", isOn: $graphics.shaderCacheWarmup)
                Toggle("Async compile", isOn: $graphics.asyncCompile)
                Toggle("Hardware TSO", isOn: $graphics.hardwareTSO)
                Toggle("16 KB SMC traps", isOn: $graphics.smcTrap16k)
                Toggle("Stub Steam minidumps", isOn: $graphics.stubMinidumps)
                Toggle("Metal HUD", isOn: $graphics.metalHUD)
                Toggle("DXMT strict validation", isOn: $graphics.dxmtStrict)
                LabeledContent("Metal lib language", value: graphics.metalLibLanguage)
            }
            .pickerStyle(.menu)
            .tint(ForgeTheme.ember)
            .padding(18)
            .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onChange(of: graphics) { _, newValue in
                newValue.save(appID: game.appID)
                settings = GameLaunchSettings(profile: newValue)
                settings.save(appID: game.appID)
            }
        }
    }

    private var notes: some View {
        Text("Install writes owned Windows depots into Documents/Games/\(game.appID). Play hands the exe to the Wine/FEX stub and is gated on JIT. Anti-cheat and DRM stay the publisher's.")
            .font(.footnote)
            .foregroundStyle(ForgeTheme.muted)
    }

    private var primaryTitle: String {
        if GameInstallStore.isInstalled(appID: game.appID) {
            return WineLaunchStub.canLaunch(status: session.jit.status) ? "Play" : "Enable JIT to Play"
        }
        switch session.downloads.state(for: game.appID) {
        case .downloading:
            return "Installing"
        case .paused:
            return "Resume"
        case .completed:
            return WineLaunchStub.canLaunch(status: session.jit.status) ? "Play" : "Enable JIT to Play"
        case .checkingSpace:
            return "Preparing"
        default:
            return session.signedIn ? "Install" : "Sign in to Install"
        }
    }

    private var primaryIcon: String {
        GameInstallStore.isInstalled(appID: game.appID) ? "play.fill" : "arrow.down.circle.fill"
    }

    private var primaryEnabled: Bool {
        if !session.signedIn && !GameInstallStore.isInstalled(appID: game.appID) {
            return false
        }
        if case .downloading = session.downloads.state(for: game.appID) {
            return false
        }
        if case .checkingSpace = session.downloads.state(for: game.appID) {
            return false
        }
        return true
    }

    private func primaryAction() async {
        if GameInstallStore.isInstalled(appID: game.appID) {
            play()
            return
        }
        switch session.downloads.state(for: game.appID) {
        case .paused:
            try? await session.downloads.resume(appID: game.appID)
        case .completed:
            play()
        default:
            do {
                try await session.downloads.start(game: game, destination: .appContainer)
            } catch let DownloadError.insufficientSpace(needed, available) {
                alert = "Needs \(StorageBudget.formatBytes(needed)); \(StorageBudget.formatBytes(available)) free."
            } catch DownloadError.notSignedIn {
                alert = "Sign in with Steam in Settings first."
            } catch {
                alert = "Could not start the download."
            }
        }
    }

    private func play() {
        guard WineLaunchStub.canLaunch(status: session.jit.status) || cf_jit_cs_debugged() else {
            session.route = .diagnostics
            alert = "Enable JIT with StikDebug before Play. Open Diagnostics from the sidebar."
            return
        }
        guard let exe = GameInstallStore.findExecutable(
            appID: game.appID,
            preferredRelative: game.executableRelativePath
        ) ?? session.downloads.lastExecutable[game.appID] else {
            alert = "Installed, but no .exe was found under Documents/Games/\(game.appID)."
            return
        }
        do {
            if let handle = try? FileHandle(forReadingFrom: exe) {
                defer { try? handle.close() }
                let prefix = (try? handle.read(upToCount: 4_000_000)) ?? Data()
                let names = PEImportSniffer.dllNames(from: prefix)
                let arch = PEImportSniffer.machine(from: prefix)
                if PEImportSniffer.looksLikeAntiCheat(dlls: names)
                    || game.compatibility == .antiCheatBlocked {
                    throw WineLaunchError.antiCheatBlocked
                }
                if graphics.detectedAPI == .unknown, !names.isEmpty {
                    graphics = GraphicsProfile.autoDefault(dlls: names, arch: arch)
                    graphics.save(appID: game.appID)
                } else if graphics.guestArch == .unknown, arch != .unknown {
                    graphics.guestArch = arch
                    graphics.wow64HighWindow = arch.isWow64
                    graphics.save(appID: game.appID)
                }
            }
            session.recordPlay(appID: game.appID, backend: graphics.backend)
            try WineLaunchStub.launch(
                WineLaunchRequest(
                    exe: exe,
                    appID: game.appID,
                    profile: graphics,
                    settings: GameLaunchSettings(profile: graphics),
                    padKind: session.controller.kind,
                    touchpadMouse: session.controller.touchpadMouse
                ),
                status: session.jit.status,
                metal: session.metal,
                sessionID: session.sessionID
            )
        } catch WineLaunchError.stubRuntime {
            alert = "Queued \(exe.lastPathComponent) for Wine/FEX via \(graphics.backend.label). The runtime is not linked in this build, so the process was not exec'd."
        } catch WineLaunchError.jitRequired {
            session.route = .diagnostics
            alert = "JIT is required before Play."
        } catch WineLaunchError.preflightFailed(let detail) {
            session.route = .graphics
            alert = detail
        } catch WineLaunchError.missingExecutable {
            alert = "Installed, but no .exe was found under Documents/Games/\(game.appID)."
        } catch WineLaunchError.antiCheatBlocked {
            alert = "Kernel anti-cheat cannot run in Wine. Cinderforge will not bypass it (CodeWeavers, 2026-08-31). Proton's Linux EAC/BattlEye builds do not exist for iPadOS."
        } catch {
            alert = "Launch failed."
        }
    }
}
