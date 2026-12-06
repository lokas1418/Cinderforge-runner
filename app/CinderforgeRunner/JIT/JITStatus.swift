import Foundation

enum JITDisplayStatus: String, Equatable, Sendable {
    case noJIT
    case attached
    case executedOK
    case failed
    case noDebugger

    var title: String {
        switch self {
        case .noJIT:
            return "No JIT"
        case .attached:
            return "JIT attached"
        case .executedOK:
            return "Executed OK"
        case .failed:
            return "JIT failed"
        case .noDebugger:
            return "No debugger"
        }
    }

    var detail: String {
        switch self {
        case .noJIT:
            return "CS_DEBUGGED is clear. Enable JIT via StikDebug and LocalDevVPN."
        case .attached:
            return "A debugger is present or CS_DEBUGGED is set, but the return-42 probe did not run yet."
        case .executedOK:
            return "Wrote mov x0, #42; ret into a prepared RX region and the function returned 42."
        case .failed:
            return "The BRK handshake or dual-map failed. Do not retry brk until a script is attached."
        case .noDebugger:
            return "csops reports no CS_DEBUGGED flag."
        }
    }

    static func fromCStatus(_ value: CFJITStatus) -> JITDisplayStatus {
        switch value {
        case CFJITStatusNoJIT:
            return .noJIT
        case CFJITStatusAttached:
            return .attached
        case CFJITStatusExecutedOK:
            return .executedOK
        case CFJITStatusNoDebugger:
            return .noDebugger
        case CFJITStatusFailed:
            return .failed
        default:
            // C enum: unknown raw values stay failed.
            return .failed
        }
    }
}
