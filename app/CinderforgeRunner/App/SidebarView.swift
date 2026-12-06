import SwiftUI

struct SidebarView: View {
    @Bindable var session: AppSession

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                EmberMark()
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("CINDERFORGE")
                        .font(.system(.headline, design: .serif).weight(.bold))
                        .foregroundStyle(ForgeTheme.cream)
                    Text(accountLabel)
                        .font(.caption)
                        .foregroundStyle(ForgeTheme.muted)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 24)

            ForEach(Array(SidebarRoute.allCases.enumerated()), id: \.element) { index, route in
                Button {
                    session.route = route
                    session.controller.sidebarIndex = index
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: route.systemImage)
                            .frame(width: 22)
                        Text(route.title)
                        Spacer()
                        if route == .downloads {
                            downloadBadge
                        }
                    }
                    .font(.headline)
                    .foregroundStyle(session.route == route ? ForgeTheme.cream : ForgeTheme.muted)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(session.route == route ? ForgeTheme.ember.opacity(0.22) : Color.clear)
                    )
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
                .controllerFocusRing(session.controller.isSidebarFocused(index))
            }

            Spacer()

            Button {
                session.route = .diagnostics
            } label: {
                HStack {
                    JITStatusPill(status: session.jit.status, compact: false)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(ForgeTheme.muted)
                        .font(.caption.weight(.bold))
                }
                .padding(12)
            }
            .buttonStyle(.plain)
        }
        .background(ForgeTheme.surface)
    }

    private var accountLabel: String {
        if case .signedIn(let name) = session.auth.phase {
            return name
        }
        return "Not signed in"
    }

    @ViewBuilder
    private var downloadBadge: some View {
        let active = session.downloads.states.values.filter {
            if case .downloading = $0 { return true }
            return false
        }.count
        if active > 0 {
            Text("\(active)")
                .font(.caption2.weight(.bold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(ForgeTheme.ember, in: Capsule())
                .foregroundStyle(ForgeTheme.cream)
        }
    }
}

struct EmberMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(ForgeTheme.ember)
            Image(systemName: "flame.fill")
                .foregroundStyle(ForgeTheme.cream)
        }
    }
}
