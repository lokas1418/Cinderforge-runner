import SwiftUI

struct DiagnosticsView: View {
    @Bindable var session: AppSession
    @State private var shareURL: URL?
    @State private var exportError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        JITStatusPill(status: session.jit.status, compact: false)
                        Spacer()
                        if session.previousSessionCrashed {
                            Text("Last session crashed")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(ForgeTheme.danger.opacity(0.2), in: Capsule())
                                .foregroundStyle(ForgeTheme.danger)
                        }
                    }
                    statusCard
                    actions
                    sessionsCard
                    captureCard
                    notes
                }
                .padding(28)
            }
            .background(ForgeTheme.background)
            .navigationTitle("Diagnostics")
            .sheet(item: $shareURL) { url in
                ShareSheet(items: [url])
            }
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(headline)
                .font(.system(.largeTitle, design: .serif).bold())
                .foregroundStyle(statusColor)
            LabeledContent("CS_DEBUGGED", value: cf_jit_cs_debugged() ? "set" : "clear")
            LabeledContent("Debugger attached", value: cf_jit_debugger_attached() ? "yes" : "no")
            LabeledContent("StikDebug installed", value: session.jit.stikDebugInstalled ? "yes" : "unknown / no")
            LabeledContent("Thermal", value: PerformanceRecorder.thermalLabel(ProcessInfo.processInfo.thermalState))
            LabeledContent("Available memory", value: StorageBudget.formatBytes(cf_available_memory()))
            if session.jit.lastResult != 0 {
                LabeledContent("Probe result", value: String(session.jit.lastResult))
            }
            if let error = session.jit.lastError {
                Text(error).foregroundStyle(ForgeTheme.danger)
            }
            if session.jit.isWaiting {
                ProgressView("Waiting for CS_DEBUGGED (90s)…")
                    .tint(ForgeTheme.ember)
            }
        }
        .foregroundStyle(ForgeTheme.cream)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var sessionsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SESSIONS")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(ForgeTheme.muted)
            LabeledContent("Current", value: session.sessionID)
            LabeledContent("Started", value: session.sessionStarted.formatted(date: .omitted, time: .standard))
            LabeledContent("WINEDEBUG", value: SessionLog.wineDefault)
            LabeledContent("Samples", value: "\(session.performance.samples.count) fps/thermal points")
            Text("Wine, FEX, DXMT/Metal, and JIT lines go under Caches/Logs/<session>. MetricKit crash/hang JSON lands in Caches/Logs/metrickit.")
                .font(.footnote)
                .foregroundStyle(ForgeTheme.muted)
        }
        .foregroundStyle(ForgeTheme.cream)
        .padding(20)
        .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var captureCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("CAPTURE")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(ForgeTheme.muted)
            Text("Export a zip of logs, Metal caps, thermal/memory samples, and last-session state. Steam tokens and passwords are never included.")
                .font(.footnote)
                .foregroundStyle(ForgeTheme.muted)
            Button {
                exportBundle()
            } label: {
                Label("Export debug bundle", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(ForgePrimaryButtonStyle())
            if let exportError {
                Text(exportError).foregroundStyle(ForgeTheme.danger)
            }
        }
        .padding(20)
        .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var headline: String {
        switch session.jit.status {
        case .executedOK:
            return "JIT executed OK: 42"
        default:
            return session.jit.status.title
        }
    }

    private var statusColor: Color {
        switch session.jit.status {
        case .executedOK:
            return ForgeTheme.ok
        case .attached:
            return ForgeTheme.emberSoft
        case .failed, .noDebugger:
            return ForgeTheme.danger
        case .noJIT:
            return ForgeTheme.muted
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                Task { await session.jit.enableViaStikDebug() }
            } label: {
                Label("Enable JIT via StikDebug", systemImage: "bolt.horizontal.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(ForgePrimaryButtonStyle())
            .disabled(session.jit.isWaiting)

            Button {
                session.jit.runProbe()
                SessionLog.append(
                    sessionID: session.sessionID,
                    file: "jit.log",
                    line: "probe status=\(session.jit.status.rawValue) result=\(session.jit.lastResult)"
                )
            } label: {
                Label("Run return-42 probe", systemImage: "hammer")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(ForgeSecondaryButtonStyle())
            .disabled(session.jit.isWaiting)

            Button("Refresh flags") {
                session.jit.refreshFlags()
            }
            .foregroundStyle(ForgeTheme.muted)
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Play is gated on this page")
                .font(.headline)
                .foregroundStyle(ForgeTheme.cream)
            Text("After StikDebug attaches with cinderforge-jit.js and LocalDevVPN is connected, tap Run return-42 probe. Then Library → Play can hand the exe to the Wine/FEX stub.")
                .foregroundStyle(ForgeTheme.muted)
        }
    }

    private func exportBundle() {
        do {
            let samples = SessionLog.sessionDirectory(id: session.sessionID)
                .appendingPathComponent("performance.json")
            try session.performance.write(to: samples)
            let url = try DebugBundleExporter.buildZip(
                sessionID: session.sessionID,
                jitStatus: session.jit.status.rawValue,
                metal: session.metal,
                lastAppID: session.lastPlayedAppID,
                lastBackend: session.lastBackend,
                previousCrashed: session.previousSessionCrashed,
                samplesURL: samples
            )
            shareURL = url
            exportError = nil
        } catch {
            exportError = "Could not build the debug zip."
            SteamLog.error("debug export failed")
        }
    }
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}
