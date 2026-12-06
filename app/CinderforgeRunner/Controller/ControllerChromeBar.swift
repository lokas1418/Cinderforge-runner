import SwiftUI

struct ControllerChromeBar: View {
    var engine: ControllerFocusEngine

    var body: some View {
        if engine.isConnected {
            HStack(spacing: 22) {
                Label(engine.kind.label, systemImage: "gamecontroller.fill")
                    .foregroundStyle(ForgeTheme.cream)
                Spacer()
                glyph(engine.kind.selectSymbol, engine.kind.selectGlyph, "Select")
                glyph(engine.kind.backSymbol, engine.kind.backGlyph, "Back")
                Text("\(engine.kind.shoulderLeft)/\(engine.kind.shoulderRight) sections")
                    .foregroundStyle(ForgeTheme.muted)
            }
            .font(.headline)
            .padding(.horizontal, 28)
            .padding(.vertical, 14)
            .background(ForgeTheme.surface.opacity(0.94))
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(ForgeTheme.ember.opacity(0.45))
                    .frame(height: 1)
            }
        }
    }

    private func glyph(_ symbol: String, _ text: String, _ label: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
            Text("\(text) \(label)")
        }
        .foregroundStyle(ForgeTheme.cream)
    }
}

struct ControllerFocusRing: ViewModifier {
    var active: Bool

    func body(content: Content) -> some View {
        content
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(ForgeTheme.ember, lineWidth: active ? 3 : 0)
                    .shadow(color: ForgeTheme.ember.opacity(active ? 0.55 : 0), radius: 10)
            )
            .scaleEffect(active ? 1.02 : 1)
            .animation(.easeOut(duration: 0.12), value: active)
    }
}

extension View {
    func controllerFocusRing(_ active: Bool) -> some View {
        modifier(ControllerFocusRing(active: active))
    }
}
