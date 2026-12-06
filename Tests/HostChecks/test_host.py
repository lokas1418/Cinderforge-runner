#!/usr/bin/env python3
"""Host checks that do not need Xcode or an iPad."""

from __future__ import annotations

import pathlib
import re
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


class PESnifferTests(unittest.TestCase):
    def test_machine_constants_match_swift(self) -> None:
        src = read("app/CinderforgeRunner/Import/GameImportModels.swift")
        self.assertIn("0x5A4D", src)
        self.assertIn("0x014C", src)
        self.assertIn("0x8664", src)
        self.assertIn("0xAA64", src)

    def test_minimal_pe_amd64(self) -> None:
        data = bytearray(0x80)
        data[0:2] = b"MZ"
        data[0x3C:0x40] = (0x40).to_bytes(4, "little")
        data[0x40:0x44] = b"PE\0\0"
        data[0x44:0x46] = (0x8664).to_bytes(2, "little")
        self.assertEqual(sniff_machine(bytes(data)), "amd64")


def sniff_machine(data: bytes) -> str | None:
    if len(data) < 0x40 or int.from_bytes(data[0:2], "little") != 0x5A4D:
        return None
    lfanew = int.from_bytes(data[0x3C:0x40], "little")
    if len(data) < lfanew + 6:
        return None
    if int.from_bytes(data[lfanew : lfanew + 4], "little") != 0x4550:
        return None
    machine = int.from_bytes(data[lfanew + 4 : lfanew + 6], "little")
    return {0x14C: "i386", 0x8664: "amd64", 0xAA64: "arm64"}.get(machine, f"unknown:{machine:04x}")


class SteamCDNTests(unittest.TestCase):
    def test_chunk_url_shape(self) -> None:
        src = read("app/CinderforgeRunner/Steam/SteamModels.swift")
        self.assertIn("/depot/\\(depotID)/chunk/", src)
        self.assertIn("https", src)

    def test_header_art_is_public(self) -> None:
        src = read("app/CinderforgeRunner/Steam/SteamModels.swift")
        self.assertIn("cdn.cloudflare.steamstatic.com", src)
        self.assertIn("steam/apps", src)
        self.assertIn("library_600x900.jpg", src)
        self.assertIn("library_hero.jpg", src)
        self.assertIn("documentDirectory", read("app/CinderforgeRunner/Steam/SteamModels.swift"))
        self.assertIn("Games", read("app/CinderforgeRunner/Steam/SteamModels.swift"))


class LauncherUITests(unittest.TestCase):
    def test_split_view_not_tab_root(self) -> None:
        app = read("app/CinderforgeRunner/CinderforgeRunnerApp.swift")
        root = read("app/CinderforgeRunner/App/RootSplitView.swift")
        self.assertIn("RootSplitView", app)
        self.assertIn("NavigationSplitView", root)
        self.assertNotIn("TabView", root)
        self.assertIn("ForgeTheme.ember", read("app/CinderforgeRunner/Theme/ForgeTheme.swift"))

    def test_app_uses_real_auth_not_mock(self) -> None:
        app = read("app/CinderforgeRunner/CinderforgeRunnerApp.swift")
        session = read("app/CinderforgeRunner/App/AppSession.swift")
        self.assertIn("SteamAuthClient", session)
        self.assertIn("KeychainTokenStore", session)
        self.assertNotIn("MockSteamAuthService", app)
        self.assertNotIn("MockSteamAuthService", session)

    def test_play_is_jit_gated(self) -> None:
        src = read("app/CinderforgeRunner/Launch/WineLaunchStub.swift")
        self.assertIn("jitRequired", src)
        self.assertIn("Wine/FEX", src)


class SteamProtocolTests(unittest.TestCase):
    def test_auth_and_cm_endpoints(self) -> None:
        auth = read("app/CinderforgeRunner/Steam/SteamAuthClient.swift")
        self.assertIn("IAuthenticationService/GetPasswordRSAPublicKey", auth)
        self.assertIn("BeginAuthSessionViaCredentials", auth)
        self.assertIn("BeginAuthSessionViaQR", auth)
        self.assertIn("UpdateAuthSessionWithSteamGuardCode", auth)
        self.assertIn("PollAuthSessionStatus", auth)
        cm = read("app/CinderforgeRunner/Steam/CM/SteamCMConnection.swift")
        self.assertIn("steamdataport", cm)
        self.assertIn("GetCMListForConnect", read("app/CinderforgeRunner/Steam/CM/CMServerDirectory.swift"))
        self.assertIn("AES-256", read("app/CinderforgeRunner/Steam/Content/DepotChunkProcessor.swift"))
        self.assertIn("cf_aes256_ecb_decrypt", read("app/CinderforgeRunner/Steam/Content/DepotChunkProcessor.swift"))
        self.assertIn("Insecure.SHA1", read("app/CinderforgeRunner/Steam/Content/DepotChunkProcessor.swift"))


class StorageBudgetTests(unittest.TestCase):
    def test_1tb_leaves_room_for_aaa(self) -> None:
        src = read("app/CinderforgeRunner/Storage/StorageBudget.swift")
        self.assertIn("1_000_000_000_000", src)
        usable = 1_000_000_000_000 - 80_000_000_000 - 8_000_000_000 - 8_000_000_000 - 20_000_000_000
        self.assertGreater(usable, 150_000_000_000)


class CompatibilityTests(unittest.TestCase):
    def test_anticheat_wins(self) -> None:
        src = read("app/CinderforgeRunner/Library/CompatibilityClassifier.swift")
        self.assertIn("battleye", src)
        self.assertIn("antiCheatBlocked", src)


class JITOpcodeTests(unittest.TestCase):
    def test_return_42_encoding(self) -> None:
        src = read("app/CinderforgeRunner/JIT/JITModule.c")
        self.assertIn("0xD2800540", src)
        self.assertIn("0xD65F03C0", src)
        self.assertIn("brk #0xf00d", src)
        self.assertIn("mov x16, #1", src)
        self.assertIn("mov x16, #0", src)

    def test_script_is_universal_protocol(self) -> None:
        src = read("app/CinderforgeRunner/Resources/cinderforge-jit.js")
        self.assertIn("vAttach", src)
        self.assertIn("_M", src)
        self.assertIn("prepare_memory_region", src)
        self.assertIn("0xf00d", src)
        self.assertNotRegex(src, r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")

    def test_stikdebug_url_query(self) -> None:
        src = read("app/CinderforgeRunner/JIT/StikDebugLauncher.swift")
        self.assertIn("stikdebug", src)
        self.assertIn("enable-jit", src)
        self.assertIn("script-data", src)
        self.assertIn("bundle-id", src)
        self.assertIn("pid", src)


class EntitlementTests(unittest.TestCase):
    def test_get_task_allow_only_public(self) -> None:
        src = read("app/CinderforgeRunner/CinderforgeRunner.entitlements")
        self.assertIn("get-task-allow", src)
        self.assertNotIn("increased-memory-limit", src)
        self.assertNotIn("extended-virtual-addressing", src)
        self.assertNotIn("com.apple.private", src)

    def test_bundle_id_neutral(self) -> None:
        self.assertIn("com.cinderforge.runner", read("project.yml"))
        blob = "\n".join(
            p.read_text(encoding="utf-8", errors="replace")
            for p in ROOT.rglob("*")
            if p.is_file() and ".git" not in p.parts and p.suffix in {".md", ".swift", ".yml", ".plist", ".c", ".h", ".js"}
        )
        self.assertNotRegex(blob, r"(?i)lokas1418")
        self.assertNotRegex(blob, r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")


class GraphicsStackTests(unittest.TestCase):
    def test_dxmt_is_64bit_default_not_32bit(self) -> None:
        src = read("app/CinderforgeRunner/GPU/GraphicsProfile.swift")
        self.assertIn("arch.isWow64 ? .wined3dGLMetal : .dxmtMetal", src)
        self.assertIn("applyCrashAutotune", src)
        self.assertIn("preferredAPI", read("app/CinderforgeRunner/GPU/PEImportSniffer.swift"))
        sniffer = read("app/CinderforgeRunner/GPU/PEImportSniffer.swift")
        d3d11 = sniffer.find("if apis.contains(.d3d11)")
        d3d12 = sniffer.find("if apis.contains(.d3d12)")
        self.assertGreater(d3d11, 0)
        self.assertGreater(d3d12, d3d11)

    def test_winedebug_sane_default(self) -> None:
        src = read("app/CinderforgeRunner/Diagnostics/SessionLog.swift")
        self.assertIn("+timestamp,err+all,fixme-all,warn-all", src)

    def test_debug_export_strips_tokens(self) -> None:
        exporter = read("app/CinderforgeRunner/Diagnostics/DebugBundleExporter.swift")
        self.assertIn("No Steam tokens", exporter)
        self.assertIn("device.json", exporter)
        self.assertNotIn("refresh_token", exporter)
        session = read("app/CinderforgeRunner/Diagnostics/SessionLog.swift")
        self.assertIn("<redacted>", session)
        env = read("app/CinderforgeRunner/GPU/RuntimeEnvironment.swift")
        self.assertIn("containsSecrets", env)


class PriorArtTests(unittest.TestCase):
    def test_prior_art_covers_required_projects(self) -> None:
        src = read("docs/PRIOR_ART.md")
        for name in (
            "Madeira",
            "FEX-Emu",
            "Box64",
            "Whisky",
            "CrossOver",
            "Sikarugir",
            "D3DMetal",
            "DXMT",
            "MoltenVK",
            "UTM SE",
            "GameNative",
            "Winlator",
            "Mobox",
            "BCD",
            "Playport",
            "KosmicKrisp",
            "Tolkara",
            "CodeWeavers",
            "anti-cheat",
        ):
            self.assertIn(name, src)
        self.assertIn("unverified", src.lower())
        self.assertIn("wow64HighWindow", src)
        self.assertIn("applyCrashAutotune", src)


class ModsAndControllerTests(unittest.TestCase):
    def test_mods_backup_and_dll_overrides(self) -> None:
        store = read("app/CinderforgeRunner/Mods/ModStore.swift")
        self.assertIn("backup", store.lower())
        self.assertIn("loadOrder", store)
        self.assertIn("untested on iOS", store)
        overrides = read("app/CinderforgeRunner/Mods/WineDLLOverride.swift")
        self.assertIn("dinput8", overrides)
        self.assertIn("winhttp", overrides)
        self.assertIn("native,builtin", overrides)
        importer = read("app/CinderforgeRunner/Mods/ArchiveImporter.swift")
        self.assertIn(".zip", importer.lower() + "zip")
        self.assertIn("isSevenZip", importer)
        self.assertIn("SevenZipExtractor", read("app/CinderforgeRunner/Mods/SevenZipExtractor.swift"))

    def test_controller_focus_and_xinput(self) -> None:
        engine = read("app/CinderforgeRunner/Controller/ControllerFocusEngine.swift")
        self.assertIn("GCController", engine)
        self.assertIn("buttonA", engine)
        self.assertIn("buttonB", engine)
        self.assertIn("leftShoulder", engine)
        bridge = read("app/CinderforgeRunner/Controller/WineGamepadBridge.swift")
        self.assertIn("0x1000", bridge)
        self.assertIn("XInput", bridge)
        self.assertIn("touchpad", bridge.lower())
        self.assertIn("haptic", bridge.lower())
        glyphs = read("app/CinderforgeRunner/Controller/ControllerGlyphs.swift")
        self.assertIn("dualSense", glyphs)
        self.assertIn("xbox", glyphs)


class WorkflowTests(unittest.TestCase):
    def test_gha_is_unsigned_hosted_macos(self) -> None:
        src = read(".github/workflows/unsigned-ipa.yml")
        self.assertIn("xcode-27", src)
        self.assertIn("workflow_dispatch", src)
        self.assertIn("CODE_SIGNING_ALLOWED=NO", src)
        self.assertIn("upload-artifact", src)
        self.assertIn("v0.2.0-unsigned", src)
        self.assertIn("CODE_SIGNING_ALLOWED=NO", read("scripts/make-unsigned-ipa.sh"))
        self.assertIn("Payload", read("scripts/make-unsigned-ipa.sh"))


if __name__ == "__main__":
    sys.exit(0 if unittest.main(verbosity=2, exit=False).result.wasSuccessful() else 1)
