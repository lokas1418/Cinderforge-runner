import Foundation
import GameController

enum PadKind: String, Equatable, Sendable {
    case dualSense
    case xbox
    case generic

    static func detect(_ controller: GCController) -> PadKind {
        let vendor = (controller.vendorName ?? "").lowercased()
        let product = (controller.productCategory ?? "").lowercased()
        if vendor.contains("dualsense") || vendor.contains("sony") || product.contains("dualsense") {
            return .dualSense
        }
        if vendor.contains("xbox") || vendor.contains("microsoft") || product.contains("xbox") {
            return .xbox
        }
        if controller.extendedGamepad is GCDualSenseGamepad {
            return .dualSense
        }
        if controller.extendedGamepad is GCXboxGamepad {
            return .xbox
        }
        return .generic
    }

    var label: String {
        switch self {
        case .dualSense:
            return "DualSense"
        case .xbox:
            return "Xbox"
        case .generic:
            return "Controller"
        }
    }

    var selectGlyph: String {
        switch self {
        case .dualSense:
            return "×"
        case .xbox:
            return "A"
        case .generic:
            return "A"
        }
    }

    var backGlyph: String {
        switch self {
        case .dualSense:
            return "○"
        case .xbox:
            return "B"
        case .generic:
            return "B"
        }
    }

    var selectSymbol: String {
        switch self {
        case .dualSense:
            return "xmark.circle.fill"
        case .xbox:
            return "a.circle.fill"
        case .generic:
            return "a.circle.fill"
        }
    }

    var backSymbol: String {
        switch self {
        case .dualSense:
            return "circle.circle.fill"
        case .xbox:
            return "b.circle.fill"
        case .generic:
            return "b.circle.fill"
        }
    }

    var shoulderLeft: String {
        switch self {
        case .dualSense:
            return "L1"
        case .xbox:
            return "LB"
        case .generic:
            return "L"
        }
    }

    var shoulderRight: String {
        switch self {
        case .dualSense:
            return "R1"
        case .xbox:
            return "RB"
        case .generic:
            return "R"
        }
    }
}
