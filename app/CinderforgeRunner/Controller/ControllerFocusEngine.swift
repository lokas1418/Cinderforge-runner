import Foundation
import GameController
import Observation

enum FocusZone: Int, Equatable, CaseIterable, Sendable {
    case sidebar
    case content
}

/// Big Picture-style focus for DualSense / Xbox. A/Cross selects, B/Circle
/// goes back, shoulders change sidebar sections.
@MainActor
@Observable
final class ControllerFocusEngine {
    var zone: FocusZone = .sidebar
    var sidebarIndex: Int = 0
    var contentIndex: Int = 0
    var connectedName: String?
    var kind: PadKind = .generic
    var lastSnapshot: WinePadSnapshot?
    var rumbleEnabled: Bool = true
    var touchpadMouse: Bool = true

    var isConnected: Bool { connectedName != nil }

    func start() {
        NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
        NotificationCenter.default.addObserver(
            forName: .GCControllerDidDisconnect,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
        GCController.startWirelessControllerDiscovery {}
        refresh()
    }

    func refresh() {
        guard let controller = GCController.controllers().first else {
            connectedName = nil
            kind = .generic
            lastSnapshot = nil
            return
        }
        kind = PadKind.detect(controller)
        connectedName = controller.vendorName ?? kind.label
        bind(controller)
        let snapshot = WineGamepadBridge.snapshot(from: controller)
        lastSnapshot = snapshot
        WineGamepadBridge.write(snapshot)
    }

    func isSidebarFocused(_ index: Int) -> Bool {
        isConnected && zone == .sidebar && sidebarIndex == index
    }

    func isContentFocused(_ index: Int) -> Bool {
        isConnected && zone == .content && contentIndex == index
    }

    func handleSelect(session: AppSession) {
        switch zone {
        case .sidebar:
            let routes = SidebarRoute.allCases
            if routes.indices.contains(sidebarIndex) {
                session.route = routes[sidebarIndex]
                zone = .content
                contentIndex = 0
            }
        case .content:
            if session.route == .library, session.games.indices.contains(contentIndex) {
                session.selectedGameID = session.games[contentIndex].appID
            }
        }
    }

    func handleBack(session: AppSession) {
        switch zone {
        case .content:
            zone = .sidebar
        case .sidebar:
            session.route = .library
        }
    }

    func moveHorizontal(_ delta: Int, session: AppSession) {
        switch zone {
        case .sidebar:
            zone = delta > 0 ? .content : .sidebar
        case .content:
            if delta < 0 && contentIndex == 0 {
                zone = .sidebar
            } else {
                contentIndex = clamp(contentIndex + delta, max: max(session.games.count - 1, 0))
            }
        }
    }

    func moveVertical(_ delta: Int, session: AppSession) {
        switch zone {
        case .sidebar:
            sidebarIndex = clamp(sidebarIndex + delta, max: SidebarRoute.allCases.count - 1)
        case .content:
            contentIndex = clamp(contentIndex + delta, max: max(session.games.count - 1, 0))
        }
    }

    func shiftSection(_ delta: Int, session: AppSession) {
        let routes = SidebarRoute.allCases
        guard let current = routes.firstIndex(of: session.route) else {
            return
        }
        let next = clamp(current + delta, max: routes.count - 1)
        session.route = routes[next]
        sidebarIndex = next
        zone = .content
        contentIndex = 0
    }

    private func bind(_ controller: GCController) {
        controller.extendedGamepad?.valueChangedHandler = { [weak self] gamepad, element in
            Task { @MainActor in
                self?.handle(gamepad, element: element)
            }
        }
        controller.extendedGamepad?.buttonA.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            Task { @MainActor in
                self?.selectPressed = true
            }
        }
        controller.extendedGamepad?.buttonB.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            Task { @MainActor in
                self?.backPressed = true
            }
        }
        controller.extendedGamepad?.leftShoulder.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            Task { @MainActor in
                self?.shoulderDelta = -1
            }
        }
        controller.extendedGamepad?.rightShoulder.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            Task { @MainActor in
                self?.shoulderDelta = 1
            }
        }
    }

    /// One-shot flags consumed by RootSplitView.
    var selectPressed = false
    var backPressed = false
    var shoulderDelta = 0

    func consumeButtons(session: AppSession) {
        if selectPressed {
            selectPressed = false
            handleSelect(session: session)
        }
        if backPressed {
            backPressed = false
            handleBack(session: session)
        }
        if shoulderDelta != 0 {
            let delta = shoulderDelta
            shoulderDelta = 0
            shiftSection(delta, session: session)
        }
    }

    private func handle(_ gamepad: GCExtendedGamepad, element: GCControllerElement) {
        if let controller = gamepad.controller {
            lastSnapshot = WineGamepadBridge.snapshot(from: controller)
            if let snapshot = lastSnapshot {
                WineGamepadBridge.write(snapshot)
            }
            if rumbleEnabled, gamepad.leftTrigger.value > 0.9 || gamepad.rightTrigger.value > 0.9 {
                WineGamepadBridge.applyRumble(
                    controller,
                    left: gamepad.leftTrigger.value,
                    right: gamepad.rightTrigger.value
                )
            }
        }
        if element === gamepad.dpad {
            if gamepad.dpad.up.isPressed {
                dpadY = -1
            } else if gamepad.dpad.down.isPressed {
                dpadY = 1
            } else if gamepad.dpad.left.isPressed {
                dpadX = -1
            } else if gamepad.dpad.right.isPressed {
                dpadX = 1
            }
        }
    }

    var dpadX = 0
    var dpadY = 0

    func consumeDpad(session: AppSession) {
        if dpadX != 0 {
            moveHorizontal(dpadX, session: session)
            dpadX = 0
        }
        if dpadY != 0 {
            moveVertical(dpadY, session: session)
            dpadY = 0
        }
    }

    private func clamp(_ value: Int, max: Int) -> Int {
        if max < 0 { return 0 }
        return Swift.min(Swift.max(0, value), max)
    }
}
