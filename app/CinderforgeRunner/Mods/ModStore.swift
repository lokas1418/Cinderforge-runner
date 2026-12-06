import Foundation

enum ModKind: String, Codable, Equatable, Sendable {
    case reframework
    case bepinex
    case reshade
    case dinput
    case unknown

    var label: String {
        switch self {
        case .reframework:
            return "REFramework-style"
        case .bepinex:
            return "BepInEx-style"
        case .reshade:
            return "ReShade-style"
        case .dinput:
            return "dinput8 loader"
        case .unknown:
            return "File overlay"
        }
    }
}

struct InstalledMod: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var archiveName: String
    var enabled: Bool
    var files: [String]
    var importedAt: Date
    var kind: ModKind
}

struct GameModConfig: Codable, Equatable, Sendable {
    var mods: [InstalledMod]
    var loadOrder: [String]
    var dllOverrides: [WineDLLOverride]

    static func empty() -> GameModConfig {
        GameModConfig(mods: [], loadOrder: [], dllOverrides: WineDLLOverride.loaderPresets)
    }
}

enum ModStoreError: Error, Equatable {
    case gameFolderMissing
    case nothingToInstall
}

/// Per-game overlay mods. Import from Files, extract into the owned
/// install, backup overwritten files, enable/disable/uninstall, load order.
enum ModStore {
    static let injectionNote =
        "Injection mods (DLL injectors, REFramework, BepInEx, ReShade-style) are untested on iOS. Wine is userspace; kernel-style injectors will not work."

    static func configURL(appID: UInt32) -> URL {
        root(appID: appID).appendingPathComponent("manifest.json")
    }

    static func root(appID: UInt32) -> URL {
        SteamCDN.installDirectory(appID: appID).appendingPathComponent(".cinderforge-mods", isDirectory: true)
    }

    static func staging(appID: UInt32, modID: String) -> URL {
        root(appID: appID).appendingPathComponent("staging/\(modID)", isDirectory: true)
    }

    static func backup(appID: UInt32, modID: String) -> URL {
        root(appID: appID).appendingPathComponent("backups/\(modID)", isDirectory: true)
    }

    static func load(appID: UInt32) -> GameModConfig {
        let url = configURL(appID: appID)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(GameModConfig.self, from: data) else {
            return .empty()
        }
        return decoded
    }

    static func save(_ config: GameModConfig, appID: UInt32) throws {
        try FileManager.default.createDirectory(at: root(appID: appID), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(config)
        try data.write(to: configURL(appID: appID), options: .atomic)
    }

    static func importArchive(appID: UInt32, archive: URL, displayName: String) throws -> GameModConfig {
        var config = load(appID: appID)
        let gameRoot = SteamCDN.installDirectory(appID: appID)
        try FileManager.default.createDirectory(at: gameRoot, withIntermediateDirectories: true)
        let modID = UUID().uuidString.lowercased()
        let stage = staging(appID: appID, modID: modID)
        try? FileManager.default.removeItem(at: stage)
        let files = try ArchiveImporter.extract(archive: archive, to: stage)
        guard !files.isEmpty else {
            throw ModStoreError.nothingToInstall
        }
        let kind = classify(files: files)
        let mod = InstalledMod(
            id: modID,
            name: displayName,
            archiveName: archive.lastPathComponent,
            enabled: true,
            files: files,
            importedAt: Date(),
            kind: kind
        )
        config.mods.append(mod)
        config.loadOrder.append(modID)
        try apply(mod: mod, appID: appID, enabling: true)
        try save(config, appID: appID)
        return config
    }

    static func setEnabled(appID: UInt32, modID: String, enabled: Bool) throws -> GameModConfig {
        var config = load(appID: appID)
        guard let index = config.mods.firstIndex(where: { $0.id == modID }) else {
            return config
        }
        if config.mods[index].enabled == enabled {
            return config
        }
        try apply(mod: config.mods[index], appID: appID, enabling: enabled)
        config.mods[index].enabled = enabled
        try save(config, appID: appID)
        return config
    }

    static func uninstall(appID: UInt32, modID: String) throws -> GameModConfig {
        var config = load(appID: appID)
        if let mod = config.mods.first(where: { $0.id == modID }), mod.enabled {
            try apply(mod: mod, appID: appID, enabling: false)
        }
        config.mods.removeAll { $0.id == modID }
        config.loadOrder.removeAll { $0 == modID }
        try? FileManager.default.removeItem(at: staging(appID: appID, modID: modID))
        try? FileManager.default.removeItem(at: backup(appID: appID, modID: modID))
        try save(config, appID: appID)
        return config
    }

    static func move(appID: UInt32, modID: String, by delta: Int) throws -> GameModConfig {
        var config = load(appID: appID)
        guard let index = config.loadOrder.firstIndex(of: modID) else {
            return config
        }
        let next = index + delta
        guard config.loadOrder.indices.contains(next) else {
            return config
        }
        config.loadOrder.swapAt(index, next)
        try save(config, appID: appID)
        return config
    }

    static func setOverrides(appID: UInt32, overrides: [WineDLLOverride]) throws -> GameModConfig {
        var config = load(appID: appID)
        config.dllOverrides = overrides
        try save(config, appID: appID)
        return config
    }

    static func classify(files: [String]) -> ModKind {
        let joined = files.joined(separator: "\n").lowercased()
        if joined.contains("reframework") || joined.contains("dinput8.dll") && joined.contains("re8") {
            return .reframework
        }
        if files.contains(where: { $0.lowercased().hasSuffix("dinput8.dll") }) {
            return .dinput
        }
        if joined.contains("bepinex") || joined.contains("winhttp.dll") && joined.contains("doorstop") {
            return .bepinex
        }
        if joined.contains("reshade") || files.contains(where: { $0.lowercased().hasSuffix(".fx") }) {
            return .reshade
        }
        return .unknown
    }

    /// Copy staged files into the game folder, backing up anything replaced.
    /// Disable restores those backups and removes files the mod introduced.
    static func apply(mod: InstalledMod, appID: UInt32, enabling: Bool) throws {
        let gameRoot = SteamCDN.installDirectory(appID: appID)
        let stage = staging(appID: appID, modID: mod.id)
        let backups = backup(appID: appID, modID: mod.id)
        let fm = FileManager.default
        if enabling {
            try fm.createDirectory(at: backups, withIntermediateDirectories: true)
            for relative in mod.files {
                try ArchiveImporter.assertSafe(relative)
                let source = stage.appendingPathComponent(relative)
                let dest = gameRoot.appendingPathComponent(relative)
                guard fm.fileExists(atPath: source.path) else {
                    continue
                }
                if fm.fileExists(atPath: dest.path) {
                    let backupDest = backups.appendingPathComponent(relative)
                    try fm.createDirectory(
                        at: backupDest.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    if fm.fileExists(atPath: backupDest.path) {
                        try fm.removeItem(at: backupDest)
                    }
                    try fm.copyItem(at: dest, to: backupDest)
                }
                try fm.createDirectory(
                    at: dest.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                if fm.fileExists(atPath: dest.path) {
                    try fm.removeItem(at: dest)
                }
                try fm.copyItem(at: source, to: dest)
            }
            return
        }
        for relative in mod.files.reversed() {
            try ArchiveImporter.assertSafe(relative)
            let dest = gameRoot.appendingPathComponent(relative)
            let backupSrc = backups.appendingPathComponent(relative)
            if fm.fileExists(atPath: dest.path) {
                try fm.removeItem(at: dest)
            }
            if fm.fileExists(atPath: backupSrc.path) {
                try fm.createDirectory(
                    at: dest.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try fm.copyItem(at: backupSrc, to: dest)
            }
        }
    }
}
