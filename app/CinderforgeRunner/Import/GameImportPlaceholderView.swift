import SwiftUI
import UniformTypeIdentifiers

struct GameImportPlaceholderView: View {
    @State private var imported: [ImportedGame] = []
    @State private var showingPicker = false
    @State private var message = "Pick a Windows .exe you own. The skeleton only sniffs the PE header. It does not launch Wine."

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(message)
                        .foregroundStyle(.secondary)
                    Button("Import .exe (placeholder)") {
                        showingPicker = true
                    }
                }
                Section("Imported") {
                    if imported.isEmpty {
                        Text("None yet")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(imported) { game in
                            VStack(alignment: .leading) {
                                Text(game.displayName).font(.headline)
                                Text(game.machine.label)
                                Text(StorageBudget.formatBytes(game.fileSize))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Import")
            .fileImporter(
                isPresented: $showingPicker,
                allowedContentTypes: [UTType(filenameExtension: "exe") ?? .data, .item],
                allowsMultipleSelection: false
            ) { result in
                handleImport(result)
            }
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else {
            return
        }
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let prefix = try handle.read(upToCount: 512) ?? Data()
            let machine = PEHeaderSniffer.machine(from: prefix) ?? .unknown(0)
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(UInt64.init) ?? 0
            imported.append(
                ImportedGame(
                    displayName: url.deletingPathExtension().lastPathComponent,
                    relativePath: url.lastPathComponent,
                    machine: machine,
                    fileSize: size
                )
            )
            message = "Header sniffed. Launching the .exe is not in this skeleton."
        } catch {
            message = "Could not read file: \(error.localizedDescription)"
        }
    }
}
