import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class JITController {
    private(set) var status: JITDisplayStatus = .noJIT
    private(set) var lastResult: Int64 = 0
    private(set) var lastError: String?
    private(set) var stikDebugInstalled: Bool = false
    private(set) var isWaiting: Bool = false

    func refreshFlags() {
        stikDebugInstalled = StikDebugLauncher.isAvailable
        if cf_jit_cs_debugged() {
            status = cf_jit_debugger_attached() ? .attached : .attached
        } else {
            status = .noJIT
        }
    }

    func enableViaStikDebug() async {
        lastError = nil
        refreshFlags()
        do {
            try await StikDebugLauncher.enableJIT()
            isWaiting = true
            await waitForDebugger()
            isWaiting = false
        } catch {
            lastError = String(describing: error)
        }
    }

    func runProbe() {
        lastError = nil
        var result: Int64 = 0
        let cStatus = cf_jit_probe_status(&result)
        lastResult = result
        status = JITDisplayStatus.fromCStatus(cStatus)
        if status == .executedOK {
            cf_jit26_detach()
        }
    }

    private func waitForDebugger() async {
        let deadline = Date().addingTimeInterval(StikDebugLauncher.waitTimeout)
        while Date() < deadline {
            if cf_jit_cs_debugged() {
                status = .attached
                return
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        lastError = "Timed out waiting for CS_DEBUGGED. Check LocalDevVPN, pairing, and StikDebug."
    }
}
