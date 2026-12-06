import SwiftUI

struct JITStatusPill: View {
    var status: JITDisplayStatus
    var compact: Bool = true

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            if !compact {
                Text("JIT")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(ForgeTheme.muted)
            }
            Text(label)
                .font(.caption.weight(.bold))
                .foregroundStyle(ForgeTheme.cream)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(ForgeTheme.elevated, in: Capsule())
        .overlay(Capsule().stroke(ForgeTheme.hairline, lineWidth: 1))
        .accessibilityLabel("JIT \(label)")
    }

    private var label: String {
        switch status {
        case .executedOK:
            return "Ready"
        case .attached:
            return "Attached"
        case .noJIT:
            return "Off"
        case .failed:
            return "Failed"
        case .noDebugger:
            return "No debugger"
        }
    }

    private var color: Color {
        switch status {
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
}
