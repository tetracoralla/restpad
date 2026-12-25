import AppKit
import CoreGraphics
import Foundation
import GameController

@MainActor
public final class DualSenseCoordinator: ObservableObject {
    @Published public var config: RestpadConfig {
        didSet {
            if oldValue.interceptEnabled && !config.interceptEnabled {
                releaseInputs()
            } else if oldValue.touchpadSplitClickEnabled != config.touchpadSplitClickEnabled {
                for tp in [GamepadInputID.touchpadPress, .touchpadLeft, .touchpadRight] {
                    latchedBindings[tp] = nil
                    heldClicks[tp] = nil
                    heldModifiers[tp] = nil
                    heldZooms[tp] = nil
                    heldShortcuts[tp] = nil
                    pressedInputs.remove(tp)
                }
                latchedTouchpadPressInput = nil
                syncMouseButtons()
                syncHeldModifiers()
                syncZoom(speedMult: config.interceptEnabled ? speedState(for: hidEngine.state).mult : 1.0)
            } else if oldValue.bindings != config.bindings || oldValue.chordBindings != config.chordBindings || oldValue.fastChordBindings != config.fastChordBindings {
                let stillValid: (GamepadInputID) -> Bool = { key in
                    guard let latched = self.latchedBindings[key] else { return false }
                    return self.config.binding(for: key, layer: latched.layer) == latched.binding
                }
                latchedBindings = latchedBindings.filter { stillValid($0.key) }
                heldClicks = heldClicks.filter { stillValid($0.key) }
                heldModifiers = heldModifiers.filter { stillValid($0.key) }
                heldZooms = heldZooms.filter { stillValid($0.key) }
                heldShortcuts = heldShortcuts.filter { stillValid($0.key) }
                syncMouseButtons()
                syncHeldModifiers()
                syncZoom(speedMult: config.interceptEnabled ? speedState(for: hidEngine.state).mult : 1.0)
            }
            if config.interceptEnabled && (
                oldValue.chordScrollStickMode != config.chordScrollStickMode ||
                oldValue.fastChordScrollStickMode != config.fastChordScrollStickMode ||
                oldValue.bindings != config.bindings ||
                oldValue.swapSticks != config.swapSticks
            ) {
                let activeLayer = speedState(for: hidEngine.state).layer
                if config.scrollStickMode(for: activeLayer) != .pinchZoom || oldValue.swapSticks != config.swapSticks {
                    synthesizer.driveStickZoom(delta: 0)
                    scrollAccumulator.reset()
                }
            }
            guard !isDemoMode else { return }
            do { try config.save() }
            catch { NSLog("Restpad: could not save settings: \(error.localizedDescription)") }
            syncLightbarColor(layer: config.interceptEnabled ? speedState(for: hidEngine.state).layer : nil)
        }
    }

    @Published public private(set) var telemetry: LiveTelemetrySnapshot
    @Published public private(set) var accessibilityTrusted: Bool
    @Published public var isAccessibilityDragGuideVisible: Bool = false
    /// When true (key-recorder popover is open), DualSense keeps cursor/scroll/clicks active for UI control
    /// while suppressing controller-generated keyboard shortcuts and modifiers so they never cross-talk into recording.
    public var isRecordingShortcut: Bool = false {
        didSet {
            if isRecordingShortcut && !oldValue {
                heldModifiers.removeAll()
                heldShortcuts.removeAll()
                syncHeldModifiers()
            }
        }
    }
    public let bluetooth: BluetoothCoordinator

    public let isDemoMode: Bool
    package let hidEngine = DualSenseHIDEngine()
    package let synthesizer = DesktopEventSynthesizer()
    package var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }

    private weak var gcSidecarController: GCController?
    private var tickTimer: Timer?
    private var trustPollTimer: Timer?

    private var cursorAccumulator = SubpixelAccumulator()
    private var scrollAccumulator = SubpixelAccumulator()
    private var touchpadTracker = TouchpadTracker()

    private var pressedInputs: Set<GamepadInputID> = []
    private var lastPressedInput: GamepadInputID?
    private var awaitingInitialReport: Bool = false
    private var didAutoPromptForUntrustedInput: Bool = false
    private var latchedBindings: [GamepadInputID: (layer: BindingLayer, binding: ButtonBinding)] = [:]
    private var activeSpeedLayerOrder: [BindingLayer] = []
    private var heldClicks: [GamepadInputID: CGMouseButton] = [:]
    private var heldModifiers: [GamepadInputID: ModifierTapTarget] = [:]
    private var heldZooms: [GamepadInputID: Int] = [:]
    private var heldShortcuts: [GamepadInputID: (shortcut: KeyShortcut, nextRepeatTime: TimeInterval)] = [:]
    private var touchpadContactID: UInt8?
    private var lastTouchpadX: Double = 0
    private var latchedTouchpadPressInput: GamepadInputID?
    private var stabilizationDeadline: TimeInterval = 0
    private var lastTelemetryPublish: TimeInterval = 0
    private var lastLightbarKey: String = ""

    private var connectObserver: NSObjectProtocol?
    private var disconnectObserver: NSObjectProtocol?
    private var terminationObserver: NSObjectProtocol?

    public init() {
        self.isDemoMode = false
        self.config = RestpadConfig.load()
        self.telemetry = LiveTelemetrySnapshot()
        self.accessibilityTrusted = DesktopEventSynthesizer.isAccessibilityTrusted()
        self.bluetooth = BluetoothCoordinator()

        startServices()
    }

    public init(
        demoConfig: RestpadConfig,
        demoTelemetry: LiveTelemetrySnapshot,
        demoBluetooth: BluetoothStatusSnapshot,
        demoTrusted: Bool = true
    ) {
        self.isDemoMode = true
        self.config = demoConfig
        self.telemetry = demoTelemetry
        self.accessibilityTrusted = demoTrusted
        self.bluetooth = BluetoothCoordinator(demoStatus: demoBluetooth)
        observeHID()
    }

    isolated deinit { stop() }

    private func stop() {
        stopTickTimer()
        trustPollTimer?.invalidate()
        trustPollTimer = nil
        hidEngine.stop()
        bluetooth.stopScanningAndReconnect()
        releaseInputs()
        for observer in [connectObserver, disconnectObserver, terminationObserver].compactMap({ $0 }) {
            NotificationCenter.default.removeObserver(observer)
        }
        connectObserver = nil
        disconnectObserver = nil
        terminationObserver = nil
    }

    // MARK: - Public Controls

    public func setBinding(_ binding: ButtonBinding, for input: GamepadInputID, layer: BindingLayer = .primary) {
        switch layer {
        case .primary:
            var next = config
            next.bindings[input] = binding
            if binding.speedModifierLayer != nil {
                next.chordBindings[input] = nil
                next.fastChordBindings[input] = nil
            }
            config = next
        case .chord:
            guard config.binding(for: input).speedModifierLayer == nil else { return }
            config.chordBindings[input] = binding.isUnbound ? nil : binding
        case .fastChord:
            guard config.binding(for: input).speedModifierLayer == nil else { return }
            config.fastChordBindings[input] = binding.isUnbound ? nil : binding
        }
    }

    public func resetDefaultBindings() {
        var next = config
        next.bindings = RestpadConfig.defaultBindings
        next.chordBindings = RestpadConfig.defaultChordBindings
        next.fastChordBindings = [:]
        config = next
    }

    public func requestAccessibilityPermission() {
        let trusted = DesktopEventSynthesizer.isAccessibilityTrusted()
        accessibilityTrusted = trusted
        guard !trusted else {
            isAccessibilityDragGuideVisible = false
            return
        }
        isAccessibilityDragGuideVisible = true
        DesktopEventSynthesizer.resetAndPromptAccessibility()
    }

    public func openAccessibilitySettingsWindow() {
        DesktopEventSynthesizer.openAccessibilitySettings()
    }

    public func dismissAccessibilityDragGuide() {
        isAccessibilityDragGuideVisible = false
    }

    public func refreshAccessibilityTrust() {
        accessibilityTrusted = DesktopEventSynthesizer.isAccessibilityTrusted()
    }

    // MARK: - Hardware Lifecycle (Background-Safe IOHIDManager + GCController Sidecar)

    private func observeHID() {
        hidEngine.onInputReport = { [weak self] in self?.processReport($0) }
        hidEngine.onConnectionChange = { [weak self] connected, name, transport in
            guard let self else { return }
            self.handleHIDConnectionChange(connected: connected, name: name, transport: transport)
        }
    }

    private func startServices() {
        observeHID()
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
        hidEngine.start()

        GCController.shouldMonitorBackgroundEvents = true
        connectObserver = NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.attachGCSidecar()
            }
        }
        disconnectObserver = NotificationCenter.default.addObserver(
            forName: .GCControllerDidDisconnect,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.attachGCSidecar()
            }
        }
        attachGCSidecar()

        let trustTimer = Timer(timeInterval: 0.30, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let trusted = DesktopEventSynthesizer.isAccessibilityTrusted()
                if trusted != self.accessibilityTrusted {
                    self.accessibilityTrusted = trusted
                    if trusted {
                        self.didAutoPromptForUntrustedInput = false
                    }
                }
            }
        }
        RunLoop.main.add(trustTimer, forMode: .common)
        self.trustPollTimer = trustTimer
    }

    package func handleHIDConnectionChange(connected: Bool, name: String, transport: String) {
        // A replacement can arrive with no intervening disconnect.
        releaseInputs()
        pressedInputs.removeAll()
        lastPressedInput = nil
        awaitingInitialReport = connected
        telemetry = connected ? LiveTelemetrySnapshot(connected: true, controllerName: name, transport: transport) : .init()
        bluetooth.refreshPairedDevices(isUSBConnected: connected && transport == "USB",
                                       isBTConnected: connected && transport == "Bluetooth")
        if connected {
            if !isDemoMode {
                startTickTimer()
                attachGCSidecar()
            }
        } else {
            stopTickTimer()
            gcSidecarController = nil
            if transport == "USB" && bluetooth.status.pairedControllerAddress != nil {
                bluetooth.beginAutoReconnectKnownController()
            }
        }
    }

    package static func sidecar(in controllers: [GCController]) -> GCController? {
        controllers.first(where: { $0.extendedGamepad is GCDualSenseGamepad })
    }

    private func attachGCSidecar() {
        let candidate = Self.sidecar(in: GCController.controllers())
        gcSidecarController = candidate
        guard let controller = candidate, let gp = controller.extendedGamepad else { return }
        gp.buttonMenu.preferredSystemGestureState = .disabled
        gp.buttonOptions?.preferredSystemGestureState = .disabled
        gp.buttonHome?.preferredSystemGestureState = .disabled
        if let ds = gp as? GCDualSenseGamepad {
            ds.touchpadButton.preferredSystemGestureState = .disabled
        }
        lastLightbarKey = ""
        syncLightbarColor()
    }

    private func startTickTimer() {
        guard tickTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.processTick(self.hidEngine.state)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func stopTickTimer() {
        tickTimer?.invalidate()
        tickTimer = nil
    }

    private func syncMouseButtons() {
        synthesizer.setLeftButton(down: heldClicks.values.contains(.left))
        synthesizer.setRightButton(down: heldClicks.values.contains(.right))
        synthesizer.setMiddleButton(down: heldClicks.values.contains(.center))
    }

    private func syncHeldModifiers() {
        synthesizer.setHeldModifiers(Set(heldModifiers.values))
    }

    private func speedPull(for target: ButtonBinding, pressed: Set<GamepadInputID>, hid: DualSenseHIDState) -> Double {
        var pull = 0.0
        for input in pressed where config.binding(for: input) == target {
            if input == .l2Press, hid.l2 > 0 {
                pull = max(pull, hid.l2)
            } else if input == .r2Press, hid.r2 > 0 {
                pull = max(pull, hid.r2)
            } else {
                pull = 1.0
            }
        }
        return pull
    }

    private func analogTriggerPull(for target: ButtonBinding, hid: DualSenseHIDState) -> Double {
        var pull = 0.0
        if config.binding(for: .l2Press) == target, hid.l2 > 0.06 {
            pull = max(pull, min(1.0, hid.l2))
        }
        if config.binding(for: .r2Press) == target, hid.r2 > 0.06 {
            pull = max(pull, min(1.0, hid.r2))
        }
        return pull
    }

    private func speedState(for hid: DualSenseHIDState, pressed: Set<GamepadInputID>? = nil) -> (layer: BindingLayer?, mult: Double) {
        let pressed = pressed ?? pressedInputs
        let slowActive = pressed.contains { config.binding(for: $0) == .sniperHold }
        let fastActive = pressed.contains { config.binding(for: $0) == .turboHold }
        activeSpeedLayerOrder.removeAll {
            ($0 == .chord && !slowActive) || ($0 == .fastChord && !fastActive)
        }
        // Same-frame double press appends fastChord before chord so `.last` tie-breaks to Gear 1 (`.chord`).
        if fastActive && !activeSpeedLayerOrder.contains(.fastChord) {
            activeSpeedLayerOrder.append(.fastChord)
        }
        if slowActive && !activeSpeedLayerOrder.contains(.chord) {
            activeSpeedLayerOrder.append(.chord)
        }

        let layer: BindingLayer?
        if slowActive && fastActive {
            layer = activeSpeedLayerOrder.last ?? .chord
        } else if slowActive {
            layer = .chord
        } else if fastActive {
            layer = .fastChord
        } else {
            layer = nil
        }

        switch layer {
        case .chord:
            let pull = min(1.0, max(speedPull(for: .sniperHold, pressed: pressed, hid: hid),
                                    analogTriggerPull(for: .sniperHold, hid: hid)))
            return (.chord, 1.0 + pull * (config.sniperScale - 1.0))
        case .fastChord:
            let pull = min(1.0, max(speedPull(for: .turboHold, pressed: pressed, hid: hid),
                                    analogTriggerPull(for: .turboHold, hid: hid)))
            return (.fastChord, 1.0 + pull * (config.turboScale - 1.0))
        case .primary, nil:
            // Continuous trigger gas/brake feathering before digital engage (>0.06 pull, without chord layer switch).
            let gear1Pull = analogTriggerPull(for: .sniperHold, hid: hid)
            let gear2Pull = analogTriggerPull(for: .turboHold, hid: hid)
            if gear2Pull > gear1Pull {
                return (nil, 1.0 + gear2Pull * (config.turboScale - 1.0))
            } else if gear1Pull > 0 {
                return (nil, 1.0 + gear1Pull * (config.sniperScale - 1.0))
            }
            return (nil, 1.0)
        }
    }

    private func syncZoom(speedMult: Double = 1.0) {
        let hasIn = heldZooms.values.contains(1)
        let hasOut = heldZooms.values.contains(-1)
        let dir = (hasIn ? 1 : 0) + (hasOut ? -1 : 0)
        synthesizer.setZoomDirection(dir, initialMagnitude: 0.08 * speedMult)
    }

    private func releaseInputs() {
        latchedBindings.removeAll()
        activeSpeedLayerOrder.removeAll()
        heldClicks.removeAll()
        heldModifiers.removeAll()
        heldZooms.removeAll()
        heldShortcuts.removeAll()
        syncMouseButtons()
        syncHeldModifiers()
        syncZoom()
        synthesizer.resetInput()
        stabilizationDeadline = 0
        cursorAccumulator.reset()
        scrollAccumulator.reset()
        touchpadContactID = nil
        lastTouchpadX = 0
        latchedTouchpadPressInput = nil
        touchpadTracker.reset()
    }

    // The device can send multiple frames per cursor tick. Dispatch each button edge once.
    package func processReport(_ hid: DualSenseHIDState) {
        if touchpadContactID != hid.touchpadContactID {
            touchpadTracker.reset()
            touchpadContactID = hid.touchpadContactID
        }
        if hid.touchpadActive {
            lastTouchpadX = hid.touchpadX
        }

        var currentPressed = hid.allPressedButtons
        if currentPressed.contains(.touchpadPress) {
            currentPressed.remove(.touchpadPress)
            let mapped: GamepadInputID
            if !config.touchpadSplitClickEnabled {
                mapped = .touchpadPress
            } else if let latched = latchedTouchpadPressInput, (latched == .touchpadLeft || latched == .touchpadRight) {
                mapped = latched
            } else {
                let sampleX = hid.touchpadActive ? hid.touchpadX : lastTouchpadX
                mapped = sampleX < 0 ? .touchpadLeft : .touchpadRight
            }
            latchedTouchpadPressInput = mapped
            currentPressed.insert(mapped)
        } else {
            latchedTouchpadPressInput = nil
        }
        if hid.l2 > 0.45 || (hid.l2 >= 0.25 && pressedInputs.contains(.l2Press)) {
            currentPressed.insert(.l2Press)
        }
        if hid.r2 > 0.45 || (hid.r2 >= 0.25 && pressedInputs.contains(.r2Press)) {
            currentPressed.insert(.r2Press)
        }
        // Seed wake-up / pause buttons already held at Bluetooth connect (e.g. PS button)
        // so waking the DualSense over Bluetooth never accidentally pauses control on the first frame.
        if awaitingInitialReport {
            awaitingInitialReport = false
            let wakeHeld = currentPressed.filter { $0 == .ps || config.binding(for: $0) == .toggleIntercept }
            if !wakeHeld.isEmpty {
                pressedInputs.formUnion(wakeHeld)
            }
        }
        let speed = speedState(for: hid, pressed: currentPressed)
        guard currentPressed != pressedInputs else { return }
        let newlyPressed = currentPressed.subtracting(pressedInputs)
        let newlyReleased = pressedInputs.subtracting(currentPressed)
        pressedInputs = currentPressed
        if !newlyPressed.isEmpty {
            lastPressedInput = GamepadInputID.allCases.first(where: { newlyPressed.contains($0) })
        } else if let last = lastPressedInput, !currentPressed.contains(last) {
            lastPressedInput = GamepadInputID.allCases.first(where: { currentPressed.contains($0) })
        }

        if !isDemoMode && config.interceptEnabled && !accessibilityTrusted && !newlyPressed.isEmpty {
            let trustedNow = DesktopEventSynthesizer.isAccessibilityTrusted()
            accessibilityTrusted = trustedNow
            if !trustedNow && !didAutoPromptForUntrustedInput {
                didAutoPromptForUntrustedInput = true
                requestAccessibilityPermission()
            }
        }

        let activeLayer = speed.layer
        func resolvePress(_ input: GamepadInputID) -> (layer: BindingLayer, binding: ButtonBinding) {
            if let activeLayer {
                let layerBinding = config.binding(for: input, layer: activeLayer)
                if !layerBinding.isUnbound {
                    return (activeLayer, layerBinding)
                }
            }
            return (.primary, config.binding(for: input))
        }

        // A pause edge owns this frame. Keep physical edges across pause until actual release.
        if !isRecordingShortcut && newlyPressed.contains(where: { resolvePress($0).binding == .toggleIntercept }) {
            config.interceptEnabled.toggle()
        } else if config.interceptEnabled {
            for input in newlyReleased {
                latchedBindings[input] = nil
                heldClicks[input] = nil
                heldModifiers[input] = nil
                heldZooms[input] = nil
                heldShortcuts[input] = nil
            }
            for input in GamepadInputID.allCases where newlyPressed.contains(input) {
                let resolved = resolvePress(input)
                latchedBindings[input] = resolved
                if !isRecordingShortcut, case .holdModifier(let target) = resolved.binding {
                    heldModifiers[input] = target
                }
            }
            // Apply modifier state before clicks/shortcuts so simultaneous Shift+Click or ⌘+⌫ carries the flag.
            syncHeldModifiers()
            for input in GamepadInputID.allCases where newlyPressed.contains(input) {
                let binding = latchedBindings[input]?.binding ?? config.binding(for: input)
                handleButtonPress(input, binding: binding)
            }
            syncMouseButtons()
            syncZoom(speedMult: speed.mult)
            if config.scrollStickMode(for: activeLayer) != .pinchZoom {
                synthesizer.driveStickZoom(delta: 0)
            }
        }
    }

    // MARK: - 120Hz Background-Safe HID Synthesis Loop

    package func processTick(_ hid: DualSenseHIDState) {
        guard hid.connected else { return }

        let lx = hid.leftX
        let ly = hid.leftY
        let rx = hid.rightX
        let ry = hid.rightY
        let l2 = hid.l2
        let r2 = hid.r2

        let speed = speedState(for: hid)
        let activeLayer = speed.layer
        let speedMult = config.interceptEnabled ? speed.mult : 1.0
        let tpActive = hid.touchpadActive
        let tpPoint = CGPoint(x: hid.touchpadX, y: hid.touchpadY)

        if config.interceptEnabled {
            let now = uptime()

            let (cursorX, cursorY) = config.swapSticks ? (rx, ry) : (lx, ly)
            let (scrollX, scrollY) = config.swapSticks ? (lx, ly) : (rx, ry)

            let stabilizing = config.clickStabilizationEnabled && (now < stabilizationDeadline)
            let maxCursorPxPerTick = 14.5 * config.cursorSpeed * speedMult
            var (dx, dy) = StickKinematics.computeCursorDelta(
                x: cursorX,
                y: cursorY,
                deadzone: config.deadzone,
                maxPxPerTick: maxCursorPxPerTick,
                stabilizing: stabilizing
            )

            if config.touchpadCursorEnabled {
                let tpDelta = touchpadTracker.update(
                    isTouching: tpActive,
                    x: hid.touchpadX,
                    y: hid.touchpadY,
                    gainPx: 260.0 * config.touchpadSensitivity * speedMult
                )
                dx += tpDelta.dx
                dy += tpDelta.dy
            } else {
                touchpadTracker.reset()
            }

            let (ix, iy) = cursorAccumulator.step(dx: dx, dy: dy)
            if ix != 0 || iy != 0 {
                let dragging = heldClicks.values.contains(.left)
                synthesizer.moveCursor(byDX: ix, dy: iy, isDragging: dragging)
            }

            let stickMode = config.scrollStickMode(for: activeLayer)
            switch stickMode {
            case .variableScroll:
                synthesizer.driveStickZoom(delta: 0)
                let (sdx, sdy) = StickKinematics.computeScrollDelta(
                    x: scrollX,
                    y: scrollY,
                    deadzone: max(config.deadzone, 0.10),
                    maxPxPerTick: 14.0 * config.scrollSpeed * speedMult,
                    invert: config.invertScroll
                )
                let (isx, isy) = scrollAccumulator.step(dx: sdx, dy: sdy)
                if isx != 0 || isy != 0 {
                    synthesizer.scroll(dx: isx, dy: isy)
                }
            case .pinchZoom:
                scrollAccumulator.reset()
                let zDelta = StickKinematics.computeStickZoomDelta(
                    y: scrollY,
                    deadzone: config.deadzone,
                    scrollSpeed: config.scrollSpeed
                )
                synthesizer.driveStickZoom(delta: zDelta)
            case .commandWheel:
                synthesizer.driveStickZoom(delta: 0)
                let wdy = StickKinematics.computeCommandWheelDelta(
                    y: scrollY,
                    deadzone: max(config.deadzone, 0.10),
                    maxPxPerTick: 14.0 * config.scrollSpeed
                )
                let (_, isy) = scrollAccumulator.step(dx: 0, dy: wdy)
                if isy != 0 {
                    synthesizer.scroll(dx: 0, dy: isy, extraFlags: .maskCommand)
                }
            }
            if !heldZooms.isEmpty {
                synthesizer.stepZoom(magnitude: 0.011 * speedMult)
            }
            if !heldShortcuts.isEmpty {
                let repeatInterval = max(0.022, 0.055 / max(0.15, speedMult))
                for input in GamepadInputID.allCases {
                    guard let entry = heldShortcuts[input], now >= entry.nextRepeatTime else { continue }
                    synthesizer.tapKey(keyCode: CGKeyCode(entry.shortcut.keyCode), flags: entry.shortcut.cgFlags, isRepeat: true)
                    heldShortcuts[input]?.nextRepeatTime = now + repeatInterval
                }
            }
        } else {
            touchpadTracker.reset()
        }

        syncLightbarColor(layer: config.interceptEnabled ? activeLayer : nil)

        let now = ProcessInfo.processInfo.systemUptime
        let buttonsChanged = telemetry.pressedInputs != pressedInputs
            || telemetry.lastPressedInput != lastPressedInput
            || telemetry.activeModifierLayer != activeLayer
        if buttonsChanged || (now - lastTelemetryPublish) >= (1.0 / 60.0) {
            lastTelemetryPublish = now
            let updated = LiveTelemetrySnapshot(
                connected: true,
                controllerName: hid.deviceName,
                transport: hid.transport,
                leftStick: CGPoint(x: lx, y: ly),
                rightStick: CGPoint(x: rx, y: ry),
                l2Value: l2,
                r2Value: r2,
                touchpadActive: tpActive,
                touchpadPoint: tpPoint,
                pressedInputs: pressedInputs,
                lastPressedInput: lastPressedInput,
                sniperMultiplier: speedMult,
                activeModifierLayer: activeLayer
            )
            if updated != telemetry {
                telemetry = updated
            }
        }
    }

    // MARK: - Universal Binding Dispatch

    private func handleButtonPress(_ input: GamepadInputID, binding: ButtonBinding) {
        switch binding {
        case .leftClick, .rightClick:
            if config.clickStabilizationEnabled {
                stabilizationDeadline = uptime() + 0.095
            }
            heldClicks[input] = binding == .leftClick ? .left : .right
        case .middleClick:
            heldClicks[input] = .center

        case .zoomIn:
            heldZooms[input] = 1
        case .zoomOut:
            heldZooms[input] = -1

        case .keyShortcut(let shortcut):
            guard !isRecordingShortcut else { return }
            synthesizer.tapKey(keyCode: CGKeyCode(shortcut.keyCode), flags: shortcut.cgFlags)
            heldShortcuts[input] = (shortcut, uptime() + 0.36)

        case .doubleTapModifier(let target):
            guard !isRecordingShortcut else { return }
            synthesizer.triggerDoubleTapModifier(target)

        case .missionControl:
            guard !isRecordingShortcut else { return }
            synthesizer.openMissionControl()

        case .centerCursor:
            synthesizer.centerCursorOnPrimaryDisplay()

        case .sniperHold, .turboHold, .toggleIntercept, .holdModifier, .none:
            break
        }
    }

    // MARK: - DualSense Lightbar Subtle State Feedback

    private func syncLightbarColor(layer: BindingLayer? = nil) {
        guard let light = gcSidecarController?.light else { return }
        let key: String
        let color: GCColor
        if !config.interceptEnabled {
            key = "paused"
            color = GCColor(red: 0.25, green: 0.14, blue: 0.02)
        } else if layer == .chord {
            key = "chord"
            color = GCColor(red: 0.88, green: 0.52, blue: 0.04)
        } else if layer == .fastChord {
            key = "fastChord"
            color = GCColor(red: 0.48, green: 0.18, blue: 0.92)
        } else {
            key = "active"
            color = GCColor(red: 0.08, green: 0.22, blue: 0.38)
        }
        if key != lastLightbarKey {
            lastLightbarKey = key
            light.color = color
        }
    }
}
