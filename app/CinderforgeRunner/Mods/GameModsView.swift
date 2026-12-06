import SwiftUI
import UniformTypeIdentifiers

struct GameModsView: View {
    var appID: UInt32
    var gameName: String
    @State private var config = GameModConfig.empty()
    @State private var importerOpen = false
    @State private var errorText: String?
    @State private var noteExpanded = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                compatibilityNote
                importRow
                loadOrder
                dllOverrides
            }
            .padding(28)
        }
        .background(ForgeTheme.background)
        .navigationTitle("Mods")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            config = ModStore.load(appID: appID)
        }
        .fileImporter(
            isPresented: $importerOpen,
            allowedContentTypes: archiveTypes,
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
        .alert("Mods", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("OK", role: .cancel) { errorText = nil }
        } message: {
            Text(errorText ?? "")
        }
    }

    private var archiveTypes: [UTType] {
        var types: [UTType] = [.zip]
        if let seven = UTType(filenameExtension: "7z") {
            types.append(seven)
        }
        return types
    }

    private var compatibilityNote: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(ForgeTheme.warn)
                Text("iOS COMPATIBILITY")
                    .font(.caption.weight(.bold))
                    .tracking(1.4)
                    .foregroundStyle(ForgeTheme.muted)
                Spacer()
                Button(noteExpanded ? "Hide" : "Show") {
                    noteExpanded.toggle()
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(ForgeTheme.emberSoft)
            }
            if noteExpanded {
                Text(ModStore.injectionNote)
                    .foregroundStyle(ForgeTheme.cream)
                    .font(.body)
                Text("File overlays and Wine DLL overrides (dinput8, winhttp, version, d3d11 = native,builtin) are what this screen actually applies. Kernel injectors are blocked on iPadOS.")
                    .foregroundStyle(ForgeTheme.muted)
                    .font(.footnote)
            }
        }
        .padding(18)
        .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var importRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(gameName)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(ForgeTheme.cream)
                Text("Import a .zip or .7z from Files into Documents/Games/\(appID). Overwritten files are copied to a backup first.")
                    .font(.footnote)
                    .foregroundStyle(ForgeTheme.muted)
            }
            Spacer()
            Button {
                importerOpen = true
            } label: {
                Label("Import", systemImage: "square.and.arrow.down")
            }
            .buttonStyle(ForgePrimaryButtonStyle())
        }
    }

    private var loadOrder: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("LOAD ORDER")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(ForgeTheme.muted)
            if config.loadOrder.isEmpty {
                Text("No mods yet. Later entries override earlier ones when both write the same relative path.")
                    .foregroundStyle(ForgeTheme.muted)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                ForEach(Array(orderedMods.enumerated()), id: \.element.id) { index, mod in
                    modRow(mod, index: index)
                }
            }
        }
    }

    private var orderedMods: [InstalledMod] {
        config.loadOrder.compactMap { id in config.mods.first { $0.id == id } }
    }

    private func modRow(_ mod: InstalledMod, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(index + 1)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(ForgeTheme.muted)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(mod.name)
                        .font(.headline)
                        .foregroundStyle(ForgeTheme.cream)
                    Text("\(mod.kind.label) · \(mod.files.count) files · \(mod.archiveName)")
                        .font(.caption)
                        .foregroundStyle(ForgeTheme.muted)
                }
                Spacer()
                Toggle("Enabled", isOn: Binding(
                    get: { mod.enabled },
                    set: { value in
                        do {
                            config = try ModStore.setEnabled(appID: appID, modID: mod.id, enabled: value)
                        } catch {
                            errorText = "Could not \(value ? "enable" : "disable") \(mod.name)."
                        }
                    }
                ))
                .labelsHidden()
                .tint(ForgeTheme.ember)
            }
            HStack(spacing: 10) {
                Button("Up") {
                    shift(modID: mod.id, by: -1)
                }
                .disabled(index == 0)
                Button("Down") {
                    shift(modID: mod.id, by: 1)
                }
                .disabled(index == orderedMods.count - 1)
                Spacer()
                Button("Uninstall", role: .destructive) {
                    do {
                        config = try ModStore.uninstall(appID: appID, modID: mod.id)
                    } catch {
                        errorText = "Could not uninstall \(mod.name)."
                    }
                }
            }
            .buttonStyle(ForgeSecondaryButtonStyle())
        }
        .padding(16)
        .background(ForgeTheme.elevated, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var dllOverrides: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("WINE DLL OVERRIDES")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(ForgeTheme.muted)
            Text("native,builtin means the file next to the exe wins, then Wine's builtin. Need this for dinput8 loaders.")
                .font(.footnote)
                .foregroundStyle(ForgeTheme.muted)
            ForEach($config.dllOverrides) { $override in
                HStack {
                    Toggle(override.dll, isOn: $override.enabled)
                        .tint(ForgeTheme.ember)
                    Spacer()
                    Picker("Order", selection: $override.order) {
                        Text("native,builtin").tag("native,builtin")
                        Text("builtin,native").tag("builtin,native")
                        Text("native").tag("native")
                        Text("builtin").tag("builtin")
                    }
                    .pickerStyle(.menu)
                    .tint(ForgeTheme.ember)
                }
            }
            .padding(.horizontal, 4)
            .onChange(of: config.dllOverrides) { _, newValue in
                do {
                    config = try ModStore.setOverrides(appID: appID, overrides: newValue)
                } catch {
                    errorText = "Could not save DLL overrides."
                }
            }
        }
        .padding(18)
        .background(ForgeTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .foregroundStyle(ForgeTheme.cream)
    }

    private func shift(modID: String, by delta: Int) {
        do {
            config = try ModStore.move(appID: appID, modID: modID, by: delta)
        } catch {
            errorText = "Could not change load order."
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure:
            errorText = "Could not open the archive from Files."
        case .success(let urls):
            guard let url = urls.first else {
                return
            }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let name = url.deletingPathExtension().lastPathComponent
                config = try ModStore.importArchive(appID: appID, archive: url, displayName: name)
            } catch ArchiveError.sevenZipUnsupported {
                errorText = "This .7z uses a method we do not unpack yet (solid, AES, or BCJ). Re-export it as .zip from Files and import again."
            } catch {
                errorText = "Could not extract that archive into the game folder."
            }
        }
    }
}
