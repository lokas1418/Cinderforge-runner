import SwiftUI

struct GraphicsStackView: View {
    var metal: MetalCapabilities
    var jitAttached: Bool = cf_jit_cs_debugged()
    var probeOK: Bool = false
    var profile: GraphicsProfile = .default

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    MetalPlaceholderView()
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .frame(minHeight: 240)
                    Text("iPadOS has no kernel GPU driver, no D3DMetal, no Rosetta, and no desktop Vulkan. Translation is userspace onto Metal, inside a ~5 GB jetsam budget.")
                        .foregroundStyle(ForgeTheme.muted)
                    metalCard
                    preflightCard
                    backendCard
                    Text("Per-game overrides live on the game detail page. Auto-defaults come from the exe import table (d3d9 / d3d11 / d3d12 / opengl32). D3D11 wins over D3D12 when both are imported.")
                        .font(.footnote)
                        .foregroundStyle(ForgeTheme.muted)
                }
                .padding(28)
            }
            .background(ForgeTheme.background)
            .navigationTitle("Graphics")
        }
    }

    private var metalCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("METAL AT LAUNCH")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(ForgeTheme.muted)
            LabeledContent("GPU", value: metal.deviceName)
            LabeledContent("Family", value: metal.gpuFamily)
            LabeledContent("Unified memory", value: metal.hasUnifiedMemory ? "yes" : "no")
            LabeledContent("Working set", value: StorageBudget.formatBytes(metal.recommendedWorkingSetBytes))
            LabeledContent("Available to process", value: StorageBudget.formatBytes(metal.availableProcessBytes))
            LabeledContent("Shader cache", value: metal.shaderCacheDirectory)
            LabeledContent("Argument buffers", value: "tier \(metal.argumentBuffersTier)")
            LabeledContent("Host page size", value: "\(metal.hostPageSize) B")
            LabeledContent("Mesh shaders", value: metal.supportsMeshShaders ? "yes (GS/tess via DXMT)" : "no")
            LabeledContent("Metal lib language", value: metal.metalLibLanguage)
            if let warning = metal.warning {
                Text(warning).foregroundStyle(ForgeTheme.warn)
            }
        }
        .foregroundStyle(ForgeTheme.cream)
        .padding(20)
        .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var preflightCard: some View {
        let items = GraphicsPreflight.run(
            metal: metal,
            jitAttached: jitAttached,
            probeOK: probeOK,
            profile: profile
        )
        return VStack(alignment: .leading, spacing: 12) {
            Text("PREFLIGHT")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(ForgeTheme.muted)
            ForEach(items) { item in
                HStack(alignment: .top, spacing: 10) {
                    Text(item.severity == .ok ? "OK" : (item.severity == .warn ? "WARN" : "FAIL"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(severityColor(item.severity))
                        .frame(width: 44, alignment: .leading)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title).font(.headline)
                        Text(item.detail).font(.footnote).foregroundStyle(ForgeTheme.muted)
                    }
                }
            }
        }
        .foregroundStyle(ForgeTheme.cream)
        .padding(20)
        .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var backendCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("BACKENDS")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(ForgeTheme.muted)
            ForEach(GraphicsBackend.allCases) { backend in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(backend.label).font(.headline)
                        Spacer()
                        Text(backend.status.badge)
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(badgeColor(backend.status).opacity(0.2), in: Capsule())
                            .foregroundStyle(badgeColor(backend.status))
                    }
                    Text(backend.covers).font(.subheadline).foregroundStyle(ForgeTheme.emberSoft)
                    Text(backend.detail).font(.footnote).foregroundStyle(ForgeTheme.muted)
                }
                .padding(.bottom, 8)
            }
        }
        .padding(20)
        .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func badgeColor(_ status: BackendStatus) -> Color {
        switch status {
        case .defaultPath:
            return ForgeTheme.ok
        case .fallback, .optional:
            return ForgeTheme.warn
        case .experimentalBroken, .blocked:
            return ForgeTheme.danger
        }
    }

    private func severityColor(_ severity: PreflightSeverity) -> Color {
        switch severity {
        case .ok:
            return ForgeTheme.ok
        case .warn:
            return ForgeTheme.warn
        case .fail:
            return ForgeTheme.danger
        }
    }
}

struct GPUPlaceholderView: View {
    var metal: MetalCapabilities = .probe()

    var body: some View {
        GraphicsStackView(metal: metal)
    }
}
