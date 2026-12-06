import CoreHaptics
import Foundation
import GameController

/// XInput / DInput snapshot written for the Wine stub. A later winebus
/// backend can mmap this JSON; the launcher already applies rumble and
/// DualSense touchpad-as-mouse locally.
struct WinePadSnapshot: Codable, Equatable, Sendable {
    var vendor: String
    var kind: String
    var xinputButtons: UInt16
    var leftX: Int16
    var leftY: Int16
    var rightX: Int16
    var rightY: Int16
    var leftTrigger: UInt8
    var rightTrigger: UInt8
    var dinputButtons: UInt32
    var mouseDX: Int
    var mouseDY: Int
    var mouseDown: Bool
    var rumbleLeft: Float
    var rumbleRight: Float
}

enum WineGamepadBridge {
    static let xinputDPadUp: UInt16 = 0x0001
    static let xinputDPadDown: UInt16 = 0x0002
    static let xinputDPadLeft: UInt16 = 0x0004
    static let xinputDPadRight: UInt16 = 0x0008
    static let xinputStart: UInt16 = 0x0010
    static let xinputBack: UInt16 = 0x0020
    static let xinputLeftThumb: UInt16 = 0x0040
    static let xinputRightThumb: UInt16 = 0x0080
    static let xinputLeftShoulder: UInt16 = 0x0100
    static let xinputRightShoulder: UInt16 = 0x0200
    static let xinputA: UInt16 = 0x1000
    static let xinputB: UInt16 = 0x2000
    static let xinputX: UInt16 = 0x4000
    static let xinputY: UInt16 = 0x8000

    static func snapshot(from controller: GCController, rumble: (Float, Float) = (0, 0)) -> WinePadSnapshot {
        let kind = PadKind.detect(controller)
        guard let pad = controller.extendedGamepad else {
            return WinePadSnapshot(
                vendor: controller.vendorName ?? kind.label,
                kind: kind.rawValue,
                xinputButtons: 0,
                leftX: 0,
                leftY: 0,
                rightX: 0,
                rightY: 0,
                leftTrigger: 0,
                rightTrigger: 0,
                dinputButtons: 0,
                mouseDX: 0,
                mouseDY: 0,
                mouseDown: false,
                rumbleLeft: rumble.0,
                rumbleRight: rumble.1
            )
        }
        var buttons: UInt16 = 0
        if pad.dpad.up.isPressed { buttons |= xinputDPadUp }
        if pad.dpad.down.isPressed { buttons |= xinputDPadDown }
        if pad.dpad.left.isPressed { buttons |= xinputDPadLeft }
        if pad.dpad.right.isPressed { buttons |= xinputDPadRight }
        if pad.buttonMenu.isPressed { buttons |= xinputStart }
        if pad.buttonOptions?.isPressed == true { buttons |= xinputBack }
        if pad.leftThumbstickButton?.isPressed == true { buttons |= xinputLeftThumb }
        if pad.rightThumbstickButton?.isPressed == true { buttons |= xinputRightThumb }
        if pad.leftShoulder.isPressed { buttons |= xinputLeftShoulder }
        if pad.rightShoulder.isPressed { buttons |= xinputRightShoulder }
        if pad.buttonA.isPressed { buttons |= xinputA }
        if pad.buttonB.isPressed { buttons |= xinputB }
        if pad.buttonX.isPressed { buttons |= xinputX }
        if pad.buttonY.isPressed { buttons |= xinputY }

        var mouseDX = 0
        var mouseDY = 0
        var mouseDown = false
        if let dual = pad as? GCDualSenseGamepad {
            mouseDown = dual.touchpadButton.isPressed
        }
        for dpad in controller.physicalInputProfile.allDpads {
            let label = ((dpad.localizedName ?? "") + " " + dpad.aliases.joined(separator: " ")).lowercased()
            if label.contains("touch") {
                mouseDX = Int((dpad.xAxis.value * 24).rounded())
                mouseDY = Int(((-dpad.yAxis.value) * 24).rounded())
            }
        }

        return WinePadSnapshot(
            vendor: controller.vendorName ?? kind.label,
            kind: kind.rawValue,
            xinputButtons: buttons,
            leftX: axis(pad.leftThumbstick.xAxis.value),
            leftY: axis(pad.leftThumbstick.yAxis.value),
            rightX: axis(pad.rightThumbstick.xAxis.value),
            rightY: axis(pad.rightThumbstick.yAxis.value),
            leftTrigger: trigger(pad.leftTrigger.value),
            rightTrigger: trigger(pad.rightTrigger.value),
            dinputButtons: UInt32(buttons),
            mouseDX: mouseDX,
            mouseDY: mouseDY,
            mouseDown: mouseDown,
            rumbleLeft: rumble.0,
            rumbleRight: rumble.1
        )
    }

    static func write(_ snapshot: WinePadSnapshot) {
        let url = padStateURL()
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func padStateURL() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return docs.appendingPathComponent("WinePrefix/cinderforge-pad.json")
    }

    static func applyRumble(_ controller: GCController, left: Float, right: Float) {
        let locality = GCHapticsLocality.default
        guard let haptics = controller.haptics, let engine = haptics.createEngine(withLocality: locality) else {
            return
        }
        engine.start { _ in }
        let duration: TimeInterval = 0.12
        let sharpness = CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.4)
        let intensity = CHHapticEventParameter(
            parameterID: .hapticIntensity,
            value: max(left, right)
        )
        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [sharpness, intensity],
            relativeTime: 0,
            duration: duration
        )
        if let pattern = try? CHHapticPattern(events: [event], parameters: []) {
            if let player = try? engine.makePlayer(with: pattern) {
                try? player.start(atTime: 0)
            }
        }
    }

    static func launchEnvironment(kind: PadKind, touchpadMouse: Bool) -> [String: String] {
        var env: [String: String] = [
            "CINDERFORGE_PAD": "xinput,dinput",
            "CINDERFORGE_PAD_KIND": kind.rawValue,
            "CINDERFORGE_PAD_STATE": padStateURL().path,
            "CINDERFORGE_RUMBLE": "1",
            "SDL_GAMECONTROLLER_ALLOW_STEAM_VIRTUAL": "0",
        ]
        if kind == .dualSense, touchpadMouse {
            env["CINDERFORGE_TOUCHPAD_MOUSE"] = "1"
        }
        return env
    }

    private static func axis(_ value: Float) -> Int16 {
        let scaled = Int(Double(value) * 32767.0)
        return Int16(clamping: scaled)
    }

    private static func trigger(_ value: Float) -> UInt8 {
        UInt8(clamping: Int(Double(value) * 255.0))
    }
}
