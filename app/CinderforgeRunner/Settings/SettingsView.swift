import SwiftUI

struct SettingsView: View {
    @Bindable var session: AppSession

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    SteamLoginView(session: session)
                        .padding(22)
                        .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    storageCard
                    controllerCard
                    legalCard
                }
                .padding(28)
            }
            .background(ForgeTheme.background)
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .status) {
                    Button {
                        session.route = .diagnostics
                    } label: {
                        JITStatusPill(status: session.jit.status)
                    }
                }
            }
        }
    }

    private var storageCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("STORAGE")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(ForgeTheme.muted)
            let budget = StorageBudget.ipadPro1TBEstimate
            LabeledContent("Usable for games", value: StorageBudget.formatBytes(UInt64(max(0, budget.usableForGamesBytes))))
            Text("Installs land in the app container at Documents/Games/<appid>. File Sharing is on so Files.app can show them.")
                .font(.footnote)
                .foregroundStyle(ForgeTheme.muted)
        }
        .padding(22)
        .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .foregroundStyle(ForgeTheme.cream)
    }

    private var controllerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CONTROLLER")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(ForgeTheme.muted)
            LabeledContent("Pad", value: session.controller.connectedName ?? "None")
            Toggle("Rumble (Wine XInput)", isOn: Binding(
                get: { session.controller.rumbleEnabled },
                set: { session.controller.rumbleEnabled = $0 }
            ))
            Toggle("DualSense touchpad as mouse", isOn: Binding(
                get: { session.controller.touchpadMouse },
                set: { session.controller.touchpadMouse = $0 }
            ))
            Text("Launcher: \(session.controller.kind.selectGlyph) select · \(session.controller.kind.backGlyph) back · shoulders change sections. In-game the same pad is mapped to XInput and DInput for Wine.")
                .font(.footnote)
                .foregroundStyle(ForgeTheme.muted)
        }
        .padding(22)
        .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .foregroundStyle(ForgeTheme.cream)
        .tint(ForgeTheme.ember)
    }

    private var legalCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("STEAM / LEGAL")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(ForgeTheme.muted)
            Text("Downloading games this account already owns from Valve's CDN is not piracy. The remaining risk is Steam's subscriber agreement, which expects the official client. See docs/STEAM.md.")
                .foregroundStyle(ForgeTheme.muted)
                .font(.footnote)
        }
        .padding(22)
        .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
