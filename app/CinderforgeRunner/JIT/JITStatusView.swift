import SwiftUI
import UIKit

struct JITStatusView: View {
    @Bindable var jit: JITController

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    statusCard
                    actions
                    notes
                }
                .padding(24)
            }
            .navigationTitle("JIT PoC")
            .background(Color(.systemGroupedBackground))
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(statusHeadline)
                .font(.largeTitle.bold())
                .foregroundStyle(statusColor)
            LabeledContent("CS_DEBUGGED", value: cf_jit_cs_debugged() ? "set" : "clear")
            LabeledContent("Debugger attached", value: cf_jit_debugger_attached() ? "yes" : "no")
            LabeledContent("StikDebug installed", value: jit.stikDebugInstalled ? "yes" : "unknown / no")
            if jit.lastResult != 0 {
                LabeledContent("Probe result", value: String(jit.lastResult))
            }
            if let error = jit.lastError {
                Text(error)
                    .foregroundStyle(.red)
            }
            if jit.isWaiting {
                ProgressView("Waiting for CS_DEBUGGED (90s)…")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }

    private var statusHeadline: String {
        switch jit.status {
        case .executedOK:
            return "JIT executed OK: 42"
        default:
            return jit.status.title
        }
    }

    private var statusColor: Color {
        switch jit.status {
        case .executedOK:
            return .green
        case .attached:
            return .orange
        case .failed, .noDebugger:
            return .red
        case .noJIT:
            return .secondary
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                Task { await jit.enableViaStikDebug() }
            } label: {
                Label("Enable JIT via StikDebug", systemImage: "bolt.horizontal.circle.fill")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(jit.isWaiting)

            Button {
                jit.runProbe()
            } label: {
                Label("Run return-42 probe", systemImage: "hammer")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(jit.isWaiting)

            Button("Refresh flags") {
                jit.refreshFlags()
            }
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What success looks like")
                .font(.headline)
            Text("After StikDebug attaches with cinderforge-jit.js and LocalDevVPN is connected, tap Run return-42 probe. The headline must read “JIT executed OK: 42”.")
                .foregroundStyle(.secondary)
            Text("Do not tap the probe before CS_DEBUGGED is set. An unanswered brk #0xf00d crashes the process; a SIGTRAP fallback is installed, but a live script is required on TXM (every iPadOS 27 device except iPad8,11 / iPad8,12). An M5 iPad Pro is TXM.")
                .foregroundStyle(.secondary)
        }
    }
}
