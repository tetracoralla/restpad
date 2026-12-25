import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

@MainActor
public final class DesktopEventSynthesizer {
    package var postEvent: (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }
    package var cursorLocation: @MainActor () -> CGPoint = {
        if let position = CGEvent(source: nil)?.location { return position }
        let position = NSEvent.mouseLocation
        return CGPoint(x: position.x, y: CGDisplayBounds(CGMainDisplayID()).height - position.y)
    }
    package var displayBounds: @MainActor () -> [CGRect] = activeDisplayBounds
    private let eventSource = CGEventSource(stateID: .hidSystemState)
    private var heldButtons: Set<CGMouseButton> = []
    private var lastLeftClickTime: TimeInterval = -.infinity
    private var lastLeftClickPoint: CGPoint = .zero
    private var leftClickCount: Int64 = 1

    private let keyboardSource = CGEventSource(stateID: .privateState)
    private var activeHeldModifiers: Set<ModifierTapTarget> = []
    private var activeZoomDirection: Int = 0
    private var openMagnifySign: Int = 0
    private var stickZoomActive: Bool = false
    private typealias Stroke = (code: CGKeyCode, flags: CGEventFlags, doubleTap: Bool, isRepeat: Bool)

    private static let gestureEventType = CGEventType(rawValue: 29)!
    private static let gestureHIDTypeField = CGEventField(rawValue: 110)!
    private static let gestureZoomDeltaField = CGEventField(rawValue: 113)!
    private static let gesturePhaseField = CGEventField(rawValue: 132)!
    package static let zoomHIDSubtype: Int64 = 8
    public static let synthesizedEventTag: Int64 = 0x5245_5354_5041_4401
    private var pending: [Stroke] = []
    private var keyboardTask: Task<Void, Never>?
    private var heldKey: Stroke?

    private var heldModifierFlags: CGEventFlags {
        activeHeldModifiers.reduce(into: CGEventFlags()) { $0.formUnion($1.cgFlag) }
    }

    public init() {
        eventSource?.localEventsSuppressionInterval = 0
        eventSource?.userData = Self.synthesizedEventTag
        keyboardSource?.localEventsSuppressionInterval = 0
        keyboardSource?.userData = Self.synthesizedEventTag
    }

    public static func isSynthesized(_ event: NSEvent) -> Bool {
        event.cgEvent?.getIntegerValueField(.eventSourceUserData) == synthesizedEventTag
    }

    isolated deinit { resetInput() }

    public static let accessibilitySettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    public static func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    public static func resolvedAppBundleURL(
        bundleURL: URL = Bundle.main.bundleURL,
        executableURL: URL? = Bundle.main.executableURL,
        currentDirectoryPath: String = FileManager.default.currentDirectoryPath
    ) -> URL {
        if bundleURL.pathExtension == "app" {
            return bundleURL
        }
        if var cursor = executableURL {
            for _ in 0..<5 {
                cursor = cursor.deletingLastPathComponent()
                if cursor.pathExtension == "app" {
                    return cursor
                }
            }
        }
        let distDevApp = URL(fileURLWithPath: currentDirectoryPath).appendingPathComponent("dist/Restpad Dev.app")
        if FileManager.default.fileExists(atPath: distDevApp.path) {
            return distDevApp
        }
        let installedApp = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications/Restpad.app")
        if FileManager.default.fileExists(atPath: installedApp.path) {
            return installedApp
        }
        return bundleURL
    }

    public static func openAccessibilitySettings() {
        NSWorkspace.shared.open(accessibilitySettingsURL)
    }

    /// When currently untrusted, asynchronously clear any stale ad-hoc cdhash entry in TCC
    /// so System Settings never misleads the user with a broken "already ON" switch,
    /// then open Privacy & Security -> Accessibility for one-drag authorization.
    public static func resetAndPromptAccessibility() {
        requestAccessibility(
            trusted: isAccessibilityTrusted(),
            bundleIdentifier: Bundle.main.bundleIdentifier ?? "dev.openadam.restpad",
            resetStaleGrant: resetAccessibilityTCCAsync,
            openSettings: { NSWorkspace.shared.open($0) }
        )
    }

    package static func requestAccessibility(
        trusted: Bool,
        bundleIdentifier: String = "dev.openadam.restpad",
        resetStaleGrant: @escaping @Sendable (String, @escaping @MainActor () -> Void) -> Void,
        openSettings: @escaping @MainActor (URL) -> Void
    ) {
        guard !trusted else { return }
        let url = accessibilitySettingsURL
        resetStaleGrant(bundleIdentifier) {
            openSettings(url)
        }
    }

    nonisolated private static func resetAccessibilityTCCAsync(
        bundleIdentifier: String,
        completion: @escaping @MainActor () -> Void
    ) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        proc.arguments = ["reset", "Accessibility", bundleIdentifier]
        proc.standardOutput = Pipe()
        proc.standardError = Pipe()
        proc.terminationHandler = { _ in
            Task { @MainActor in
                completion()
            }
        }
        do {
            try proc.run()
        } catch {
            Task { @MainActor in
                completion()
            }
        }
    }

    public func currentCursorLocation() -> CGPoint {
        cursorLocation()
    }

    public func moveCursor(byDX dx: Int32, dy: Int32, isDragging: Bool) {
        guard dx != 0 || dy != 0 else { return }
        let current = currentCursorLocation()
        let rawNext = CGPoint(x: current.x + CGFloat(dx), y: current.y + CGFloat(dy))
        let next = Self.clamp(rawNext, to: displayBounds())
        guard next != current else { return }
        let eventType: CGEventType, button: CGMouseButton
        if isDragging {
            (eventType, button) = (.leftMouseDragged, .left)
        } else if heldButtons.contains(.right) {
            (eventType, button) = (.rightMouseDragged, .right)
        } else if heldButtons.contains(.center) {
            (eventType, button) = (.otherMouseDragged, .center)
        } else {
            (eventType, button) = (.mouseMoved, .left)
        }
        guard let ev = CGEvent(
            mouseEventSource: eventSource,
            mouseType: eventType,
            mouseCursorPosition: next,
            mouseButton: button
        ) else { return }
        ev.setIntegerValueField(.mouseEventDeltaX, value: Int64(next.x - current.x))
        ev.setIntegerValueField(.mouseEventDeltaY, value: Int64(next.y - current.y))
        if !heldModifierFlags.isEmpty { ev.flags.formUnion(heldModifierFlags) }
        postEvent(ev)
    }

    public func centerCursorOnPrimaryDisplay() {
        let bounds = CGDisplayBounds(CGMainDisplayID())
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        CGWarpMouseCursorPosition(center)
        if let ev = CGEvent(
            mouseEventSource: eventSource,
            mouseType: .mouseMoved,
            mouseCursorPosition: center,
            mouseButton: .left
        ) {
            postEvent(ev)
        }
    }

    public func setLeftButton(down: Bool) {
        guard heldButtons.contains(.left) != down else { return }
        let loc = currentCursorLocation()
        let now = ProcessInfo.processInfo.systemUptime
        if down {
            let interval = NSEvent.doubleClickInterval
            let dist = hypot(loc.x - lastLeftClickPoint.x, loc.y - lastLeftClickPoint.y)
            if (now - lastLeftClickTime) <= interval && dist <= 8.0 {
                leftClickCount = min(leftClickCount + 1, 3)
            } else {
                leftClickCount = 1
            }
            lastLeftClickTime = now
            lastLeftClickPoint = loc
        }

        guard let ev = CGEvent(
            mouseEventSource: eventSource,
            mouseType: down ? .leftMouseDown : .leftMouseUp,
            mouseCursorPosition: loc,
            mouseButton: .left
        ) else { return }
        ev.setIntegerValueField(.mouseEventClickState, value: leftClickCount)
        if !heldModifierFlags.isEmpty { ev.flags.formUnion(heldModifierFlags) }
        if down { heldButtons.insert(.left) } else { heldButtons.remove(.left) }
        postEvent(ev)
    }

    public func setRightButton(down: Bool) {
        guard heldButtons.contains(.right) != down else { return }
        let loc = currentCursorLocation()
        guard let ev = CGEvent(
            mouseEventSource: eventSource,
            mouseType: down ? .rightMouseDown : .rightMouseUp,
            mouseCursorPosition: loc,
            mouseButton: .right
        ) else { return }
        ev.setIntegerValueField(.mouseEventClickState, value: 1)
        if !heldModifierFlags.isEmpty { ev.flags.formUnion(heldModifierFlags) }
        if down { heldButtons.insert(.right) } else { heldButtons.remove(.right) }
        postEvent(ev)
    }

    public func setMiddleButton(down: Bool) {
        guard heldButtons.contains(.center) != down else { return }
        let loc = currentCursorLocation()
        guard let ev = CGEvent(
            mouseEventSource: eventSource,
            mouseType: down ? .otherMouseDown : .otherMouseUp,
            mouseCursorPosition: loc,
            mouseButton: .center
        ) else { return }
        ev.setIntegerValueField(.mouseEventClickState, value: 1)
        if !heldModifierFlags.isEmpty { ev.flags.formUnion(heldModifierFlags) }
        if down { heldButtons.insert(.center) } else { heldButtons.remove(.center) }
        postEvent(ev)
    }

    public func scroll(dx: Int32, dy: Int32, extraFlags: CGEventFlags = []) {
        guard dx != 0 || dy != 0 else { return }
        guard let ev = CGEvent(
            scrollWheelEvent2Source: eventSource,
            units: .pixel,
            wheelCount: 2,
            wheel1: dy,
            wheel2: dx,
            wheel3: 0
        ) else { return }
        let flags = heldModifierFlags.union(extraFlags)
        if !flags.isEmpty { ev.flags.formUnion(flags) }
        postEvent(ev)
    }

    private func ensureMagnifySession(sign: Int) {
        guard openMagnifySign != sign else { return }
        if openMagnifySign != 0 {
            postMagnify(phase: .ended, magnification: 0)
            openMagnifySign = 0
        }
        if sign != 0 {
            postMagnify(phase: .began, magnification: 0)
            openMagnifySign = sign
        }
    }

    /// Synthesizes macOS trackpad two-finger pinch-to-zoom (`NSEvent.EventType.magnify`) centered at the live cursor.
    /// `direction > 0` spreads fingers (zoom in), `< 0` pinches inward (zoom out), `0` closes any open gesture.
    public func setZoomDirection(_ direction: Int, initialMagnitude: Double = 0.08) {
        let dir = direction > 0 ? 1 : (direction < 0 ? -1 : 0)
        guard dir != activeZoomDirection else { return }
        activeZoomDirection = dir
        if dir != 0 {
            stickZoomActive = false
            ensureMagnifySession(sign: dir)
            postMagnify(phase: .changed, magnification: Double(dir) * max(0.01, initialMagnitude))
        } else if !stickZoomActive {
            ensureMagnifySession(sign: 0)
        }
    }

    public func stepZoom(magnitude: Double) {
        guard activeZoomDirection != 0, magnitude > 0 else { return }
        ensureMagnifySession(sign: activeZoomDirection)
        postMagnify(phase: .changed, magnification: Double(activeZoomDirection) * magnitude)
    }

    public func driveStickZoom(delta: Double) {
        if abs(delta) < 0.00001 {
            stickZoomActive = false
            if activeZoomDirection == 0 {
                ensureMagnifySession(sign: 0)
            }
            return
        }
        guard activeZoomDirection == 0 else { return }
        stickZoomActive = true
        let sign = delta > 0 ? 1 : -1
        ensureMagnifySession(sign: sign)
        postMagnify(phase: .changed, magnification: delta)
    }

    private func postMagnify(phase: CGGesturePhase, magnification: Double) {
        guard let ev = CGEvent(source: eventSource) else { return }
        ev.type = Self.gestureEventType
        ev.location = currentCursorLocation()
        ev.setIntegerValueField(Self.gestureHIDTypeField, value: Self.zoomHIDSubtype)
        ev.setDoubleValueField(Self.gestureZoomDeltaField, value: magnification)
        ev.setIntegerValueField(Self.gesturePhaseField, value: Int64(phase.rawValue))
        if !heldModifierFlags.isEmpty { ev.flags.formUnion(heldModifierFlags) }
        postEvent(ev)
    }

    public func setHeldModifiers(_ targets: Set<ModifierTapTarget>) {
        guard targets != activeHeldModifiers else { return }
        for mod in ModifierTapTarget.allCases where activeHeldModifiers.contains(mod) && !targets.contains(mod) {
            activeHeldModifiers.remove(mod)
            postModifierFlagsChanged(for: mod)
        }
        for mod in ModifierTapTarget.allCases where targets.contains(mod) && !activeHeldModifiers.contains(mod) {
            activeHeldModifiers.insert(mod)
            postModifierFlagsChanged(for: mod)
        }
    }

    private func postModifierFlagsChanged(for mod: ModifierTapTarget) {
        guard let ev = CGEvent(keyboardEventSource: keyboardSource, virtualKey: mod.virtualKeyCode, keyDown: activeHeldModifiers.contains(mod)) else { return }
        ev.type = .flagsChanged
        ev.flags = heldModifierFlags
        ev.setIntegerValueField(.eventSourceUserData, value: Self.synthesizedEventTag)
        postEvent(ev)
    }

    public func tapKey(keyCode: CGKeyCode, flags: CGEventFlags = [], isRepeat: Bool = false) {
        enqueue((keyCode, flags.intersection(KeyShortcut.modifierMask), false, isRepeat))
    }

    public func triggerDoubleTapModifier(_ target: ModifierTapTarget) {
        enqueue((target.virtualKeyCode, target.cgFlag, true, false))
    }

    public func cancelQueuedRepeats(keyCode: CGKeyCode, flags: CGEventFlags) {
        let cleanFlags = flags.intersection(KeyShortcut.modifierMask)
        pending.removeAll { $0.isRepeat && $0.code == keyCode && $0.flags == cleanFlags }
    }

    public func cancelAllQueuedShortcuts() {
        pending.removeAll()
    }

    // Keep the release and both halves of a double tap together, even for simultaneous inputs.
    private func enqueue(_ stroke: Stroke) {
        if stroke.isRepeat && pending.reduce(0, { $0 + ($1.isRepeat ? 1 : 0) }) >= 32 {
            return
        }
        pending.append(stroke)
        guard keyboardTask == nil else { return }
        keyboardTask = Task { [weak self] in
            while !Task.isCancelled, let next = self?.pending.first {
                self?.pending.removeFirst()
                for tap in 0..<(next.doubleTap ? 2 : 1) {
                    if tap == 1 {
                        do { try await Task.sleep(for: .milliseconds(75)) } catch { return }
                    }
                    guard !Task.isCancelled else { return }
                    self?.send(next, down: true)
                    let holdMs = next.doubleTap ? 35 : (next.isRepeat ? 10 : 24)
                    do { try await Task.sleep(for: .milliseconds(holdMs)) } catch { return }
                    guard !Task.isCancelled else { return }
                    self?.send(next, down: false)
                }
            }
            if !Task.isCancelled { self?.keyboardTask = nil }
        }
    }

    private func send(_ stroke: Stroke, down: Bool) {
        guard let event = CGEvent(keyboardEventSource: keyboardSource, virtualKey: stroke.code, keyDown: down) else { return }
        if stroke.doubleTap {
            event.type = .flagsChanged
        } else if down && stroke.isRepeat {
            event.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
        }
        event.flags = down ? stroke.flags.union(heldModifierFlags) : heldModifierFlags
        event.setIntegerValueField(.eventSourceUserData, value: Self.synthesizedEventTag)
        heldKey = down ? stroke : nil
        postEvent(event)
    }

    package func resetInput() {
        lastLeftClickTime = -.infinity
        activeZoomDirection = 0
        stickZoomActive = false
        ensureMagnifySession(sign: 0)
        keyboardTask?.cancel()
        keyboardTask = nil
        pending.removeAll()
        if let heldKey { send(heldKey, down: false) }
        if !activeHeldModifiers.isEmpty { setHeldModifiers([]) }
    }

    public func openMissionControl() {
        let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: config)
    }

    private static func activeDisplayBounds() -> [CGRect] {
        var displayCount: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else { return [] }

        var displays = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        guard CGGetActiveDisplayList(displayCount, &displays, &displayCount) == .success else { return [] }
        return displays.prefix(Int(displayCount)).map { CGDisplayBounds($0) }.filter { !$0.isEmpty }
    }

    package static func clamp(_ point: CGPoint, to rects: [CGRect]) -> CGPoint {
        for rect in rects where rect.contains(point) {
            return point
        }

        // Clamp to the nearest active display rect so cursor can smoothly cross display seams
        // without getting stuck in dead space.
        var bestPoint = point
        var bestDist = CGFloat.greatestFiniteMagnitude
        for rect in rects {
            let cx = min(max(point.x, rect.minX), rect.maxX - 1)
            let cy = min(max(point.y, rect.minY), rect.maxY - 1)
            let d = hypot(point.x - cx, point.y - cy)
            if d < bestDist {
                bestDist = d
                bestPoint = CGPoint(x: cx, y: cy)
            }
        }
        return bestPoint
    }
}
