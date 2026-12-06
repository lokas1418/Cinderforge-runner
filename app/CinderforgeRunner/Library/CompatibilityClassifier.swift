import Foundation

/// Heuristic labels for the library view. Not a compatibility guarantee.
/// Real classification later needs Steam appinfo launch configs, depots,
/// and a known anti-cheat list. This function is pure and unit-tested.
enum CompatibilityClassifier {
    static func classify(
        name: String,
        tags: Set<String>,
        launchAPI: String?
    ) -> CompatibilityStatus {
        let lowered = Set(tags.map { $0.lowercased() })
        let api = (launchAPI ?? "").lowercased()
        let title = name.lowercased()

        // Kernel anti-cheat cannot run in Wine (CodeWeavers, 2026-08-31).
        // Proton's Linux EAC/BattlEye builds are opt-in and Linux-only.
        // Do not bypass. A few titles "just work" by accident; that is not a plan.
        let kernelTags: Set<String> = [
            "anticheat", "easy anti-cheat", "easyanticheat", "eac",
            "battleye", "vanguard", "ricochet", "nprotect", "gameguard", "faceit",
        ]
        if !lowered.isDisjoint(with: kernelTags) {
            return .antiCheatBlocked
        }
        let kernelInTitle = [
            "easy anti-cheat", "battleye", "vanguard", "ricochet", "nprotect", "gameguard",
        ]
        if kernelInTitle.contains(where: { title.contains($0) }) {
            return .antiCheatBlocked
        }
        if let launchAPI, PEImportSniffer.looksLikeAntiCheat(dlls: [launchAPI]) {
            return .antiCheatBlocked
        }
        if lowered.contains("linux") && lowered.contains("native") {
            return .nativeLinux
        }
        if api.contains("vulkan") || lowered.contains("vulkan") {
            return .vulkan
        }
        if api.contains("d3d12") || api.contains("dx12") || lowered.contains("direct3d 12") {
            return .dx12
        }
        if api.contains("d3d9") || api.contains("d3d11") || api.contains("d3d10")
            || lowered.contains("direct3d 11") || lowered.contains("direct3d 9") {
            return .dx9to11Likely
        }
        return .unknown
    }
}
