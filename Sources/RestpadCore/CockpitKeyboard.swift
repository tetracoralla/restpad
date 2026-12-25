import AppKit
import Carbon.HIToolbox
import Observation

package enum ActiveModalKind: Equatable {
    case settings(initialTab: SettingsModalTab)
    case bluetooth
    case accessibility
}

package enum SettingsModalTab: Equatable {
    case calibration
    case keymap
}

package enum StageGalleryFilter: String, Equatable, Sendable {
    case all
    case spatialPhysics
    case gameRealms
    case custom

    package var title: String {
        title(in: .zh)
    }

    package func title(in lang: ResolvedLanguage) -> String {
        switch self {
        case .all: return lang.pick("全部", "All")
        case .spatialPhysics: return lang.pick("物理空间", "Physics")
        case .gameRealms: return lang.pick("游境意象", "Realms")
        case .custom: return lang.pick("自定义", "Custom")
        }
    }
}

/// Shared by the window and the menu bar, including when an existing window is reopened.
@MainActor @Observable
package final class CockpitPresentation {
    package var modal: ActiveModalKind? {
        didSet {
            dismissPopovers()
            syncFocusedSlider()
        }
    }
    package var recordingInput: GamepadInputID?
    package var recordingLayer: BindingLayer = .primary
    package var feelExpanded = false {
        didSet {
            if feelExpanded {
                recordingInput = nil
                recordingLayer = .primary
                galleryExpanded = false
            }
            syncFocusedSlider()
        }
    }
    package var galleryExpanded = false {
        didSet {
            if galleryExpanded {
                recordingInput = nil
                recordingLayer = .primary
                feelExpanded = false
            }
            syncFocusedSlider()
        }
    }
    package var galleryFilter: StageGalleryFilter = .all
    package var advancedCalibrationExpanded = false {
        didSet { syncFocusedSlider() }
    }
    package var focusedSlider: CalibrationSliderID?

    package var visibleSliders: [CalibrationSliderID] {
        switch modal {
        case .settings(initialTab: .calibration):
            return advancedCalibrationExpanded
                ? CalibrationSliderID.allCases
                : [.cursorSpeed, .scrollSpeed, .sniperScale, .turboScale]
        case nil:
            return feelExpanded ? [.cursorSpeed, .scrollSpeed, .sniperScale, .turboScale] : []
        default:
            return []
        }
    }

    package init(
        modal: ActiveModalKind? = nil,
        recordingInput: GamepadInputID? = nil,
        recordingLayer: BindingLayer = .primary,
        feelExpanded: Bool = false,
        galleryExpanded: Bool = false
    ) {
        self.modal = modal
        self.recordingInput = recordingInput
        self.recordingLayer = recordingLayer
        self.feelExpanded = feelExpanded
        self.galleryExpanded = galleryExpanded
        syncFocusedSlider()
    }

    package func openGallery() {
        modal = nil
        recordingInput = nil
        recordingLayer = .primary
        feelExpanded = false
        galleryExpanded = true
    }

    package func filteredThemes(in available: [ResolvedStageTheme]) -> [ResolvedStageTheme] {
        switch galleryFilter {
        case .all:
            return available
        case .spatialPhysics:
            return available.filter { $0.preset?.category == .spatialPhysics }
        case .gameRealms:
            return available.filter { $0.preset?.category == .gameRealms }
        case .custom:
            let customs = available.filter { !$0.isBuiltIn }
            return customs.isEmpty ? available : customs
        }
    }

    package func select(_ input: GamepadInputID?, layer: BindingLayer = .primary) {
        if input != nil {
            feelExpanded = false
            galleryExpanded = false
        }
        if let input, input == recordingInput && layer == recordingLayer {
            recordingInput = nil
            recordingLayer = .primary
        } else {
            recordingInput = input
            recordingLayer = input == nil ? .primary : layer
        }
    }

    package func dismissPopovers() {
        recordingInput = nil
        recordingLayer = .primary
        feelExpanded = false
        galleryExpanded = false
    }

    package func setSettingsTab(_ tab: SettingsModalTab) {
        recordingInput = nil
        recordingLayer = .primary
        modal = .settings(initialTab: tab)
    }

    package func cycleSlider(_ delta: Int) {
        let sliders = visibleSliders
        guard !sliders.isEmpty else {
            focusedSlider = nil
            return
        }
        guard let current = focusedSlider, let idx = sliders.firstIndex(of: current) else {
            focusedSlider = delta >= 0 ? sliders.first : sliders.last
            return
        }
        let next = (idx + delta % sliders.count + sliders.count) % sliders.count
        focusedSlider = sliders[next]
    }

    private func syncFocusedSlider() {
        let sliders = visibleSliders
        if sliders.isEmpty {
            focusedSlider = nil
        } else if let current = focusedSlider, sliders.contains(current) {
            return
        } else {
            focusedSlider = sliders.first
        }
    }
}

/// One local monitor per cockpit, including its settings popover. The fading card never owns input.
@MainActor
package final class CockpitKeyboard: NSView {
    package enum Action: Equatable {
        case record(GamepadInputID, ButtonBinding)
        case dismissRecorder
        case stepSlider(Int)
        case cycleSlider(Int)
        case toggleZen, settings, keymap, bluetooth, settingsTab(SettingsModalTab), toggleIntercept, escape
    }

    package var onAction: ((Action) -> Bool)?
    package var recordingInput: GamepadInputID? {
        didSet {
            if oldValue != recordingInput { resetTaps() }
            syncSystemShortcutCapture()
        }
    }
    package private(set) var isCapturingSystemShortcuts: Bool = false
    package weak var popoverView: NSView?
    package weak var stageView: NSView?
    package var isModalOpen: Bool = false
    package var splitTouchpad: Bool = false

    private var monitor: Any?
    private var mouseMonitor: Any?
    private var observers: [NSObjectProtocol] = []
    private var held: (code: UInt16, time: TimeInterval)?
    private var firstTap: (target: ModifierTapTarget, time: TimeInterval)?

    // Dual-layer system shortcut capture (active ONLY while recording in the focused cockpit window).
    private var symbolicHotKeyToken: UnsafeMutableRawPointer?
    private var eventTap: CFMachPort?
    private var eventTapSource: CFRunLoopSource?
    private var swallowedKeyCodes: Set<UInt16> = []
    private var pushSymbolicHotKeyHook: () -> UnsafeMutableRawPointer? = {
        PushSymbolicHotKeyMode(OptionBits(kHIHotKeyModeAllDisabled))
    }
    private var popSymbolicHotKeyHook: (UnsafeMutableRawPointer) -> Void = { token in
        PopSymbolicHotKeyMode(token)
    }
    private var captureEligibilityOverride: (() -> Bool)?
    private var eventTapEnabledForCapture: Bool = true

    private static let nonFnModifierMask: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]

    private var shouldCaptureSystemShortcuts: Bool {
        guard recordingInput != nil else { return false }
        if let override = captureEligibilityOverride {
            return override()
        }
        guard let window else { return false }
        return window.isVisible && window.isKeyWindow && (NSApp?.isActive ?? false)
    }

    package func setSystemCaptureHooksForTesting(
        isEligible: (() -> Bool)? = nil,
        push: @escaping () -> UnsafeMutableRawPointer?,
        pop: @escaping (UnsafeMutableRawPointer) -> Void,
        installEventTap: Bool = false
    ) {
        stopSystemShortcutCapture()
        captureEligibilityOverride = isEligible
        pushSymbolicHotKeyHook = push
        popSymbolicHotKeyHook = pop
        eventTapEnabledForCapture = installEventTap
        syncSystemShortcutCapture()
    }

    package override func hitTest(_ point: NSPoint) -> NSView? { nil }

    package override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeMonitor()
        guard let window else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            guard let self, let window = self.window, window.isVisible,
                  event.window === window || (self.recordingInput != nil && event.window?.parent === window)
            else { return event }
            if self.eventTap != nil && self.recordingInput != nil {
                return event
            }
            return self.handle(event) ? nil : event
        }
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            guard let self, let window = self.window, window.isVisible,
                  event.window === window
            else { return event }
            return self.handleMouseDown(event) ? nil : event
        }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.syncSystemShortcutCapture() }
            },
            center.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.stopSystemShortcutCapture()
                    guard self.recordingInput != nil else { return }
                    _ = self.onAction?(.dismissRecorder)
                }
            },
            center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.syncSystemShortcutCapture() }
            },
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stopSystemShortcutCapture() }
            },
        ]
        syncSystemShortcutCapture()
    }

    isolated deinit { removeMonitor() }

    private func removeMonitor() {
        stopSystemShortcutCapture()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        mouseMonitor = nil
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
        resetTaps()
    }

    private func syncSystemShortcutCapture() {
        if shouldCaptureSystemShortcuts {
            if symbolicHotKeyToken == nil {
                symbolicHotKeyToken = pushSymbolicHotKeyHook()
                isCapturingSystemShortcuts = symbolicHotKeyToken != nil
            }
            if eventTapEnabledForCapture && eventTap == nil && DesktopEventSynthesizer.isAccessibilityTrusted() {
                installEventTap()
            }
        } else {
            stopSystemShortcutCapture()
        }
    }

    private func stopSystemShortcutCapture() {
        if let token = symbolicHotKeyToken {
            symbolicHotKeyToken = nil
            isCapturingSystemShortcuts = false
            popSymbolicHotKeyHook(token)
        } else {
            isCapturingSystemShortcuts = false
        }
        removeEventTap()
        swallowedKeyCodes.removeAll()
    }

    private func installEventTap() {
        guard eventTap == nil else { return }
        let mask = CGEventMask(
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue)
        )
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, cgEvent, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(cgEvent) }
                nonisolated(unsafe) let rawEvent = cgEvent
                let swallow = MainActor.assumeIsolated {
                    let keyboard = Unmanaged<CockpitKeyboard>.fromOpaque(userInfo).takeUnretainedValue()
                    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                        if keyboard.shouldCaptureSystemShortcuts, let activeTap = keyboard.eventTap {
                            CGEvent.tapEnable(tap: activeTap, enable: true)
                        }
                        return false
                    }
                    return keyboard.handleCGEvent(type: type, cgEvent: rawEvent)
                }
                return swallow ? nil : Unmanaged.passUnretained(cgEvent)
            },
            userInfo: userInfo
        ) else { return }
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            return
        }
        eventTap = tap
        eventTapSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func removeEventTap() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source = eventTapSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
            CFMachPortInvalidate(tap)
        } else if let source = eventTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTapSource = nil
        eventTap = nil
    }

    /// Processes a session-head `CGEvent` while shortcut recording is active.
    /// Returns `true` when the event must be swallowed before system launchers or AppKit see it.
    package func handleCGEvent(type: CGEventType, cgEvent: CGEvent) -> Bool {
        let keyCode = UInt16(cgEvent.getIntegerValueField(.keyboardEventKeycode))
        let isSynthesized = cgEvent.getIntegerValueField(.eventSourceUserData) == DesktopEventSynthesizer.synthesizedEventTag
        if type == .keyUp {
            if swallowedKeyCodes.remove(keyCode) != nil {
                return true
            }
            if recordingInput != nil && isSynthesized {
                return true
            }
            return false
        }
        guard recordingInput != nil else { return false }
        if isSynthesized {
            if type == .keyDown {
                swallowedKeyCodes.insert(keyCode)
                return true
            }
            return false
        }
        switch type {
        case .flagsChanged:
            if let nsEvent = NSEvent(cgEvent: cgEvent) {
                _ = handle(nsEvent)
            }
            return false
        case .keyDown:
            if let nsEvent = NSEvent(cgEvent: cgEvent) {
                _ = handle(nsEvent)
            }
            swallowedKeyCodes.insert(keyCode)
            return true
        default:
            return false
        }
    }

    /// Dismisses an open shortcut recorder immediately on any mouse-down outside the popover card
    /// (except clicks directly on a DualSense button when on the main stage, which switch/toggle that button).
    /// Returns `true` to consume the event (inside Settings modal), or `false` to pass through.
    package func handleMouseDown(_ event: NSEvent) -> Bool {
        guard recordingInput != nil else { return false }
        let pt = event.locationInWindow

        if let pop = popoverView, pop.window != nil {
            let local = pop.convert(pt, from: nil)
            if pop.bounds.insetBy(dx: -2, dy: -2).contains(local) {
                return false
            }
        }

        if !isModalOpen, let stg = stageView, stg.window != nil {
            let local = stg.convert(pt, from: nil)
            if stg.bounds.contains(local) {
                let u = Double(local.x / max(1, stg.bounds.width))
                let v = Double(local.y / max(1, stg.bounds.height))
                if DualSenseLayoutMap.hitTest(u: u, v: v, splitTouchpad: splitTouchpad) != nil {
                    return false
                }
            }
        }

        _ = onAction?(.dismissRecorder)
        return isModalOpen
    }

    package func handle(_ event: NSEvent) -> Bool {
        let flags = CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue)).intersection(KeyShortcut.modifierMask)
        if let input = recordingInput {
            // Reject keyboard/modifier events synthesized by Restpad itself so DualSense buttons never overwrite bindings.
            if DesktopEventSynthesizer.isSynthesized(event) {
                return true
            }
            if event.type == .flagsChanged {
                if let tap = modifierTap(event, flags: flags) {
                    _ = onAction?(.record(input, .doubleTapModifier(tap)))
                }
                return false
            }
            guard event.type == .keyDown else { return false }
            // AppKit also sets .function for arrows and function keys without a physical fn press.
            var recordedFlags = flags
            if held?.code != 0x3F { recordedFlags.remove(.maskSecondaryFn) }
            resetTaps()
            guard !event.isARepeat else { return true }
            let display = KeyShortcutFormatter.format(keyCode: event.keyCode, modifiersRaw: recordedFlags.rawValue,
                                                      characters: event.charactersIgnoringModifiers)
            let shortcut = KeyShortcut(keyCode: event.keyCode, modifiersRaw: recordedFlags.rawValue, display: display)
            return onAction?(.record(input, .keyShortcut(shortcut))) == true
        }

        guard event.type == .keyDown else { return false }

        // AppKit stamps .function/.numericPad on arrow keys; inspect only explicit Cmd/Opt/Ctrl/Shift modifiers.
        let navFlags = flags.intersection(Self.nonFnModifierMask)
        switch event.keyCode {
        case 0x7B, 0x7C: // ← / → fine-step active slider (±0.01, or ±0.05 with Shift)
            if navFlags.isEmpty || navFlags == .maskShift {
                let magnitude = navFlags == .maskShift ? 5 : 1
                let delta = event.keyCode == 0x7B ? -magnitude : magnitude
                return onAction?(.stepSlider(delta)) == true
            }
        case 0x7E, 0x7D: // ↑ / ↓ cycle active slider
            if navFlags.isEmpty {
                return onAction?(.cycleSlider(event.keyCode == 0x7E ? -1 : 1)) == true
            }
        case 0x30: // Tab / ⇧Tab cycle active slider
            if navFlags.isEmpty || navFlags == .maskShift {
                return onAction?(.cycleSlider(navFlags == .maskShift ? -1 : 1)) == true
            }
        default:
            break
        }

        let ch = event.charactersIgnoringModifiers?.lowercased()
        let action: Action
        if flags == .maskCommand && ch == "\\" {
            action = .toggleZen
        } else if flags == .maskCommand && ch == "," {
            action = .settings
        } else if flags == .maskCommand && ch == "k" {
            action = .keymap
        } else if flags == .maskCommand && ch == "b" {
            action = .bluetooth
        } else if flags == .maskCommand && ch == "1" {
            action = .settingsTab(.calibration)
        } else if flags == .maskCommand && ch == "2" {
            action = .settingsTab(.keymap)
        } else if flags == [.maskShift, .maskCommand] && ch == "p" {
            action = .toggleIntercept
        } else if event.keyCode == 53 && navFlags.isEmpty {
            action = .escape
        } else {
            return false
        }
        return event.isARepeat || onAction?(action) == true
    }

    private func resetTaps() {
        held = nil
        firstTap = nil
    }

    private func modifierTap(_ event: NSEvent, flags: CGEventFlags) -> ModifierTapTarget? {
        let target: ModifierTapTarget
        switch event.keyCode {
        case 0x3F: target = .fn
        case 0x3A, 0x3D: target = .option
        case 0x37, 0x36: target = .command
        case 0x3B, 0x3E: target = .control
        case 0x38, 0x3C: target = .shift
        default: resetTaps(); return nil
        }
        if flags == target.cgFlag && held == nil {
            held = (event.keyCode, event.timestamp)
            return nil
        }
        guard flags.isEmpty, let press = held, press.code == event.keyCode,
              (0...0.42).contains(event.timestamp - press.time) else {
            resetTaps()
            return nil
        }
        held = nil
        if let firstTap, firstTap.target == target, (0...0.42).contains(event.timestamp - firstTap.time) {
            self.firstTap = nil
            return target
        }
        firstTap = (target, press.time)
        return nil
    }
}
