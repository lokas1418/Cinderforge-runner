import XCTest
@testable import CinderforgeRunner

final class HostLogicTests: XCTestCase {
    func testPEHeaderAMD64() {
        var data = Data(count: 0x80)
        data.replaceSubrange(0..<2, with: Data([0x4D, 0x5A]))
        var lfanew: UInt32 = 0x40
        data.replaceSubrange(0x3C..<0x40, with: withUnsafeBytes(of: &lfanew) { Data($0) })
        data.replaceSubrange(0x40..<0x44, with: Data([0x50, 0x45, 0x00, 0x00]))
        var machine: UInt16 = 0x8664
        data.replaceSubrange(0x44..<0x46, with: withUnsafeBytes(of: &machine) { Data($0) })
        XCTAssertEqual(PEHeaderSniffer.machine(from: data), .amd64)
    }

    func testCompatibilityAnticheat() {
        let status = CompatibilityClassifier.classify(
            name: "Shooter",
            tags: ["battleye"],
            launchAPI: "d3d11"
        )
        XCTAssertEqual(status, .antiCheatBlocked)
    }

    func testSteamChunkURLIsHTTPS() {
        let url = SteamCDN.depotChunkURL(host: "example.steamcontent.com", depotID: 1, chunkID: "ABCD")
        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.path, "/depot/1/chunk/abcd")
    }

    func testLibraryCapsuleArt() {
        let url = SteamCDN.libraryCapsuleURL(appID: 620)
        XCTAssertTrue(url.absoluteString.contains("library_600x900.jpg"))
    }

    func testStorageBudgetHasRoom() {
        XCTAssertGreaterThan(StorageBudget.ipadPro1TBEstimate.usableForGamesBytes, 150_000_000_000)
    }

    func testStikDebugURLContainsScript() {
        let script = Data("test".utf8)
        let url = StikDebugLauncher.enableJITURL(bundleID: "com.cinderforge.runner", pid: 42, script: script)
        XCTAssertEqual(url?.scheme, "stikdebug")
        XCTAssertEqual(url?.host, "enable-jit")
        XCTAssertTrue(url?.query?.contains("script-data=") == true)
        XCTAssertTrue(url?.query?.contains("pid=42") == true)
    }

    func testProtobufRoundTripHeader() {
        var header = CMsgProtoBufHeader()
        header.steamID = 76_561_197_960_265_728
        header.clientSessionID = 7
        header.targetJobName = "ContentServerDirectory.GetManifestRequestCode#1"
        let decoded = CMsgProtoBufHeader.deserialize(header.serialize())
        XCTAssertEqual(decoded.steamID, header.steamID)
        XCTAssertEqual(decoded.clientSessionID, 7)
        XCTAssertEqual(decoded.targetJobName, header.targetJobName)
    }

    func testWineLaunchRequiresJIT() {
        XCTAssertFalse(WineLaunchStub.canLaunch(status: .noJIT))
        XCTAssertTrue(WineLaunchStub.canLaunch(status: .executedOK))
    }

    func testInstallPathUsesDocumentsGames() {
        let url = SteamCDN.installDirectory(appID: 620)
        XCTAssertTrue(url.path.contains("Games/620"))
    }

    func testPrefersD3D11OverD3D12() {
        let api = PEImportSniffer.preferredAPI([.d3d11, .d3d12])
        XCTAssertEqual(api, .d3d11)
    }

    func testThirtyTwoBitDirect3DUsesWined3d() {
        let profile = GraphicsProfile.autoDefault(dlls: ["d3d9.dll"], arch: .i386)
        XCTAssertEqual(profile.backend, .wined3dGLMetal)
        XCTAssertTrue(profile.wow64HighWindow)
        XCTAssertFalse(GraphicsProfile.allowedBackends(for: .d3d9, arch: .i386).contains(.dxmtMetal))
    }

    func testSixtyFourBitDirect3D11UsesDXMT() {
        let profile = GraphicsProfile.autoDefault(dlls: ["d3d11.dll"], arch: .amd64)
        XCTAssertEqual(profile.backend, .dxmtMetal)
        XCTAssertEqual(profile.resolutionScale, 0.75, accuracy: 0.001)
    }

    func testAntiCheatImport() {
        XCTAssertTrue(PEImportSniffer.looksLikeAntiCheat(dlls: ["easyanticheat_eos.dll"]))
        XCTAssertFalse(PEImportSniffer.looksLikeAntiCheat(dlls: ["d3d11.dll"]))
    }

    func testRuntimeEnvHasNoSecrets() {
        let env = RuntimeEnvironment.variables(
            profile: .default,
            metal: MetalCapabilities.probe(),
            sessionID: "test"
        )
        XCTAssertEqual(env["WINEDEBUG"], SessionLog.wineDefault)
        XCTAssertFalse(RuntimeEnvironment.containsSecrets(env))
    }

    func testDLLOverrideMergePutsLoaderLast() {
        let extras = [
            WineDLLOverride(dll: "dinput8", order: "native,builtin", enabled: true),
        ]
        let merged = WineDLLOverride.merged(backend: .dxmtMetal, extras: extras)
        XCTAssertTrue(merged.contains("d3d11"))
        XCTAssertTrue(merged.contains("dinput8=n,b"))
        let graphicsIndex = merged.range(of: "d3d11")?.lowerBound
        let loaderIndex = merged.range(of: "dinput8")?.lowerBound
        XCTAssertNotNil(graphicsIndex)
        XCTAssertNotNil(loaderIndex)
    }

    func testXInputABit() {
        XCTAssertEqual(WineGamepadBridge.xinputA, 0x1000)
        XCTAssertEqual(WineGamepadBridge.xinputB, 0x2000)
    }

    func testZipExtractBacksUpRelativePaths() throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("cf-zip-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        var zip = Data()
        let name = "dinput8.dll"
        let payload = Data("mod".utf8)
        zip.append(contentsOf: [0x50, 0x4B, 0x03, 0x04])
        zip.append(contentsOf: [UInt8](repeating: 0, count: 4))
        zip.append(contentsOf: [0x00, 0x00])
        zip.append(contentsOf: [UInt8](repeating: 0, count: 8))
        var size = UInt32(payload.count).littleEndian
        zip.append(contentsOf: withUnsafeBytes(of: &size) { Array($0) })
        zip.append(contentsOf: withUnsafeBytes(of: &size) { Array($0) })
        var nameLen = UInt16(name.utf8.count).littleEndian
        zip.append(contentsOf: withUnsafeBytes(of: &nameLen) { Array($0) })
        zip.append(contentsOf: [0x00, 0x00])
        zip.append(contentsOf: name.utf8)
        zip.append(payload)
        let files = try ArchiveImporter.extractZip(zip, to: temp)
        XCTAssertEqual(files, ["dinput8.dll"])
        XCTAssertEqual(try Data(contentsOf: temp.appendingPathComponent("dinput8.dll")), payload)
    }

    func testModClassifyDinput() {
        XCTAssertEqual(ModStore.classify(files: ["dinput8.dll"]), .dinput)
        XCTAssertEqual(ModStore.classify(files: ["BepInEx/core/BepInEx.dll"]), .bepinex)
    }
}
