import AppKit
import CoreGraphics
import GameController
import IOBluetooth
import Foundation
import RestpadCore
import SwiftUI

private var passed = 0
private var failed = 0

@MainActor
private func expect(_ condition: Bool, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
    if condition {
        passed += 1
    } else {
        failed += 1
        fputs("FAIL [\(file):\(line)]: \(message)\n", stderr)
    }
}

// 1. StickKinematics: deadzone filtering
let dz = StickKinematics.computeCursorDelta(
    x: 0.05, y: 0.05, deadzone: 0.08, maxPxPerTick: 16.0, stabilizing: false
)
expect(dz.dx == 0 && dz.dy == 0, "Input inside radial deadzone must yield zero delta")

// 2. StickKinematics: Y-axis inversion (+Y stick up -> -dy CoreGraphics up)
let up = StickKinematics.computeCursorDelta(
    x: 0.0, y: 0.85, deadzone: 0.08, maxPxPerTick: 16.0, stabilizing: false
)
expect(abs(up.dx) < 0.0001 && up.dy < -5.0, "Pushing stick UP must produce negative CG dy (got \(up))")

// 3. StickKinematics: dual-zone non-linear micro-aim precision
let half = StickKinematics.computeCursorDelta(
    x: 0.50, y: 0.0, deadzone: 0.08, maxPxPerTick: 20.0, stabilizing: false
)
let full = StickKinematics.computeCursorDelta(
    x: 1.0, y: 0.0, deadzone: 0.08, maxPxPerTick: 20.0, stabilizing: false
)
expect(half.dx > 0 && half.dx < full.dx * 0.35, "Half tilt should be gentle micro-aim (<35% full speed)")

// 4. StickKinematics: stick zoom & command-wheel curves (deadzone, +Y in / -Y out, non-linear curve)
let zoomDZ = StickKinematics.computeStickZoomDelta(y: 0.09, deadzone: 0.08, scrollSpeed: 0.5)
let zoomHalf = StickKinematics.computeStickZoomDelta(y: 0.55, deadzone: 0.08, scrollSpeed: 0.5)
let zoomFull = StickKinematics.computeStickZoomDelta(y: 1.0, deadzone: 0.08, scrollSpeed: 0.5)
let zoomDown = StickKinematics.computeStickZoomDelta(y: -1.0, deadzone: 0.08, scrollSpeed: 0.5)
expect(zoomDZ == 0, "Stick zoom inside clamped 0.10 deadzone yields zero delta")
expect(zoomHalf > 0 && zoomFull > 0 && zoomHalf < zoomFull * 0.40,
       "Stick zoom +Y zooms in with smooth non-linear micro-control (half=\(zoomHalf), full=\(zoomFull))")
expect(zoomDown < 0 && abs(zoomDown + zoomFull) < 0.000001,
       "Stick zoom -Y zooms out symmetrically to +Y")

let cmdDZ = StickKinematics.computeCommandWheelDelta(y: 0.09, deadzone: 0.08, maxPxPerTick: 10.0)
let cmdHalf = StickKinematics.computeCommandWheelDelta(y: 0.55, deadzone: 0.08, maxPxPerTick: 10.0)
let cmdFull = StickKinematics.computeCommandWheelDelta(y: 1.0, deadzone: 0.08, maxPxPerTick: 10.0)
let cmdDown = StickKinematics.computeCommandWheelDelta(y: -1.0, deadzone: 0.08, maxPxPerTick: 10.0)
expect(cmdDZ == 0 && cmdHalf > 0 && cmdFull > 0 && cmdHalf < cmdFull * 0.45 &&
       cmdDown < 0 && abs(cmdDown + cmdFull) < 0.000001,
       "Command-wheel delta filters deadzone, maps +Y -> +, -Y -> -, with non-linear curve")

// 5. StickKinematics: click stabilization freezes minor tremor but permits deliberate drag
let tremor = StickKinematics.computeCursorDelta(
    x: 0.22, y: 0.12, deadzone: 0.08, maxPxPerTick: 20.0, stabilizing: true
)
let drag = StickKinematics.computeCursorDelta(
    x: 0.65, y: 0.0, deadzone: 0.08, maxPxPerTick: 20.0, stabilizing: true
)
expect(tremor.dx == 0 && tremor.dy == 0, "Minor stick tremor during click stabilization must freeze")
expect(drag.dx > 1.0, "Intentional drag deflection must still move during click stabilization")

// 6. Scroll delta direction & inversion (unified 2D natural panning on both vertical and horizontal axes)
let scrNormal = StickKinematics.computeScrollDelta(x: 0, y: 0.8, deadzone: 0.1, maxPxPerTick: 12, invert: false)
let scrInvert = StickKinematics.computeScrollDelta(x: 0, y: 0.8, deadzone: 0.1, maxPxPerTick: 12, invert: true)
let scrDownNormal = StickKinematics.computeScrollDelta(x: 0, y: -0.8, deadzone: 0.1, maxPxPerTick: 12, invert: false)
let scrDownInvert = StickKinematics.computeScrollDelta(x: 0, y: -0.8, deadzone: 0.1, maxPxPerTick: 12, invert: true)
expect(scrNormal.dy < 0 && scrInvert.dy > 0 && abs(scrNormal.dy + scrInvert.dy) < 0.0001 &&
       scrDownNormal.dy > 0 && scrDownInvert.dy < 0 && abs(scrDownNormal.dy + scrDownInvert.dy) < 0.0001,
       "Stick up/down invert flips vertical scroll sign cleanly")
let scrLeft = StickKinematics.computeScrollDelta(x: -0.8, y: 0, deadzone: 0.1, maxPxPerTick: 12, invert: false)
let scrRight = StickKinematics.computeScrollDelta(x: 0.8, y: 0, deadzone: 0.1, maxPxPerTick: 12, invert: false)
let scrLeftInvert = StickKinematics.computeScrollDelta(x: -0.8, y: 0, deadzone: 0.1, maxPxPerTick: 12, invert: true)
let scrRightInvert = StickKinematics.computeScrollDelta(x: 0.8, y: 0, deadzone: 0.1, maxPxPerTick: 12, invert: true)
expect(scrLeft.dx < 0 && scrRight.dx > 0 && abs(scrLeft.dx + scrRight.dx) < 0.0001 &&
       scrLeftInvert.dx > 0 && scrRightInvert.dx < 0 &&
       abs(scrLeft.dx + scrLeftInvert.dx) < 0.0001 && abs(scrRight.dx + scrRightInvert.dx) < 0.0001,
       "All 4 directions (up/down/left/right) flip simultaneously under invertScroll")

// 7. SubpixelAccumulator smooth micro-stepping
var acc = SubpixelAccumulator()
var totalIX: Int32 = 0
for _ in 0..<10 {
    let step = acc.step(dx: 0.25, dy: -0.5)
    totalIX += step.ix
}
expect(totalIX == 2, "10 ticks of 0.25 px should accumulate to 2 integer pixels")

// 8. TouchpadTracker suppresses touch-down jump and tracks relative moves
var tp = TouchpadTracker()
let firstTouch = tp.update(isTouching: true, x: 0.72, y: -0.40, gainPx: 200)
let secondMove = tp.update(isTouching: true, x: 0.77, y: -0.35, gainPx: 200)
let spikeJump = tp.update(isTouching: true, x: -0.60, y: 0.50, gainPx: 200)
expect(firstTouch.dx == 0 && firstTouch.dy == 0, "Initial touchpad contact must not jump cursor")
expect(abs(secondMove.dx - 10.0) < 0.001 && abs(secondMove.dy + 10.0) < 0.001, "Relative touchpad motion must invert Y and scale properly")
expect(spikeJump.dx == 0 && spikeJump.dy == 0, "Large single-frame discontinuity must be suppressed")

// 9. Exhaustive DualSenseLayoutMap hit-testing across unified (18 controls) and split-touchpad (19 controls) modes
for input in GamepadInputID.activeCases(splitTouchpad: false) {
    let a = DualSenseLayoutMap.anchor(for: input)
    let hit = DualSenseLayoutMap.hitTest(u: a.u, v: a.v, splitTouchpad: false)
    expect(hit == input, "Unified hit test at \(input) anchor (\(a.u), \(a.v)) must return \(input), got \(String(describing: hit))")
}
for input in GamepadInputID.activeCases(splitTouchpad: true) {
    let a = DualSenseLayoutMap.anchor(for: input)
    let hit = DualSenseLayoutMap.hitTest(u: a.u, v: a.v, splitTouchpad: true)
    expect(hit == input, "Split-touchpad hit test at \(input) anchor (\(a.u), \(a.v)) must return \(input), got \(String(describing: hit))")
}
// Verify empty canvas corners and lower center gap return nil (never falsely hit .ps!)
expect(DualSenseLayoutMap.hitTest(u: 0.04, v: 0.04) == nil, "Top-left empty margin must hit nil")
expect(DualSenseLayoutMap.hitTest(u: 0.96, v: 0.04) == nil, "Top-right empty margin must hit nil")
expect(DualSenseLayoutMap.hitTest(u: 0.50, v: 0.85) == nil, "Bottom center empty space must hit nil")
expect(DualSenseLayoutMap.hitTest(u: 0.42, v: 0.20, splitTouchpad: false) == .touchpadPress, "Unified touchpad interior hits touchpadPress")
expect(DualSenseLayoutMap.hitTest(u: 0.42, v: 0.20, splitTouchpad: true) == .touchpadLeft &&
       DualSenseLayoutMap.hitTest(u: 0.58, v: 0.20, splitTouchpad: true) == .touchpadRight,
       "Split touchpad cleanly separates left and right halves")
expect(DualSenseLayoutMap.hitTest(u: 0.505, v: 0.20, prior: .touchpadLeft, splitTouchpad: true) == .touchpadLeft &&
       DualSenseLayoutMap.hitTest(u: 0.515, v: 0.20, prior: .touchpadLeft, splitTouchpad: true) == .touchpadRight,
       "Split touchpad center seam hysteresis holds current half across small tremor and flips cleanly past threshold")

// 10. Universal KeyShortcutFormatter & ButtonBinding persistence
expect(KeyShortcutFormatter.format(keyCode: 0x24, modifiersRaw: 0) == "↩", "Return formats as ↩")
expect(KeyShortcutFormatter.format(keyCode: 0x35, modifiersRaw: 0) == "Esc", "Escape formats as Esc")
expect(KeyShortcutFormatter.format(keyCode: 0x09, modifiersRaw: CGEventFlags.maskCommand.rawValue) == "⌘V", "Cmd+V formats as ⌘V")
expect(KeyShortcutFormatter.format(keyCode: 0x7E, modifiersRaw: CGEventFlags.maskControl.rawValue) == "⌃↑", "Ctrl+Up formats as ⌃↑")

var cfg = RestpadConfig()
expect(cfg.binding(for: .cross) == .keyShortcut(KeyShortcut(keyCode: 0x35)), "Cross defaults to Esc")
expect(cfg.binding(for: .circle) == .doubleTapModifier(.fn), "Circle defaults to fn × 2")
expect(cfg.binding(for: .square) == .keyShortcut(KeyShortcut(keyCode: 0x33)), "Square defaults to Backspace")
expect(cfg.binding(for: .triangle) == .keyShortcut(KeyShortcut(keyCode: 0x24)), "Triangle defaults to Return")
expect(cfg.binding(for: .l1) == .turboHold, "L1 defaults to Gear 2 (.turboHold)")
expect(cfg.binding(for: .r1) == .rightClick, "R1 defaults to right click")
expect(cfg.binding(for: .l2Press) == .sniperHold, "L2 defaults to Gear 1 (.sniperHold)")
expect(cfg.cursorSpeed == 0.35 && cfg.scrollSpeed == 0.32 && cfg.sniperScale == 2.20 && cfg.turboScale == 3.80,
       "Out-of-box defaults use 2-stage boost profile: cursor 0.35, scroll 0.32, Gear 1 2.20×, Gear 2 3.80×")
expect(cfg.binding(for: .r2Press) == .leftClick && cfg.binding(for: .touchpadPress) == .leftClick, "R2 and Touchpad default to left click")
expect(cfg.binding(for: .dpadUp) == .keyShortcut(KeyShortcut(keyCode: 0x7E)) &&
       cfg.binding(for: .dpadDown) == .keyShortcut(KeyShortcut(keyCode: 0x7D)) &&
       cfg.binding(for: .dpadLeft) == .keyShortcut(KeyShortcut(keyCode: 0x7B)) &&
       cfg.binding(for: .dpadRight) == .keyShortcut(KeyShortcut(keyCode: 0x7C)),
       "D-Pad defaults to arrow keys ↑ ↓ ← →")
expect(cfg.binding(for: .l3) == .zoomOut && cfg.binding(for: .r3) == .zoomIn, "L3/R3 default to zoomOut/zoomIn")
expect(cfg.binding(for: .create) == .keyShortcut(KeyShortcut(keyCode: 0x06, modifiersRaw: CGEventFlags.maskCommand.rawValue)) &&
       cfg.binding(for: .options) == .keyShortcut(KeyShortcut(keyCode: 0x06, modifiersRaw: CGEventFlags([.maskShift, .maskCommand]).rawValue)),
       "Create/Options default to ⌘Z / ⇧⌘Z")
expect(cfg.binding(for: .ps) == .missionControl, "PS defaults to Mission Control")

let tmpFile = FileManager.default.temporaryDirectory
    .appendingPathComponent("restpad-check-\(UUID().uuidString).json")
defer { try? FileManager.default.removeItem(at: tmpFile) }
cfg.cursorSpeed = 0.92
cfg.hudClearedZenMode = true
cfg.bindings[.square] = .keyShortcut(KeyShortcut(keyCode: 0x08, modifiersRaw: CGEventFlags.maskCommand.rawValue))
do {
    try cfg.save(to: tmpFile)
    let reloaded = RestpadConfig.load(from: tmpFile)
    expect(reloaded == cfg, "Config save/load round-trip must preserve universal bindings & Zen state")
} catch {
    expect(false, "Config save threw unexpected error: \(error)")
}

// 11. DualSenseHIDEngine hat switch decoding
expect(DualSenseHIDEngine.decodeHatSwitch(0) == [.dpadUp], "Hat 0 -> Up")
expect(DualSenseHIDEngine.decodeHatSwitch(1) == [.dpadUp, .dpadRight], "Hat 1 -> Up+Right")
expect(DualSenseHIDEngine.decodeHatSwitch(2) == [.dpadRight], "Hat 2 -> Right")
expect(DualSenseHIDEngine.decodeHatSwitch(4) == [.dpadDown], "Hat 4 -> Down")
expect(DualSenseHIDEngine.decodeHatSwitch(6) == [.dpadLeft], "Hat 6 -> Left")
expect(DualSenseHIDEngine.decodeHatSwitch(8).isEmpty, "Hat 8 -> neutral")

// 12. DualSenseHIDEngine USB (0x01) & Bluetooth (0x31) raw touchpad report parsing
var usbReport = [UInt8](repeating: 0, count: 64)
usbReport[0] = 0x01
usbReport[33] = 0x05
usbReport[34] = UInt8(960 & 0xFF)
usbReport[35] = UInt8(((960 >> 8) & 0x0F) | ((540 & 0x0F) << 4))
usbReport[36] = UInt8((540 >> 4) & 0xFF)
if let parsedUSB = DualSenseHIDEngine.parseTouchpadFromHIDReport(usbReport) {
    expect(parsedUSB.active && abs(parsedUSB.x) < 0.01 && abs(parsedUSB.y) < 0.01, "USB center touch normalizes near (0,0)")
} else {
    expect(false, "USB 0x01 report must parse")
}

var btReport = [UInt8](repeating: 0, count: 78)
btReport[0] = 0x31
btReport[34] = 0x80
if let parsedBTInactive = DualSenseHIDEngine.parseTouchpadFromHIDReport(btReport) {
    expect(!parsedBTInactive.active, "BT bit 7 set -> inactive")
} else {
    expect(false, "BT 0x31 inactive report must parse")
}

btReport[34] = 0x02
btReport[35] = UInt8(1919 & 0xFF)
btReport[36] = UInt8(((1919 >> 8) & 0x0F) | ((0 & 0x0F) << 4))
btReport[37] = 0
if let parsedBTActive = DualSenseHIDEngine.parseTouchpadFromHIDReport(btReport) {
    expect(parsedBTActive.active && parsedBTActive.x > 0.98 && parsedBTActive.y > 0.98, "BT top-right normalizes near (+1,+1)")
} else {
    expect(false, "BT 0x31 active report must parse")
}

// Real previous releases encoded [GamepadInputID: DesktopAction] as alternating strings.
do {
    func loadFixture(_ json: String) throws -> RestpadConfig {
        try Data(json.utf8).write(to: tmpFile)
        return RestpadConfig.load(from: tmpFile)
    }
    let legacy = try loadFixture(#"{"interceptEnabled":false,"bindings":["cross","rightClick","circle","none","triangle","copy","r1","retiredAction"]}"#)
    expect(!legacy.interceptEnabled && legacy.binding(for: .cross) == .rightClick && legacy.binding(for: .circle) == .none,
           "Preserve legacy remaps and explicit unbindings even beside retired actions")
    expect(legacy.binding(for: .triangle) == .keyShortcut(KeyShortcut(keyCode: 8, modifiersRaw: 1 << 20)),
           "Legacy copy becomes the portable Command-C shortcut")
    try legacy.save(to: tmpFile)
    expect(RestpadConfig.load(from: tmpFile) == legacy, "Migrated bindings round-trip through the current encoder")

    let retiredLatch = try loadFixture(#"{"bindings":["cross",{"keyShortcut":{"_0":{"display":"Esc","keyCode":53,"modifiersRaw":0}}},"l1",{"dragLatch":{}},"r1",{"rightClick":{}}]}"#)
    expect(retiredLatch.binding(for: .l1) == .none &&
           retiredLatch.binding(for: .r1) == .rightClick &&
           retiredLatch.binding(for: .cross) == .keyShortcut(KeyShortcut(keyCode: 53)),
           "Retired dragLatch migrates cleanly to unbound (.none) without altering customized sibling bindings")
    try retiredLatch.save(to: tmpFile)
    let reloadedUnbound = RestpadConfig.load(from: tmpFile)
    expect(reloadedUnbound.binding(for: .l1) == .none && reloadedUnbound.binding(for: .r1) == .rightClick,
           "Explicit unbound (.none) state persists cleanly across save/load restarts")
    let partial = try loadFixture(#"{"bindings":["cross",{"middleClick":{}},"futureButton",{},"square",{"unknown":{}},"ps",{"none":{}}]}"#)
    expect(partial.binding(for: .cross) == .middleClick && partial.binding(for: .ps) == .none,
           "One unknown button or corrupt action must not reset unrelated remaps")
    let invalid = try loadFixture(#"{"interceptEnabled":false,"cursorSpeed":"fast","scrollSpeed":1.15}"#)
    expect(!invalid.interceptEnabled && invalid.scrollSpeed == 1.15 && invalid.cursorSpeed == 0.35,
           "A mistyped setting must not silently reactivate a paused controller")
    let extreme = try loadFixture(#"{"cursorSpeed":1e100,"scrollSpeed":-2,"touchpadSensitivity":1e100,"deadzone":3,"sniperScale":-1}"#)
    expect(extreme.cursorSpeed == 1.5 && extreme.scrollSpeed == 0.15 && extreme.touchpadSensitivity == 1.8 &&
           extreme.deadzone == 0.25 && extreme.sniperScale == 0.15, "Keep persisted gains within slider limits before Int32 conversion")
    let dirty = try JSONDecoder().decode(KeyShortcut.self, from: Data(#"{"keyCode":9,"modifiersRaw":1048577,"display":"⌘V"}"#.utf8))
    expect(dirty.cgFlags == .maskCommand, "Decoding must strip unrelated device bits just like a new shortcut")
} catch {
    expect(false, "Config migration failed: \(error)")
}

// Whole reports, with distinct stick, axis, packet-counter and button bytes.
do {
    let engine = DualSenseHIDEngine()
    let usb = NSObject(), bt = NSObject()
    let usbID = ObjectIdentifier(usb), btID = ObjectIdentifier(bt)
    engine.activate(usbID, name: "USB", transport: "USB")
    var wired = usbReport
    wired[1...10] = [255, 1, 128, 255, 0, 255, 255, 0x21, 0x09, 0x02]
    engine.handleRawReport(wired, from: usbID)
    expect(engine.state.leftX == 1 && engine.state.leftY == 1 && engine.state.rightX == 0 && engine.state.rightY == -1 &&
           engine.state.l2 == 0 && engine.state.r2 == 1 && engine.state.touchpadActive &&
           engine.state.allPressedButtons == [.cross, .l1, .r2Press, .touchpadPress, .dpadUp, .dpadRight],
           "USB full state must include sticks, hat, triggers and buttons from one frame")

    engine.activate(btID, name: "BT", transport: "Bluetooth")
    var wireless = btReport
    wireless[1...11] = [0xFF, 128, 128, 255, 1, 255, 0, 0, 0xD8, 0xF6, 0x01]
    engine.handleRawReport(wireless, from: btID)
    expect(engine.state.rightX == 1 && engine.state.rightY == 1 && engine.state.l2 == 1 && engine.state.r2 == 0 &&
           engine.state.allPressedButtons == [.square, .circle, .triangle, .r1, .l2Press, .create, .options, .l3, .r3, .ps],
           "Extended Bluetooth 0x31 cannot rely on generic HID elements for gamepad controls")
    let prior = engine.state
    engine.handleRawReport(wired, from: usbID)
    expect(engine.state == prior, "A report from the old controller must not change the new controller")
    expect(DualSenseHIDEngine.parseTouchpadFromHIDReport(Array(wired.prefix(37))) == nil &&
           DualSenseHIDEngine.parseTouchpadFromHIDReport(Array(wireless.prefix(60))) == nil,
           "Truncated reports must not generate contact")
    let basic: [UInt8] = [1, 128, 128, 1, 128, 0x42, 0x10, 0, 10, 200]
    for packet in [basic, basic + Array(repeating: 0, count: 68)] {
        engine.handleRawReport(packet, from: btID)
        expect(engine.state.rightX == -1 && engine.state.allPressedButtons == [.circle, .create, .dpadRight] &&
               engine.state.r2 == 200.0 / 255 && !engine.state.touchpadActive &&
               DualSenseHIDEngine.parseTouchpadFromHIDReport(packet) == nil,
               "Short and padded Bluetooth 0x01 have a different layout and no touch contacts")
    }
    engine.stop()
    engine.handleRawReport(wireless, from: btID)
    expect(engine.state == DualSenseHIDState(), "Stopping clears the device state and rejects late reports")
}

// Drive the actual coordinator with HID samples and collect real CGEvents without posting to the desktop.
@MainActor
private final class ControllerRun {
    let pad = DualSenseCoordinator(demoConfig: RestpadConfig(), demoTelemetry: .init(), demoBluetooth: .init())
    var events: [CGEvent] = []
    var eventTimes: [TimeInterval] = []
    var types: [CGEventType] { events.map(\.type) }
    init() {
        pad.synthesizer.cursorLocation = { CGPoint(x: 50, y: 50) }
        pad.synthesizer.postEvent = { [weak self] in
            self?.eventTimes.append(ProcessInfo.processInfo.systemUptime)
            self?.events.append($0)
        }
    }

    func tick(
        _ buttons: Set<GamepadInputID> = [],
        l2: Double = 0,
        r2: Double = 0,
        x: Double = 0,
        y: Double = 0,
        rx: Double = 0,
        ry: Double = 0,
        tpActive: Bool = false,
        tpX: Double = 0,
        tpY: Double = 0
    ) {
        var sample = DualSenseHIDState()
        sample.connected = true
        sample.buttons = buttons
        sample.leftX = x
        sample.leftY = y
        sample.rightX = rx
        sample.rightY = ry
        sample.l2 = l2
        sample.r2 = r2
        sample.touchpadActive = tpActive
        sample.touchpadX = tpX
        sample.touchpadY = tpY
        pad.processReport(sample)
        pad.processTick(sample)
    }
}

do {
    let run = ControllerRun()
    run.pad.setBinding(.toggleIntercept, for: .ps)
    run.tick([.ps])
    run.tick([.ps])
    expect(!run.pad.config.interceptEnabled, "Holding PS across ticks must not immediately undo pause")
    run.tick()
    run.tick([.ps])
    expect(run.pad.config.interceptEnabled, "A fresh PS press must resume control")
}
do {
    let run = ControllerRun()
    run.pad.setBinding(.middleClick, for: .r3)
    run.tick([.r2Press])
    run.tick([.r2Press, .r1])
    run.tick([.r2Press, .r1, .r3])
    run.pad.config.interceptEnabled = false
    expect(run.types == [.leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseUp, .rightMouseUp, .otherMouseUp],
           "Pausing in the HUD or menu must release every held button immediately")
    run.tick([.r2Press, .r1, .r3])
    run.pad.config.interceptEnabled = true
    run.tick([.r2Press, .r1, .r3])
    run.tick()
    expect(run.events.count == 6, "Resume must not replay held buttons or leave pending releases")
}
do {
    let run = ControllerRun()
    run.tick([.r2Press])
    run.tick([.r2Press, .touchpadPress])
    run.pad.setBinding(.rightClick, for: .r2Press)
    expect(run.types == [.leftMouseDown], "Rebinding one of two left owners must keep the other down")
    run.tick([.r2Press])
    expect(run.types == [.leftMouseDown, .leftMouseUp], "The last unchanged owner must release the old click")
    run.tick()
    run.tick([.r2Press])
    run.pad.resetDefaultBindings()
    expect(run.types == [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp],
           "Reset while held releases the original action and never synthesizes the replacement")
}
// Unbound (.none) freedom: pressing/holding/releasing emits zero events; rebinding a held click to .none releases cleanly.
do {
    let run = ControllerRun()
    run.pad.setBinding(.none, for: .l1)
    run.tick([.l1], x: 0)
    run.tick()
    expect(run.events.isEmpty, "Pressing and releasing an unbound (.none) button must emit zero desktop events")

    run.tick([.r2Press])
    run.pad.setBinding(.none, for: .r2Press)
    expect(run.types == [.leftMouseDown, .leftMouseUp],
           "Clearing a currently held click button to .none must immediately release the mouse button")
    run.tick([.r2Press])
    run.tick()
    expect(run.types == [.leftMouseDown, .leftMouseUp],
           "Subsequent presses on the cleared (.none) button remain silent")
}
// Out-of-the-box default bindings: L2 Gear 1 (.sniperHold) + L1 Gear 2 (.turboHold), R2 Left-Drag, L3 ZoomOut, R3 ZoomIn.
do {
    let run = ControllerRun()
    run.tick([.l1])
    expect(run.events.isEmpty && run.pad.telemetry.activeModifierLayer == .fastChord,
           "Default L1 (按住二档) engages Gear 2 fastChord layer without emitting desktop actions")
    run.tick([.l1, .r2Press])
    run.tick([.l1])
    run.tick()
    expect(run.types == [.leftMouseDown, .leftMouseUp] &&
           run.events.allSatisfy { $0.flags.intersection([.maskShift, .maskCommand, .maskAlternate, .maskControl]).isEmpty },
           "Default L1 Gear 2 trigger + R2 (left click) emits clean click with no modifier flags")

    let shiftRun = ControllerRun()
    shiftRun.pad.setBinding(.holdModifier(.shift), for: .l1)
    shiftRun.tick([.l1])
    shiftRun.tick([.l1, .r2Press], x: 1)
    shiftRun.tick([.l1])
    shiftRun.tick()
    expect(shiftRun.types == [.flagsChanged, .leftMouseDown, .leftMouseDragged, .leftMouseUp, .flagsChanged] &&
           shiftRun.events[1].flags.contains(.maskShift) && shiftRun.events[3].flags.contains(.maskShift) &&
           shiftRun.events[4].flags.isEmpty,
           "Explicit L1 hold Shift still brackets mouseDown/dragged/up with Shift flag then clears cleanly")
}
do {
    let run = ControllerRun()
    run.pad.setBinding(.holdModifier(.command), for: .l1)
    run.tick([.l1, .square]) // Hold Command + Square (⌫ Backspace)
    waitForEvents { run.events.count >= 3 }
    expect(run.types == [.flagsChanged, .keyDown, .keyUp],
           "Simultaneous Command + Backspace must emit flagsChanged before keyDown/keyUp")
    expect(run.events[0].flags == .maskCommand &&
           run.events[1].flags == .maskCommand &&
           run.events[1].getIntegerValueField(.keyboardEventKeycode) == 0x33 &&
           run.events[2].flags == .maskCommand,
           "Command modifier must stamp onto Backspace keyDown and stay held across keyUp while L1 remains pressed")
    run.pad.setBinding(.none, for: .l1)
    expect(run.types.last == .flagsChanged && run.events.last?.flags.isEmpty == true,
           "Clearing a currently held modifier button to .none must release the modifier immediately")
}
do {
    let run = ControllerRun()
    run.pad.setBinding(.holdModifier(.shift), for: .l1)
    run.tick([.l1])
    run.pad.handleHIDConnectionChange(connected: true, name: "Replacement", transport: "Bluetooth")
    expect(run.types == [.flagsChanged, .flagsChanged] && run.events.last?.flags.isEmpty == true,
           "A direct USB to Bluetooth replacement must release held modifiers without a disconnect tick")
    run.tick([.l1])
    run.pad.handleHIDConnectionChange(connected: false, name: "", transport: "Bluetooth")
    expect(!run.pad.telemetry.connected && run.events.last?.flags.isEmpty == true,
           "Disconnect releases held modifiers and clears telemetry immediately")
}
do {
    let run = ControllerRun()
    run.tick(r2: 0.60)
    run.tick([.r2Press], r2: 0.31)
    run.tick(r2: 0.30)
    run.tick(r2: 0.23)
    expect(run.types == [.leftMouseDown, .leftMouseUp], "Analog/digital overlap and hysteresis must give a single click")
    run.tick([.r2Press])
    run.pad.handleHIDConnectionChange(connected: false, name: "", transport: "USB")
    run.tick(r2: 0.30)
    expect(run.types == [.leftMouseDown, .leftMouseUp, .leftMouseDown, .leftMouseUp],
           "A new controller in the R2 hysteresis band must not inherit a digital press")
}
do {
    func gear1CursorX(r2: Double = 0, buttons: Set<GamepadInputID> = [], squareAsGear1: Bool = false) -> Int64 {
        let run = ControllerRun()
        if squareAsGear1 { run.pad.setBinding(.sniperHold, for: .square) }
        else { run.pad.setBinding(.sniperHold, for: .r2Press) }
        for _ in 0..<8 { run.tick(buttons, r2: r2, x: 0.85) }
        return run.events.filter { $0.type == .mouseMoved }.reduce(Int64(0)) { $0 + abs($1.getIntegerValueField(.mouseEventDeltaX)) }
    }
    let normal = gear1CursorX(r2: 0)
    let r2Full = gear1CursorX(r2: 1.0)
    let r2Half = gear1CursorX(r2: 0.5)
    let squareDigital = gear1CursorX(buttons: [.square], squareAsGear1: true)
    expect(normal < r2Half && r2Half < r2Full, "Reassigned R2 .sniperHold uses continuous analog pull for Gear 1 feathering")
    expect(abs(Double(squareDigital) - Double(r2Full)) <= 2, "Digital .square .sniperHold applies full Gear 1 multiplier without L2 trigger")
}
do {
    let run = ControllerRun()
    run.tick([.r1], x: 1)
    run.tick()
    run.pad.setBinding(.middleClick, for: .r1)
    run.tick([.r1], x: 1)
    expect(run.types == [.rightMouseDown, .rightMouseDragged, .rightMouseUp, .otherMouseDown, .otherMouseDragged],
           "Movement during a right or middle hold must carry the correct dragged event type")
}
expect(DualSenseCoordinator.sidecar(in: [GCController.withExtendedGamepad()]) == nil,
       "An unrelated controller must not receive gesture overrides or lightbar commands")

do {
    let run = ControllerRun()
    run.pad.setBinding(.toggleIntercept, for: .ps)
    run.tick([.r2Press, .ps])
    run.tick([.r2Press, .ps])
    expect(run.events.isEmpty && !run.pad.config.interceptEnabled, "A simultaneous pause takes precedence over clicks")
}
// Holding PS while DualSense wakes up over Bluetooth must NOT trigger toggleIntercept.
do {
    let run = ControllerRun()
    run.pad.setBinding(.toggleIntercept, for: .ps)
    run.pad.handleHIDConnectionChange(connected: true, name: "DualSense Wireless Controller", transport: "Bluetooth")
    run.tick([.ps]) // First HID report while PS is still held during Bluetooth wake-up
    expect(run.pad.config.interceptEnabled && run.events.isEmpty,
           "PS already held in the initial Bluetooth wake-up report must not pause control")
    run.tick() // Release PS
    run.tick([.ps]) // Fresh deliberate press after wake-up
    expect(!run.pad.config.interceptEnabled,
           "A fresh PS press after releasing the wake-up hold must toggle pause normally")
}
do {
    let run = ControllerRun()
    run.pad.setBinding(.holdModifier(.shift), for: .l1)
    run.tick([.l1])
    run.pad.config.interceptEnabled = false
    expect(run.types == [.flagsChanged, .flagsChanged] && run.events.last?.flags.isEmpty == true,
           "Pausing while a modifier is held must release the modifier immediately")
}
do {
    var outputs: [CGEventType] = []
    var run: ControllerRun? = ControllerRun()
    run?.pad.synthesizer.postEvent = { outputs.append($0.type) }
    run?.tick([.r1])
    run = nil
    expect(outputs == [.rightMouseDown, .rightMouseUp], "Destroying the coordinator must end a live hold")
}
do {
    let run = ControllerRun()
    run.pad.setBinding(.middleClick, for: .l2Press)
    run.tick([.l2Press])
    run.tick(l2: 0.35)
    run.pad.handleHIDConnectionChange(connected: true, name: "Replacement", transport: "USB")
    run.tick(l2: 0.35)
    expect(run.types == [.otherMouseDown, .otherMouseUp], "L2 hysteresis cannot cross a hot swap")
}

do {
    let run = ControllerRun()
    let synth = run.pad.synthesizer
    let primary = CGRect(x: 0, y: 0, width: 100, height: 100)
    let left = CGRect(x: -80, y: -30, width: 80, height: 100)
    synth.displayBounds = { [primary, left] }
    synth.cursorLocation = { CGPoint(x: 2, y: 10) }
    synth.moveCursor(byDX: -6, dy: -14, isDragging: false)
    expect(run.events.last?.location == CGPoint(x: -4, y: -4), "Cursor crosses an offset display seam with negative coordinates")
    synth.cursorLocation = { CGPoint(x: 2, y: 95) }
    synth.moveCursor(byDX: -6, dy: 12, isDragging: false)
    expect(run.events.last?.location == CGPoint(x: 0, y: 99) &&
           run.events.last?.getIntegerValueField(.mouseEventDeltaX) == -2 &&
           run.events.last?.getIntegerValueField(.mouseEventDeltaY) == 4,
           "CGEvent deltas must reflect actual movement after clamping in a display gap")
    synth.cursorLocation = { CGPoint(x: 99, y: 99) }
    synth.moveCursor(byDX: 2, dy: 8, isDragging: true)
    expect(run.events.count == 2, "Do not emit phantom drag motion at an immovable corner")
    synth.scroll(dx: -4, dy: 7)
    expect(run.events.last?.getIntegerValueField(.scrollWheelEventPointDeltaAxis1) == 7 &&
           run.events.last?.getIntegerValueField(.scrollWheelEventPointDeltaAxis2) == -4 &&
           run.events.last?.getIntegerValueField(.scrollWheelEventIsContinuous) == 1, "Scroll wheel uses signed Y then X in pixel units")
}
do {
    let run = ControllerRun()
    run.tick([.r2Press]); run.tick()
    run.tick([.r2Press]); run.tick()
    expect(run.events.map { $0.getIntegerValueField(.mouseEventClickState) } == [1, 1, 2, 2], "Double-click counts pair each down with its up")
    run.pad.handleHIDConnectionChange(connected: true, name: "New", transport: "Bluetooth")
    run.tick([.r2Press])
    expect(run.events.last?.getIntegerValueField(.mouseEventClickState) == 1, "The new device's first click starts a new sequence")
}

@MainActor
private func waitForEvents(_ condition: () -> Bool, timeout: TimeInterval = 1) {
    let until = Date().addingTimeInterval(timeout)
    while !condition() && Date() < until { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
}
do {
    let run = ControllerRun()
    let synth = run.pad.synthesizer
    synth.triggerDoubleTapModifier(.option)
    synth.tapKey(keyCode: 9, flags: [.maskCommand, .maskAlphaShift, .maskNumericPad])
    waitForEvents { run.events.count == 6 }
    expect(run.types == [.flagsChanged, .flagsChanged, .flagsChanged, .flagsChanged, .keyDown, .keyUp],
           "Queued shortcuts must not interleave with modifier taps")
    expect(run.events.map(\.flags) == [.maskAlternate, [], .maskAlternate, [], .maskCommand, []],
           "Modifier releases and shortcut key-up must be clean, without caps/number pad leakage")
    if run.events.count == 6 {
        let times = run.eventTimes
        expect(times[1] >= times[0] + 0.030 && times[2] >= times[1] + 0.065 &&
               times[3] >= times[2] + 0.030, "Modifier taps must include real down time and a released interval")
    }
}
do {
    let run = ControllerRun()
    run.tick([.circle])
    waitForEvents { !run.events.isEmpty }
    run.pad.config.interceptEnabled = false
    expect(run.events.map(\.flags) == [.maskSecondaryFn, []], "Pause must release an in-flight fn tap synchronously")
    RunLoop.main.run(until: Date().addingTimeInterval(0.18))
    expect(run.types == [.flagsChanged, .flagsChanged], "A cancelled double tap must not send its second press")
}

do {
    @MainActor final class ActionRecorder {
        var actions: [String] = []
    }
    let recorder = ActionRecorder()
    func request(_ trusted: Bool) {
        DesktopEventSynthesizer.requestAccessibility(
            trusted: trusted,
            bundleIdentifier: "dev.openadam.restpad",
            resetStaleGrant: { bundleID, done in
                Task { @MainActor in
                    recorder.actions.append("reset:\(bundleID)")
                    done()
                }
            },
            openSettings: { url in
                recorder.actions.append(url.absoluteString)
            }
        )
    }
    request(true)
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    expect(recorder.actions.isEmpty, "An already authorized app must leave Accessibility settings and TCC alone")
    request(false)
    let deadline = Date().addingTimeInterval(0.4)
    while recorder.actions.count < 2 && Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
    }
    expect(recorder.actions == ["reset:dev.openadam.restpad", "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"],
           "Untrusted request clears stale ad-hoc TCC entry before opening Accessibility pane")

    let packaged = DesktopEventSynthesizer.resolvedAppBundleURL(
        bundleURL: URL(fileURLWithPath: "/Applications/Restpad.app"),
        executableURL: URL(fileURLWithPath: "/Applications/Restpad.app/Contents/MacOS/Restpad"),
        currentDirectoryPath: "/tmp"
    )
    expect(packaged.path == "/Applications/Restpad.app", "Packaged bundle URL resolves directly to Restpad.app")

    let nestedExe = DesktopEventSynthesizer.resolvedAppBundleURL(
        bundleURL: URL(fileURLWithPath: "/tmp/Restpad.app/Contents/MacOS"),
        executableURL: URL(fileURLWithPath: "/tmp/Restpad.app/Contents/MacOS/Restpad"),
        currentDirectoryPath: "/tmp"
    )
    expect(nestedExe.path == "/tmp/Restpad.app", "Executable inside an .app bundle resolves to the enclosing .app")
}
do {
    let run = ControllerRun()
    run.pad.synthesizer.triggerDoubleTapModifier(.command)
    waitForEvents { run.events.count == 4 }
    expect(run.types == Array(repeating: .flagsChanged, count: 4) && run.events.map(\.flags) == [.maskCommand, [], .maskCommand, []] &&
           run.events.allSatisfy { $0.getIntegerValueField(.keyboardEventKeycode) == 0x37 },
           "Command double tap has two clean left-command press/release cycles")
}

// Coordinates measured on the 923×633 PNG, independent of the implementation's anchors.
private func artworkHit(_ x: Double, _ y: Double) -> GamepadInputID? {
    DualSenseLayoutMap.hitTest(u: x / 923, v: y / 633)
}
let artworkControls: [(GamepadInputID, Double, Double)] = [
    (.l2Press, 191, 36), (.r2Press, 732, 36), (.l1, 191, 55), (.r1, 732, 55),
    (.create, 259, 100), (.options, 664, 100), (.touchpadPress, 461, 130),
    (.dpadUp, 191, 143), (.dpadDown, 191, 241), (.dpadLeft, 143, 193), (.dpadRight, 239, 193),
    (.triangle, 732, 130), (.circle, 795, 193), (.cross, 732, 255), (.square, 670, 193),
    (.l3, 323, 313), (.r3, 600, 313), (.ps, 461, 309),
]
for (input, x, y) in artworkControls {
    expect(artworkHit(x, y) == input, "Visible center at (\(x), \(y)) must select \(input)")
}
for (x, y) in [(151.0, 47.0), (228, 33)] {
    expect(artworkHit(x, y) == .l2Press && artworkHit(923 - x, y) == .r2Press, "Both upper strips follow the sloped shoulder seam")
    expect(artworkHit(x, y + 13) == .l1 && artworkHit(923 - x, y + 13) == .r1, "Lower shoulder strips stay distinct near both ends")
}
expect(artworkHit(191, 5) == nil && artworkHit(732, -3) == nil, "Clear space above the shoulders must not grab a press")
expect(artworkHit(300, 68) == .touchpadPress && artworkHit(623, 68) == .touchpadPress &&
       artworkHit(461, 40) == .touchpadPress && artworkHit(461, 219) == .touchpadPress,
       "Visible touchpad edges remain clickable")
expect(artworkHit(309, 210) == nil && artworkHit(614, 210) == nil && artworkHit(191, 193) == nil,
       "Touchpad cutouts and the D-pad center are empty")
expect(artworkHit(266, 111) == .create && artworkHit(657, 111) == .options && artworkHit(289, 125) == nil,
       "Create and Options stay separate from the touchpad")

// Verify exact physical contour paths for D-pad, shoulders, and Create/Options, plus magnetic seam hysteresis.
do {
    let contourCases: [(GamepadInputID, Double, Double, Double, Double)] = [
        (.dpadUp, 191, 143, 191, 241),
        (.dpadDown, 191, 241, 191, 143),
        (.dpadLeft, 143, 193, 239, 193),
        (.dpadRight, 239, 193, 143, 193),
        (.l2Press, 191, 36, 191, 55),
        (.l1, 191, 55, 191, 36),
        (.r2Press, 732, 36, 732, 55),
        (.r1, 732, 55, 732, 36),
        (.create, 259, 100, 340, 100),
        (.options, 664, 100, 580, 100),
    ]
    for (input, ix, iy, ox, oy) in contourCases {
        guard let contour = DualSenseLayoutMap.contourPath(for: input) else {
            expect(false, "Expected exact contourPath for \(input)")
            continue
        }
        expect(contour.contains(CGPoint(x: ix / 923, y: iy / 633)), "Contour for \(input) must contain its own center")
        expect(!contour.contains(CGPoint(x: ox / 923, y: oy / 633)), "Contour for \(input) must exclude its neighbor")
    }
    // Magnetic seam hysteresis at x = 191 (seam = 44):
    // Cold hit at y = 40.5 hits L2, but hovering L1 holds L1 across a small 3.5px tremor, flipping cleanly at y = 37.5.
    expect(DualSenseLayoutMap.hitTest(u: 191 / 923, v: 40.5 / 633, prior: nil) == .l2Press,
           "Cold hit above seam selects L2")
    expect(DualSenseLayoutMap.hitTest(u: 191 / 923, v: 40.5 / 633, prior: .l1) == .l1,
           "Magnetic hysteresis holds L1 across a small tremor over the seam")
    expect(DualSenseLayoutMap.hitTest(u: 191 / 923, v: 37.5 / 633, prior: .l1) == .l2Press,
           "Deliberate upward move past hysteresis flips cleanly from L1 to L2")
    expect(DualSenseLayoutMap.hitTest(u: 191 / 923, v: 47.5 / 633, prior: .l2Press) == .l2Press,
           "Magnetic hysteresis holds L2 across a small tremor below the seam")
    expect(DualSenseLayoutMap.hitTest(u: 191 / 923, v: 50.5 / 633, prior: .l2Press) == .l1,
           "Deliberate downward move past hysteresis flips cleanly from L2 to L1")
    expect(DualSenseLayoutMap.shoulderSibling(for: .l1) == .l2Press &&
           DualSenseLayoutMap.shoulderSibling(for: .r2Press) == .r1 &&
           DualSenseLayoutMap.shoulderSibling(for: .cross) == nil,
           "Shoulder sibling mapping pairs L1/L2 and R1/R2 cleanly")
}

for size in [CGSize(width: 960, height: 620), CGSize(width: 1060, height: 680), CGSize(width: 1600, height: 900)] {
    let w = min(size.width * 0.46, 500), h = w * 633 / 923
    let stage = CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2 - 4, width: w, height: h)
    for input in GamepadInputID.allCases {
        let tip = DualSenseLayoutMap.tooltipCenter(for: input, size: stage.size)
        let pill = CGRect(x: stage.minX + tip.x - 68, y: stage.minY + tip.y - 13, width: 136, height: 26)
        expect(CGRect(origin: .zero, size: size).insetBy(dx: 18, dy: 65).contains(pill) &&
               !artworkControls.contains { _, x, y in
                   pill.insetBy(dx: -14, dy: -14).contains(CGPoint(x: stage.minX + x * w / 923, y: stage.minY + y * h / 633))
               }, "Tooltip for \(input) must not cover another control at \(size)")
        let pos = DualSenseLayoutMap.recorderCenter(for: input, stage: stage, canvas: size)
        let card = CGRect(x: pos.x - 139, y: pos.y - 172, width: 278, height: 344)
        expect(CGRect(origin: .zero, size: size).insetBy(dx: 17, dy: 65).contains(card) &&
               !artworkControls.contains { _, x, y in
                   card.insetBy(dx: -18, dy: -18).contains(CGPoint(x: stage.minX + x * w / 923, y: stage.minY + y * h / 633))
               }, "Recording \(input) leaves every other button accessible at \(size)")
    }
}

// Actual AppKit events through the same handler used by the stage and settings popover.
@MainActor
private func keyEvent(_ code: UInt16, _ chars: String, _ flags: NSEvent.ModifierFlags = [],
                      at time: TimeInterval = 1, repeatKey: Bool = false, window: Int = 0) -> NSEvent {
    NSEvent.keyEvent(with: chars.isEmpty ? .flagsChanged : .keyDown, location: .zero, modifierFlags: flags,
                     timestamp: time, windowNumber: window, context: nil, characters: chars,
                     charactersIgnoringModifiers: chars, isARepeat: repeatKey, keyCode: code)!
}

do {
    let keyboard = CockpitKeyboard(frame: .zero)
    var actions: [CockpitKeyboard.Action] = []
    keyboard.onAction = { actions.append($0); return true }
    let escape = keyEvent(53, "\u{1B}")
    let zen = keyEvent(42, "\\", .command)
    let settings = keyEvent(43, ",", .command)
    keyboard.recordingInput = .cross
    _ = keyboard.handle(escape)
    keyboard.recordingInput = .dpadUp
    _ = keyboard.handle(zen)
    _ = keyboard.handle(settings)
    expect(actions == [.record(.cross, .keyShortcut(KeyShortcut(keyCode: 53))),
                       .record(.dpadUp, .keyShortcut(KeyShortcut(keyCode: 42, modifiersRaw: 1 << 20))),
                       .record(.dpadUp, .keyShortcut(KeyShortcut(keyCode: 43, modifiersRaw: 1 << 20)))],
           "Esc and window shortcuts belong to the current recorder, even immediately after switching buttons")
    keyboard.recordingInput = nil
    expect(!keyboard.handle(keyEvent(0, "a")), "After dismissal, ordinary keys must pass through")
    _ = keyboard.handle(zen)
    _ = keyboard.handle(settings)
    _ = keyboard.handle(escape)
    _ = keyboard.handle(keyEvent(42, "\\", .command, repeatKey: true))
    expect(actions.suffix(3) == [.toggleZen, .settings, .escape] && actions.count == 6,
           "After dismissal, window commands fire exactly once and key repeat cannot oscillate Zen")
}
do {
    let keyboard = CockpitKeyboard(frame: .zero)
    var actions: [CockpitKeyboard.Action] = []
    keyboard.onAction = { actions.append($0); return true }
    keyboard.recordingInput = .r1
    func modifier(_ code: UInt16, _ flags: NSEvent.ModifierFlags, _ time: Double) {
        _ = keyboard.handle(keyEvent(code, "", flags, at: time))
    }
    let targets: [(UInt16, NSEvent.ModifierFlags, ModifierTapTarget)] = [
        (63, .function, .fn), (58, .option, .option), (54, .command, .command), (62, .control, .control), (56, .shift, .shift),
    ]
    for (code, flag, target) in targets {
        actions.removeAll()
        modifier(code, flag, 1); modifier(code, [], 1.05)
        modifier(code, flag, 1.15)
        expect(actions.isEmpty, "An incomplete second \(target) tap must not overwrite the binding")
        modifier(code, [], 1.20)
        expect(actions == [.record(.r1, .doubleTapModifier(target))], "Two complete \(target) cycles record exactly once")
    }
    actions.removeAll()
    modifier(55, .command, 2); modifier(54, .command, 2.03)
    modifier(55, .command, 2.05); modifier(54, [], 2.07)
    modifier(58, .option, 3); modifier(58, [], 3.05)
    modifier(58, .option, 3.55); modifier(58, [], 3.60)
    keyboard.recordingInput = .square
    modifier(58, .option, 3.65); modifier(58, [], 3.70)
    expect(actions.isEmpty, "Overlapping left/right keys, slow taps and taps across recorder changes must not bind")
    modifier(63, .function, 4)
    _ = keyboard.handle(keyEvent(0, "a", .function, at: 4.05))
    modifier(63, [], 4.1)
    _ = keyboard.handle(keyEvent(0, "a", [], at: 4.15, repeatKey: true))
    expect(actions == [.record(.square, .keyShortcut(KeyShortcut(keyCode: 0, modifiersRaw: 1 << 23, display: "fn A")))],
           "A physical fn chord is distinct from a bare key and repeats cannot replace it")
}
do {
    _ = NSApplication.shared
    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 80, height: 80), styleMask: .borderless, backing: .buffered, defer: false)
    weak var weakKeyboard: CockpitKeyboard?
    autoreleasepool {
        let keyboard = CockpitKeyboard(frame: .zero)
        weakKeyboard = keyboard
        window.contentView?.addSubview(keyboard)
        keyboard.removeFromSuperview()
    }
    waitForEvents({ weakKeyboard == nil }, timeout: 0.1)
    expect(weakKeyboard == nil, "An installed monitor cannot retain a removed window view")
}

expect(BluetoothCoordinator.isDualSense("DualSense Edge Wireless Controller") &&
       !BluetoothCoordinator.isDualSense("Xbox Wireless Controller") && !BluetoothCoordinator.isDualSense("PlayStation Headset") &&
       !BluetoothCoordinator.isDualSense(nil), "Never auto-pair based solely on the words Wireless Controller or PlayStation")
do {
    let bt = BluetoothCoordinator(demoStatus: .init(isUSBConnected: true, phase: .usbPluggedKnownPaired))
    let previous = bt.status
    bt.devicePairingFinished(NSObject(), error: kIOReturnError)
    RunLoop.main.run(until: Date().addingTimeInterval(0.03))
    expect(bt.status == previous, "An obsolete pair completion cannot overwrite the current USB state")
}
do {
    let bt = BluetoothCoordinator(demoStatus: .init(phase: .scanningNewPairing))
    bt.deviceInquiryComplete(nil, error: kIOReturnSuccess, aborted: false)
    RunLoop.main.run(until: Date().addingTimeInterval(0.03))
    expect(bt.status.phase == .scanningNewPairing, "An unrelated inquiry completion cannot end the current search")
}

do {
    let known = BluetoothStatusSnapshot(pairedControllerName: "DualSense", pairedControllerAddress: "controller")
    let bt = BluetoothCoordinator(demoStatus: known)
    var attempts: [String] = []
    bt.reconnect { attempts.append($0) }
    bt.refreshPairedDevices(isUSBConnected: true, isBTConnected: false)
    bt.reconnect { attempts.append($0) }
    RunLoop.main.run(until: Date().addingTimeInterval(0.025))
    expect(attempts.isEmpty && bt.status.phase == .usbPluggedKnownPaired,
           "USB reattachment cancels the queued connection and prevents another attempt while plugged in")
    bt.refreshPairedDevices(isUSBConnected: false, isBTConnected: false)
    bt.reconnect { _ in attempts.append("old") }
    bt.reconnect { address in
        attempts.append(address)
        bt.refreshPairedDevices(isUSBConnected: false, isBTConnected: true)
    }
    waitForEvents { !attempts.isEmpty }
    expect(attempts == ["controller"] && bt.status.phase == .connectedWireless,
           "Only the latest reconnect can run, and HID connection stops further work")
    let off = BluetoothCoordinator(demoStatus: .init(bluetoothPoweredOn: false, pairedControllerAddress: "off", phase: .bluetoothOff))
    off.reconnect { attempts.append($0) }
    RunLoop.main.run(until: Date().addingTimeInterval(0.025))
    expect(attempts == ["controller"] && off.status.phase == .bluetoothOff, "Reconnect must not override Bluetooth-off state")
}
do {
    var bt: BluetoothCoordinator? = BluetoothCoordinator(demoStatus: .init(pairedControllerAddress: "test"))
    weak let reference = bt
    var count = 0
    bt?.reconnect { _ in count += 1 }
    waitForEvents { count == 1 }
    bt = nil
    expect(count == 1 && reference == nil, "A sleeping retry must not keep the coordinator alive")
}

do {
    let presentation = CockpitPresentation()
    presentation.select(.cross)
    presentation.select(.dpadUp)
    expect(presentation.recordingInput == .dpadUp, "Switch a live card directly to another control")
    presentation.select(artworkHit(460, 475))
    expect(presentation.recordingInput == nil, "An empty stage tap closes the recorder")
    presentation.select(.ps)
    presentation.select(.ps)
    expect(presentation.recordingInput == nil, "Retapping the selected control closes its card")
    presentation.select(.l1)
    presentation.modal = .bluetooth
    expect(presentation.modal == .bluetooth && presentation.recordingInput == nil,
           "A menu-bar wizard request replaces an active recorder on the existing cockpit")
    presentation.modal = nil
    presentation.modal = .bluetooth
    expect(presentation.modal == .bluetooth, "Successive wizard requests work after dismissal")
    presentation.modal = .settings(initialTab: .keymap)
    presentation.recordingInput = .square
    presentation.modal = nil
    expect(presentation.recordingInput == nil, "Closing settings must not resurrect its key recorder on the stage")
}

do {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("restpad-\(UUID().uuidString)")
    let url = dir.appendingPathComponent("config.json")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    expect(RestpadConfig.load(from: url) == RestpadConfig(), "A new installation still receives ordinary defaults")
    let damaged = Data(#"{"interceptEnabled":false,"bindings":["cross","#.utf8)
    try damaged.write(to: url)
    var recovered = RestpadConfig.load(from: url)
    expect(!recovered.interceptEnabled, "Unreadable settings must not turn a previously paused controller on")
    _ = RestpadConfig.load(from: url)
    recovered.cursorSpeed = 1.12
    try recovered.save(to: url)
    let originals = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).filter { $0.lastPathComponent != url.lastPathComponent }
    expect(originals.count == 1, "Reopening the same damaged settings must not duplicate backups")
    let retained = try originals.contains { try Data(contentsOf: $0) == damaged }
    expect(retained && RestpadConfig.load(from: url) == recovered, "First save after malformed JSON must preserve the original bytes")
    try Data(#"{"interceptEnabled":"invalid","cursorSpeed":1.18}"#.utf8).write(to: url)
    let mistyped = RestpadConfig.load(from: url)
    expect(!mistyped.interceptEnabled && mistyped.cursorSpeed == 1.18, "An invalid on/off value must not enable event injection")
} catch {
    expect(false, "Damaged file recovery failed: \(error)")
}

// The USB device can deliver several reports between successive 120 Hz cursor ticks.
do {
    let run = ControllerRun()
    run.pad.setBinding(.leftClick, for: .cross)
    let engine = run.pad.hidEngine
    let token = NSObject()
    let id = ObjectIdentifier(token)
    engine.activate(id, name: "USB", transport: "USB")
    var frame = usbReport
    frame[1...10] = [128, 128, 128, 128, 0, 0, 0, 0x28, 0, 0]
    engine.handleRawReport(frame, from: id)
    frame[8] = 0x08
    engine.handleRawReport(frame, from: id)
    run.pad.processTick(engine.state)
    expect(run.types == [.leftMouseDown, .leftMouseUp], "A complete press and release between ticks must not vanish")
    frame[6] = 190
    engine.handleRawReport(frame, from: id)
    frame[6] = 0
    engine.handleRawReport(frame, from: id)
    run.pad.processTick(engine.state)
    expect(run.types == [.leftMouseDown, .leftMouseUp, .leftMouseDown, .leftMouseUp],
           "Short analog-only trigger edges must survive a delayed tick")
}
do {
    let run = ControllerRun()
    let engine = run.pad.hidEngine
    let id = ObjectIdentifier(engine)
    engine.activate(id, name: "USB", transport: "USB")
    var frame = usbReport
    frame[1...4] = [128, 128, 128, 128]
    frame[8] = 8
    engine.handleRawReport(frame, from: id)
    run.pad.processTick(engine.state)
    frame[33] = 0x85
    engine.handleRawReport(frame, from: id)
    frame[33...36] = [6, 32, 0xC4, 33] // New finger at (1056, 540), within the old jump filter.
    engine.handleRawReport(frame, from: id)
    run.pad.processTick(engine.state)
    expect(run.events.isEmpty, "A second finger landing between ticks must not move the cursor from the old contact")
    frame[34] = 64
    engine.handleRawReport(frame, from: id)
    run.pad.processTick(engine.state)
    expect(run.types == [.mouseMoved], "Movement resumes on the next sample of the same contact")
}

// Sample the actual rendered bitmap, including the two corners outside the old gradient endpoints.
for px in [16, 32, 64, 128, 256, 512, 1024] {
    guard let png = renderRestpadIcon(px: px), let bitmap = NSBitmapImageRep(data: png) else {
        expect(false, "Cannot render the \(px) px app icon")
        continue
    }
    let x = px * 18 / 100, y = px * 9 / 100
    let upper = bitmap.colorAt(x: x, y: y)
    let lower = bitmap.colorAt(x: px - 1 - x, y: px - 1 - y)
    expect([upper, lower].allSatisfy { ($0?.alphaComponent ?? 0) > 0.55 },
           "Sapphire fill must reach both diagonal edges at \(px) px")
    expect(bitmap.colorAt(x: 0, y: 0)?.alphaComponent == 0 && (bitmap.colorAt(x: px / 2, y: px / 2)?.redComponent ?? 0) > 0.9,
           "Keep transparent outer corners and a white controller at \(px) px")
}

// Verify the procedurally generated @2x DualSense artwork preserves pure-white line-art surfaces,
// renders ONLY the button icons (D-pad arrows, △○×□, center stage emblem) as soft light-gray planar marks,
// and keeps zero legacy third-party base bitmap in Resources/.
do {
    let baseURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent("Resources/DualSenseLineBase.png")
    expect(!FileManager.default.fileExists(atPath: baseURL.path),
           "Legacy third-party base bitmap Resources/DualSenseLineBase.png must not exist")
    let artURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent("Resources/DualSenseLineArt.png")
    if let data = try? Data(contentsOf: artURL), let rep = NSBitmapImageRep(data: data) {
        expect(rep.pixelsWide == 1846 && rep.pixelsHigh == 1266,
               "DualSense artwork renders cleanly at @2x 1846x1266 matching 923:633 layout map")
        let cornerAlpha = rep.colorAt(x: 4, y: 4)?.alphaComponent ?? 1
        let touchpadCenter = rep.colorAt(x: 461 * 2, y: 130 * 2)
        let dpadWhiteFace = rep.colorAt(x: 191 * 2, y: 155 * 2) // pure-white area of D-pad Up cap below solid arrow
        let dpadArrowInk = rep.colorAt(x: 191 * 2, y: 138 * 2)  // solid light-gray arrow center
        let faceWhiteInterior = rep.colorAt(x: 795 * 2, y: 193 * 2) // pure-white interior inside Circle ring
        let centerEmblemInk = rep.colorAt(x: 461 * 2, y: 309 * 2)   // flat solid light-gray center stage emblem core
        expect(cornerAlpha < 0.05, "Outer artwork corners remain transparent")
        expect((touchpadCenter?.redComponent ?? 0) > 0.985, "Touchpad interior stays pure white line-art (not flat gray)")
        expect((dpadWhiteFace?.redComponent ?? 0) > 0.985, "D-pad keycap top face stays pure white")
        expect((faceWhiteInterior?.redComponent ?? 0) > 0.985, "Face button interior stays pure white")
        expect((dpadArrowInk?.redComponent ?? 1) < 0.72 && (dpadArrowInk?.redComponent ?? 0) > 0.48,
               "D-pad arrow icon uses soft light-gray planar fill")
        expect((centerEmblemInk?.redComponent ?? 1) < 0.72 && (centerEmblemInk?.redComponent ?? 0) > 0.48,
               "Center stage emblem uses soft light-gray planar fill")
    } else {
        expect(false, "Cannot load Resources/DualSenseLineArt.png for bitmap verification")
    }
}

// Verify W3C SVG path parser accurately parses upstream Lucide v1.66.0 paths including elliptical arcs & dots.
do {
    let iconSamples: [(String, [LucideSVG.Element])] = [
        ("gamepad-2", [
            .line(x1: 6, y1: 11, x2: 10, y2: 11),
            .line(x1: 15, y1: 12, x2: 15.01, y2: 12),
            .path("M17.32 5H6.68a4 4 0 0 0-3.978 3.59c-.006.052-.01.101-.017.152C2.604 9.416 2 14.456 2 16a3 3 0 0 0 3 3c1 0 1.5-.5 2-1l1.414-1.414A2 2 0 0 1 9.828 16h4.344a2 2 0 0 1 1.414.586L17 18c.5.5 1 1 2 1a3 3 0 0 0 3-3c0-1.545-.604-6.584-.685-7.258-.007-.05-.011-.1-.017-.151A4 4 0 0 0 17.32 5z"),
        ]),
        ("eye-off", [
            .path("M10.733 5.076a10.744 10.744 0 0 1 11.205 6.575 1 1 0 0 1 0 .696 10.747 10.747 0 0 1-1.444 2.49"),
            .path("M14.084 14.158a3 3 0 0 1-4.242-4.242"),
            .path("M17.479 17.499a10.75 10.75 0 0 1-15.417-5.151 1 1 0 0 1 0-.696 10.75 10.75 0 0 1 4.446-5.143"),
            .path("m2 2 20 20"),
        ]),
        ("shield-check", [
            .path("M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z"),
            .path("m9 12 2 2 4-4"),
        ]),
        ("rotate-ccw", [
            .path("M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"),
            .path("M3 3v5h5"),
        ]),
        ("power", [
            .path("M12 2v10"),
            .path("M18.4 6.6a9 9 0 1 1-12.77.04"),
        ]),
        ("app-window-mac", [
            .rect(x: 2, y: 4, width: 20, height: 16, rx: 2),
            .path("M6 8h.01"),
            .path("M10 8h.01"),
            .path("M14 8h.01"),
        ]),
        ("mouse-pointer-click v0.483.0", [
            .path("M14 4.1 12 6"),
            .path("m5.1 8-2.9-.8"),
            .path("m6 12-1.9 2"),
            .path("M7.2 2.2 8 5.1"),
            .path("M9.037 9.69a.498.498 0 0 1 .653-.653l11 4.5a.5.5 0 0 1-.074.949l-4.349 1.041a1 1 0 0 0-.74.739l-1.04 4.35a.5.5 0 0 1-.95.074z"),
        ]),
        ("square-menu v0.483.0", [
            .rect(x: 3, y: 3, width: 18, height: 18, rx: 2),
            .path("M7 8h10"),
            .path("M7 12h10"),
            .path("M7 16h10"),
        ]),
        ("mouse v0.483.0", [
            .rect(x: 5, y: 2, width: 14, height: 20, rx: 7),
            .path("M12 6v4"),
        ]),
        ("zoom-in v0.483.0", [
            .circle(cx: 11, cy: 11, r: 8),
            .line(x1: 21, y1: 21, x2: 16.65, y2: 16.65),
            .line(x1: 11, y1: 8, x2: 11, y2: 14),
            .line(x1: 8, y1: 11, x2: 14, y2: 11),
        ]),
        ("zoom-out v0.483.0", [
            .circle(cx: 11, cy: 11, r: 8),
            .line(x1: 21, y1: 21, x2: 16.65, y2: 16.65),
            .line(x1: 8, y1: 11, x2: 14, y2: 11),
        ]),
        ("gauge v0.483.0", [
            .path("m12 14 4-4"),
            .path("M3.34 19a10 10 0 1 1 17.32 0"),
        ]),
        ("zap v0.483.0", [
            .path("M4 14a1 1 0 0 1-.78-1.63l9.9-10.2a.5.5 0 0 1 .86.46l-1.92 6.02A1 1 0 0 0 13 10h7a1 1 0 0 1 .78 1.63l-9.9 10.2a.5.5 0 0 1-.86-.46l1.92-6.02A1 1 0 0 0 11 14z"),
        ]),
        ("layout-grid v0.483.0", [
            .rect(x: 3, y: 3, width: 7, height: 7, rx: 1),
            .rect(x: 14, y: 3, width: 7, height: 7, rx: 1),
            .rect(x: 14, y: 14, width: 7, height: 7, rx: 1),
            .rect(x: 3, y: 14, width: 7, height: 7, rx: 1),
        ]),
        ("crosshair v0.483.0", [
            .circle(cx: 12, cy: 12, r: 10),
            .line(x1: 22, y1: 12, x2: 18, y2: 12),
            .line(x1: 6, y1: 12, x2: 2, y2: 12),
            .line(x1: 12, y1: 6, x2: 12, y2: 2),
            .line(x1: 12, y1: 22, x2: 12, y2: 18),
        ]),
        ("circle-pause v0.483.0", [
            .circle(cx: 12, cy: 12, r: 10),
            .line(x1: 10, y1: 15, x2: 10, y2: 9),
            .line(x1: 14, y1: 15, x2: 14, y2: 9),
        ]),
        ("ban v0.483.0", [
            .circle(cx: 12, cy: 12, r: 10),
            .path("m4.9 4.9 14.2 14.2"),
        ]),
    ]
    for (name, elements) in iconSamples {
        let path = LucideSVG.buildPath(elements: elements, in: CGSize(width: 24, height: 24))
        let box = path.boundingBoxOfPath
        expect(!box.isEmpty && box.minX >= 1.5 && box.maxX <= 22.5 && box.minY >= 1.5 && box.maxY <= 22.5,
               "Upstream Lucide '\(name)' parses cleanly inside 24x24 padding bounds (got \(box))")
    }
    // Verify dot-cap stroke (M6 8h.01) actually renders ink at (6, 8) when stroked with .round cap.
    let winPath = LucideSVG.buildPath(elements: [.path("M6 8h.01")], in: CGSize(width: 24, height: 24))
    let dotCtx = CGContext(
        data: nil, width: 24, height: 24, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    dotCtx.translateBy(x: 0, y: 24); dotCtx.scaleBy(x: 1, y: -1)
    dotCtx.addPath(winPath)
    dotCtx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
    dotCtx.setLineWidth(2.0); dotCtx.setLineCap(.round); dotCtx.setLineJoin(.round)
    dotCtx.strokePath()
    let dotRep = NSBitmapImageRep(cgImage: dotCtx.makeImage()!)
    let dotPeak = [(5, 7), (6, 7), (5, 8), (6, 8)].map { dotRep.colorAt(x: $0.0, y: $0.1)?.alphaComponent ?? 0 }
    expect(dotPeak.allSatisfy { $0 > 0.70 } && (dotRep.colorAt(x: 4, y: 6)?.alphaComponent ?? 1) < 0.05,
           "Lucide h.01 dot command renders a clean symmetric round cap dot in CoreGraphics")
}

// 0.01 precision quantization, arrow-key slider navigation (with AppKit .function/.numericPad flags), and shortcut hold auto-repeat.
do {
    var cfg = RestpadConfig()
    expect(cfg.cursorSpeed == 0.35 && cfg.scrollSpeed == 0.32, "Default cursor/scroll speeds match the 2-stage boost profile (0.35× / 0.32×)")
    cfg.stepSlider(.cursorSpeed, by: -1)
    expect(cfg.cursorSpeed == 0.34, "Single left arrow steps cursorSpeed by exact -0.01")
    cfg.stepSlider(.cursorSpeed, by: 5)
    expect(cfg.cursorSpeed == 0.39, "Shift+Right steps cursorSpeed by exact +0.05")
    cfg.stepSlider(.scrollSpeed, by: -200)
    expect(cfg.scrollSpeed == 0.15, "Stepping clamps cleanly at lower bound 0.15")
    cfg.stepSlider(.scrollSpeed, by: 500)
    expect(cfg.scrollSpeed == 1.50, "Stepping clamps cleanly at upper bound 1.50")

    let presentation = CockpitPresentation()
    expect(presentation.focusedSlider == nil && presentation.visibleSliders.isEmpty,
           "No slider focused or visible when settings calibration modal is closed")
    presentation.modal = .settings(initialTab: .calibration)
    expect(presentation.visibleSliders == [.cursorSpeed, .scrollSpeed, .sniperScale, .turboScale] &&
           presentation.focusedSlider == .cursorSpeed,
           "Collapsed calibration tab exposes 4 core sliders and focuses cursorSpeed")
    presentation.cycleSlider(1)
    expect(presentation.focusedSlider == .scrollSpeed, "Cycling down focuses scrollSpeed")
    presentation.cycleSlider(1)
    expect(presentation.focusedSlider == .sniperScale, "Cycling down again focuses Gear 1 sniperScale")
    presentation.cycleSlider(1)
    expect(presentation.focusedSlider == .turboScale, "Cycling down again focuses Gear 2 turboScale")
    presentation.cycleSlider(1)
    expect(presentation.focusedSlider == .cursorSpeed, "Cycling wraps cleanly across all 4 core sliders")
    presentation.cycleSlider(-1)
    expect(presentation.focusedSlider == .turboScale, "Reverse cycling from cursorSpeed wraps to turboScale")
    presentation.advancedCalibrationExpanded = true
    expect(presentation.visibleSliders.count == 6 && presentation.focusedSlider == .turboScale,
           "Expanding advanced calibration exposes all 6 sliders while preserving focused core slider")
    presentation.cycleSlider(1)
    expect(presentation.focusedSlider == .deadzone, "Cycling into advanced sliders focuses deadzone")
    presentation.advancedCalibrationExpanded = false
    expect(presentation.visibleSliders.count == 4 && presentation.focusedSlider == .cursorSpeed,
           "Collapsing advanced calibration resets focus from hidden slider back to cursorSpeed")
    presentation.setSettingsTab(.keymap)
    expect(presentation.focusedSlider == nil, "Switching to keymap tab clears slider focus")
    presentation.modal = nil
    presentation.feelExpanded = true
    expect(presentation.visibleSliders == [.cursorSpeed, .scrollSpeed, .sniperScale, .turboScale] &&
           presentation.focusedSlider == .cursorSpeed,
           "Expanding bottom in-place speed card exposes 4 core sliders and focuses cursorSpeed")
    presentation.select(.cross)
    expect(!presentation.feelExpanded && presentation.recordingInput == .cross && presentation.focusedSlider == nil,
           "Selecting a controller button collapses bottom speed card cleanly")
    presentation.feelExpanded = true
    presentation.dismissPopovers()
    expect(!presentation.feelExpanded && presentation.focusedSlider == nil,
           "dismissPopovers collapses bottom speed card and clears slider focus")

    let keyboard = CockpitKeyboard(frame: .zero)
    var actions: [CockpitKeyboard.Action] = []
    keyboard.onAction = { actions.append($0); return true }
    // AppKit stamps .function + .numericPad onto arrow keys 0x7B..0x7E
    let arrowFlags: NSEvent.ModifierFlags = [.function, .numericPad]
    _ = keyboard.handle(keyEvent(0x7B, "\u{F702}", arrowFlags))
    _ = keyboard.handle(keyEvent(0x7C, "\u{F703}", arrowFlags.union(.shift), repeatKey: true))
    _ = keyboard.handle(keyEvent(0x7D, "\u{F701}", arrowFlags))
    _ = keyboard.handle(keyEvent(0x7E, "\u{F700}", arrowFlags))
    let ignoredCmdE = keyboard.handle(keyEvent(14, "e", .command))
    _ = keyboard.handle(keyEvent(40, "k", .command))
    _ = keyboard.handle(keyEvent(11, "b", .command))
    _ = keyboard.handle(keyEvent(35, "p", [.command, .shift]))
    expect(!ignoredCmdE && actions == [.stepSlider(-1), .stepSlider(5), .cycleSlider(1), .cycleSlider(-1), .keymap, .bluetooth, .toggleIntercept],
           "Arrow keys (with AppKit .function/.numericPad flags & key repeat) and window shortcuts route cleanly without legacy Cmd+E (got \(actions))")

    // Controller key-hold auto-repeat using deterministic injected uptime (0.36s initial delay, 0.055s repeat cadence).
    let run = ControllerRun()
    var now: TimeInterval = 100.0
    run.pad.uptime = { now }
    run.tick([.square]) // Default Square = ⌫ Backspace
    waitForEvents { run.events.count >= 2 }
    expect(run.types == [.keyDown, .keyUp] && run.events[0].getIntegerValueField(.keyboardEventAutorepeat) == 0,
           "Initial key press fires one non-repeat keyDown/keyUp immediately")
    now = 100.30
    run.tick([.square])
    RunLoop.main.run(until: Date().addingTimeInterval(0.03))
    expect(run.events.count == 2, "Holding below 0.36s initial repeat delay must not emit repeats yet")
    now = 100.37
    run.tick([.square])
    waitForEvents { run.events.count >= 4 }
    now = 100.43
    run.tick([.square])
    waitForEvents { run.events.count >= 6 }
    expect(run.events[2].getIntegerValueField(.keyboardEventAutorepeat) == 1 &&
           run.events[4].getIntegerValueField(.keyboardEventAutorepeat) == 1,
           "Continuing to hold a shortcut emits autorepeat=1 strokes every 55ms")
    run.tick() // Release
    now = 101.00
    run.tick()
    RunLoop.main.run(until: Date().addingTimeInterval(0.03))
    expect(run.events.count == 6, "Releasing the button stops key auto-repeat immediately")
}

// Config path isolation: only installed production bundle ID touches Restpad/config.json;
// dev builds, unbundled CLI runs, and tests isolate to Restpad-Dev or RESTPAD_CONFIG_PATH.
do {
    let support = URL(fileURLWithPath: "/tmp/restpad-support-test", isDirectory: true)
    let prodURL = RestpadConfig.resolveConfigURL(
        environment: [:],
        bundleIdentifier: "dev.openadam.restpad",
        supportDirectory: support
    )
    let devURL = RestpadConfig.resolveConfigURL(
        environment: [:],
        bundleIdentifier: "dev.openadam.restpad.dev",
        supportDirectory: support
    )
    let cliURL = RestpadConfig.resolveConfigURL(
        environment: [:],
        bundleIdentifier: nil,
        supportDirectory: support
    )
    let overrideURL = RestpadConfig.resolveConfigURL(
        environment: ["RESTPAD_CONFIG_PATH": "/tmp/custom-restpad.json"],
        bundleIdentifier: "dev.openadam.restpad",
        supportDirectory: support
    )
    expect(prodURL.path == "/tmp/restpad-support-test/Restpad/config.json",
           "Production bundle ID resolves to Restpad/config.json")
    expect(devURL.path == "/tmp/restpad-support-test/Restpad-Dev/config.json",
           "Development bundle ID resolves to isolated Restpad-Dev/config.json")
    expect(cliURL.path == "/tmp/restpad-support-test/Restpad-Dev/config.json",
           "Unbundled CLI/test runs isolate to Restpad-Dev/config.json")
    expect(overrideURL.path == "/tmp/custom-restpad.json",
           "RESTPAD_CONFIG_PATH overrides default config location")
}

// PS contour clearance from speaker grille dots (y <= 268.5) and mute pill (y >= 353.0), plus deterministic lastPressedInput.
do {
    guard let psContour = DualSenseLayoutMap.contourPath(for: .ps) else {
        expect(false, "Expected exact rounded contourPath for .ps")
        fatalError()
    }
    let psBox = psContour.boundingBoxOfPath
    let topY = psBox.minY * 633.0
    let botY = psBox.maxY * 633.0
    expect(topY > 274.0 && botY < 342.0,
           "PS contour must clear speaker grille (y<=268.5) and mute pill (y>=353.0), got [\(topY)...\(botY)]")
    expect(artworkHit(461, 265) == nil && artworkHit(461, 359) == nil && artworkHit(461, 306) == .ps,
           "Speaker grille and mute pill must not falsely hit .ps")

    let run = ControllerRun()
    run.pad.setBinding(.holdModifier(.shift), for: .l1)
    run.tick([.l1])
    expect(run.pad.telemetry.lastPressedInput == .l1, "First pressed button sets lastPressedInput")
    run.tick([.l1, .cross])
    expect(run.pad.telemetry.lastPressedInput == .cross, "Newly pressed button updates lastPressedInput deterministically")
    run.tick([.l1])
    expect(run.pad.telemetry.lastPressedInput == .l1, "Releasing latest button falls back deterministically to remaining held input")
    run.tick()
    expect(run.pad.telemetry.lastPressedInput == nil, "Releasing all inputs clears lastPressedInput")
}

// Trackpad two-finger pinch zoom (.zoomIn / .zoomOut): config persistence, NSEvent.magnify decoding,
// sniper scaling, cancellation on opposite press, sub-tick quick tap, and safe closure on pause/rebind/hot-swap.
do {
    var zoomCfg = RestpadConfig()
    zoomCfg.bindings[.dpadUp] = .zoomIn
    zoomCfg.bindings[.dpadDown] = .zoomOut
    expect(zoomCfg.binding(for: .dpadUp).shortTitle == "放大" && zoomCfg.binding(for: .dpadDown).shortTitle == "缩小",
           "Zoom bindings format cleanly as 放大 / 缩小")
    do {
        try zoomCfg.save(to: tmpFile)
        let reloaded = RestpadConfig.load(from: tmpFile)
        expect(reloaded == zoomCfg, "Zoom bindings survive config save/load round-trip")
    } catch {
        expect(false, "Zoom config save threw: \(error)")
    }

    func magnifyEvents(from raw: [CGEvent]) -> [NSEvent] {
        raw.compactMap { NSEvent(cgEvent: $0) }.filter { $0.type == .magnify }
    }

    let run = ControllerRun()
    run.pad.setBinding(.sniperHold, for: .l2Press)
    run.tick([.r3])
    run.tick([.r3])
    run.tick()
    let magIn = magnifyEvents(from: run.events)
    expect(magIn.count == 5 &&
           magIn.first?.phase == .began && magIn.first?.magnification == 0 &&
           magIn[1].phase == .changed && magIn[1].magnification > 0.05 &&
           magIn[2].phase == .changed && magIn[2].magnification > 0 &&
           magIn[3].phase == .changed && magIn[3].magnification > 0 &&
           magIn.last?.phase == .ended && magIn.last?.magnification == 0,
           "Holding default R3 (zoomIn) emits .began -> continuous positive .changed -> .ended NSEvent.magnify")

    run.events.removeAll()
    run.tick([.l3], l2: 1.0) // Full L2 Gear 1 default 2.20× boosts default L3 (zoomOut)
    run.tick()
    let magOutBoost = magnifyEvents(from: run.events)
    expect(magOutBoost.count == 4 &&
           magOutBoost.first?.phase == .began &&
           magOutBoost[1].magnification < -0.1 &&
           magOutBoost.last?.phase == .ended,
           "Holding default L3 (zoomOut) with full L2 Gear 1 boost emits amplified negative magnify deltas and closes cleanly")

    run.events.removeAll()
    run.pad.config.sniperScale = 0.5
    run.tick([.l3], l2: 1.0) // Gear 1 at 0.50× slows zoom
    run.tick()
    let magOutSniper = magnifyEvents(from: run.events)
    expect(magOutSniper.count == 4 &&
           magOutSniper.first?.phase == .began &&
           magOutSniper[1].magnification < 0 && abs(magOutSniper[1].magnification) < 0.05 &&
           magOutSniper.last?.phase == .ended,
           "Gear 1 at 0.50× slows default L3 zoomOut magnify deltas proportionally")
    run.pad.config.sniperScale = 2.20

    // Simultaneous opposite zoom buttons cancel cleanly; releasing one resumes the remaining direction.
    run.events.removeAll()
    run.tick([.r3])
    run.tick([.r3, .l3])
    run.tick([.l3])
    run.tick()
    let oppPhases = magnifyEvents(from: run.events).map(\.phase)
    expect(oppPhases == [.began, .changed, .changed, .ended, .began, .changed, .changed, .ended],
           "Simultaneous zoomIn+zoomOut cancels with .ended, then resumes zoomOut cleanly (got \(oppPhases))")

    // Mid-hold pause, live rebind to .none, and hot-swap immediately close an open pinch gesture.
    run.events.removeAll()
    run.tick([.r3])
    run.pad.config.interceptEnabled = false
    expect(magnifyEvents(from: run.events).last?.phase == .ended, "Pausing during zoom closes the gesture immediately")
    run.tick()
    run.pad.config.interceptEnabled = true

    run.events.removeAll()
    run.tick([.r3])
    run.pad.setBinding(.none, for: .r3)
    expect(magnifyEvents(from: run.events).last?.phase == .ended, "Clearing a held zoom button to .none closes the gesture")
    run.tick()

    run.events.removeAll()
    run.pad.setBinding(.zoomIn, for: .r3)
    run.tick([.r3])
    run.pad.handleHIDConnectionChange(connected: true, name: "BT", transport: "Bluetooth")
    expect(magnifyEvents(from: run.events).last?.phase == .ended, "Hot-swap during zoom closes the gesture")

    // Rapid sub-tick press + release between 120Hz ticks still produces a complete pinch gesture.
    run.events.removeAll()
    var downSample = DualSenseHIDState()
    downSample.connected = true
    downSample.buttons = [.r3]
    var upSample = DualSenseHIDState()
    upSample.connected = true
    run.pad.processReport(downSample)
    run.pad.processReport(upSample)
    let quickTap = magnifyEvents(from: run.events)
    expect(quickTap.map(\.phase) == [.began, .changed, .ended] && (quickTap[1].magnification > 0.05),
           "Sub-tick tap on zoomIn emits complete began -> changed -> ended magnify sequence")
}

// Unified Gear 1 (橙, .sniperHold) & Gear 2 (紫, .turboHold) speed profiles scale ALL 5 mechanisms uniformly:
// left-stick cursor, touchpad micro-aim, right-stick 2D scroll, pinch-zoom, and held-key auto-repeat.
do {
    struct MotionMetrics {
        var cursor: Int64
        var scroll: Int64
        var touchpad: Int64
        var zoom: Double
    }

    func motionMetrics(_ preset: SpeedProfilePreset? = nil, buttons: Set<GamepadInputID> = [],
                       l2: Double = 0, r2: Double = 0, extraMod: ((inout RestpadConfig) -> Void)? = nil) -> MotionMetrics {
        func makeRun() -> ControllerRun {
            let run = ControllerRun()
            var cfg = run.pad.config
            cfg.chordScrollStickMode = .variableScroll
            if let preset { cfg.applySpeedPreset(preset) }
            extraMod?(&cfg)
            run.pad.config = cfg
            return run
        }

        let curRun = makeRun()
        for _ in 0..<12 { curRun.tick(buttons, l2: l2, r2: r2, x: 0.85) }
        let cursor = curRun.events.filter { $0.type == .mouseMoved }.reduce(Int64(0)) { $0 + abs($1.getIntegerValueField(.mouseEventDeltaX)) }

        let scrRun = makeRun()
        for _ in 0..<12 { scrRun.tick(buttons, l2: l2, r2: r2, rx: 0.85, ry: 0.85) }
        let scrolls = scrRun.events.filter { $0.type == .scrollWheel }
        let sx = scrolls.reduce(Int64(0)) { $0 + abs($1.getIntegerValueField(.scrollWheelEventPointDeltaAxis2)) }
        let sy = scrolls.reduce(Int64(0)) { $0 + abs($1.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)) }

        let tpRun = makeRun()
        tpRun.tick(buttons, l2: l2, r2: r2, tpActive: true, tpX: 0, tpY: 0)
        for i in 1...6 { tpRun.tick(buttons, l2: l2, r2: r2, tpActive: true, tpX: Double(i) * 0.015, tpY: 0) }
        let tp = tpRun.events.filter { $0.type == .mouseMoved }.reduce(Int64(0)) { $0 + abs($1.getIntegerValueField(.mouseEventDeltaX)) }

        let zoomRun = makeRun()
        zoomRun.tick(buttons, l2: l2, r2: r2)
        zoomRun.events.removeAll()
        let zoomButtons = buttons.union([.r3])
        zoomRun.tick(zoomButtons, l2: l2, r2: r2)
        zoomRun.tick(zoomButtons, l2: l2, r2: r2)
        zoomRun.tick(buttons, l2: l2, r2: r2)
        let magnitudes = zoomRun.events.compactMap { ev -> Double? in
            guard ev.type.rawValue == 29,
                  ev.getIntegerValueField(CGEventField(rawValue: 132)!) == Int64(CGGesturePhase.changed.rawValue)
            else { return nil }
            return abs(ev.getDoubleValueField(CGEventField(rawValue: 113)!))
        }
        return MotionMetrics(cursor: cursor, scroll: sx + sy, touchpad: tp, zoom: magnitudes.reduce(0, +))
    }

    // Deterministic simulated-time auto-repeat count (concurrent drain across independent synthesizer queues).
    func repeatCounts(window: TimeInterval, scenarios: [(String, SpeedProfilePreset, Set<GamepadInputID>, Double)]) -> [String: Int] {
        var runs: [(String, ControllerRun)] = []
        for (label, preset, buttons, l2) in scenarios {
            let run = ControllerRun()
            var cfg = run.pad.config
            cfg.applySpeedPreset(preset)
            run.pad.config = cfg
            var now: TimeInterval = 1000.0
            run.pad.uptime = { now }
            let held = buttons.union([.dpadRight])
            run.tick(held, l2: l2)
            now = 1000.36
            run.tick(held, l2: l2) // First repeat at exact initial-delay boundary
            let steps = Int((window / 0.001).rounded())
            for k in 1...steps {
                now = 1000.36 + Double(k) * 0.001
                run.tick(held, l2: l2)
            }
            runs.append((label, run))
        }
        var lastTotal = -1
        var stableRounds = 0
        var elapsed = 0.0
        while elapsed < 5.0 && stableRounds < 6 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            elapsed += 0.05
            let total = runs.reduce(0) { $0 + $1.1.events.count }
            if total == lastTotal { stableRounds += 1 } else { stableRounds = 0; lastTotal = total }
        }
        var result: [String: Int] = [:]
        for (label, run) in runs {
            result[label] = run.events.filter { $0.type == .keyDown && $0.getIntegerValueField(.keyboardEventAutorepeat) == 1 }.count
        }
        return result
    }

    // 1. Default 2-stage boost profile: normal (1.0×) < Gear 1 half pull (1.6×) < Gear 1 full (2.2×) < Gear 2 full (3.8×).
    let boostNormal = motionMetrics()
    let boostHalf = motionMetrics(l2: 0.5)
    let boostGear1 = motionMetrics(l2: 1.0)
    let boostGear2 = motionMetrics(buttons: [.l1])
    expect(boostNormal.cursor > 0 && boostNormal.scroll > 0 && boostNormal.touchpad > 0 && boostNormal.zoom > 0,
           "Default boost profile produces baseline motion on all channels (got \(boostNormal))")
    expect(boostNormal.cursor < boostHalf.cursor && boostHalf.cursor < boostGear1.cursor && boostGear1.cursor < boostGear2.cursor,
           "Boost cursor: normal < Gear 1 half pull < Gear 1 full < Gear 2 full (got \(boostNormal.cursor) < \(boostHalf.cursor) < \(boostGear1.cursor) < \(boostGear2.cursor))")
    expect(boostNormal.scroll < boostHalf.scroll && boostHalf.scroll < boostGear1.scroll && boostGear1.scroll < boostGear2.scroll,
           "Boost 2D scroll: normal < Gear 1 half pull < Gear 1 full < Gear 2 full (got \(boostNormal.scroll) < \(boostHalf.scroll) < \(boostGear1.scroll) < \(boostGear2.scroll))")
    expect(boostNormal.touchpad < boostHalf.touchpad && boostHalf.touchpad < boostGear1.touchpad && boostGear1.touchpad < boostGear2.touchpad,
           "Boost touchpad micro-aim: normal < Gear 1 half < Gear 1 full < Gear 2 full (got \(boostNormal.touchpad) < \(boostHalf.touchpad) < \(boostGear1.touchpad) < \(boostGear2.touchpad))")
    expect(boostNormal.zoom < boostHalf.zoom && boostHalf.zoom < boostGear1.zoom && boostGear1.zoom < boostGear2.zoom,
           "Boost pinch-zoom: normal < Gear 1 half < Gear 1 full < Gear 2 full (got \(boostNormal.zoom) < \(boostHalf.zoom) < \(boostGear1.zoom) < \(boostGear2.zoom))")

    let boostRep = repeatCounts(window: 0.287, scenarios: [
        ("normal", .precisionBaseTwoStageBoost, [], 0.0),
        ("gear1Half", .precisionBaseTwoStageBoost, [], 0.5),
        ("gear1", .precisionBaseTwoStageBoost, [], 1.0),
        ("gear2", .precisionBaseTwoStageBoost, [.l1], 0.0),
    ])
    expect(boostRep["normal"]! > 0 && boostRep["normal"]! < boostRep["gear1Half"]! &&
           boostRep["gear1Half"]! < boostRep["gear1"]! && boostRep["gear1"]! < boostRep["gear2"]!,
           "Boost held-key auto-repeat: normal < Gear 1 half < Gear 1 full < Gear 2 full (got \(boostRep))")

    // Smooth analog trigger feathering below digital chord threshold (l2 = 0.25 -> 1.30× speed, no chord switch).
    do {
        let feather = motionMetrics(l2: 0.25)
        expect(feather.cursor > boostNormal.cursor && Double(feather.cursor) / Double(boostNormal.cursor) > 1.2 &&
               Double(feather.cursor) / Double(boostNormal.cursor) < 1.4 &&
               feather.scroll > boostNormal.scroll && feather.touchpad > boostNormal.touchpad && feather.zoom > boostNormal.zoom,
               "Analog L2 = 0.25 smoothly feathers speed to ~1.30× across cursor, scroll, touchpad, and zoom (cursor ratio \(Double(feather.cursor) / Double(boostNormal.cursor)))")
        let idle = motionMetrics(l2: 0.05)
        expect(idle.cursor == boostNormal.cursor && idle.scroll == boostNormal.scroll,
               "Tiny L2 brush (<= 0.06 pull) leaves speed at exact 1.0× baseline")

        let run = ControllerRun()
        run.tick(l2: 0.25, x: 0.85)
        expect(run.pad.telemetry.activeModifierLayer == nil && run.pad.telemetry.sniperMultiplier > 1.25,
               "L2 = 0.25 sets speed multiplier without switching telemetry.activeModifierLayer")
        run.events.removeAll()
        run.tick([.square], l2: 0.25)
        waitForEvents { run.events.contains { $0.type == .keyDown } }
        let keyDown = run.events.first { $0.type == .keyDown }
        expect(keyDown?.getIntegerValueField(.keyboardEventKeycode) == 0x33 &&
               keyDown?.flags.contains(.maskCommand) == false,
               "Pressing □ while lightly feathering L2 = 0.25 fires primary ⌫, NOT chord ⌘C")
        run.tick(l2: 0.25)
        run.events.removeAll()
        run.tick(l2: 0.5) // Cross > 0.45 digital threshold
        expect(run.pad.telemetry.activeModifierLayer == .chord, "L2 = 0.50 (> 0.45 engage threshold) switches to Gear 1 chord layer")
        run.events.removeAll()
        run.tick([.square], l2: 0.5)
        waitForEvents { run.events.contains { $0.type == .keyDown } }
        let chordKeyDown = run.events.first { $0.type == .keyDown }
        expect(chordKeyDown?.getIntegerValueField(.keyboardEventKeycode) == 0x08 &&
               chordKeyDown?.flags.contains(.maskCommand) == true,
               "Pressing □ once L2 digitally engaged (> 0.45) fires Gear 1 chord ⌘C")
    }

    // 2. 2-stage deceleration profile: normal (1.0×) > Gear 1 (0.55×) > Gear 2 (0.25×).
    let slowNormal = motionMetrics(.fastBaseTwoStageSlow)
    let slowHalf = motionMetrics(.fastBaseTwoStageSlow, l2: 0.5)
    let slowGear1 = motionMetrics(.fastBaseTwoStageSlow, l2: 1.0)
    let slowGear2 = motionMetrics(.fastBaseTwoStageSlow, buttons: [.l1])
    expect(slowNormal.cursor > slowHalf.cursor && slowHalf.cursor > slowGear1.cursor && slowGear1.cursor > slowGear2.cursor,
           "Decel cursor: normal > Gear 1 half > Gear 1 full > Gear 2 full (got \(slowNormal.cursor) > \(slowHalf.cursor) > \(slowGear1.cursor) > \(slowGear2.cursor))")
    expect(slowNormal.scroll > slowGear1.scroll && slowGear1.scroll > slowGear2.scroll,
           "Decel 2D scroll: normal > Gear 1 > Gear 2 (got \(slowNormal.scroll) > \(slowGear1.scroll) > \(slowGear2.scroll))")
    expect(slowNormal.touchpad > slowGear1.touchpad && slowGear1.touchpad > slowGear2.touchpad,
           "Decel touchpad: normal > Gear 1 > Gear 2 (got \(slowNormal.touchpad) > \(slowGear1.touchpad) > \(slowGear2.touchpad))")
    expect(slowNormal.zoom > slowGear1.zoom && slowGear1.zoom > slowGear2.zoom,
           "Decel pinch-zoom: normal > Gear 1 > Gear 2 (got \(slowNormal.zoom) > \(slowGear1.zoom) > \(slowGear2.zoom))")

    let slowRep = repeatCounts(window: 0.461, scenarios: [
        ("normal", .fastBaseTwoStageSlow, [], 0.0),
        ("gear1", .fastBaseTwoStageSlow, [], 1.0),
        ("gear2", .fastBaseTwoStageSlow, [.l1], 0.0),
    ])
    expect(slowRep["normal"]! > slowRep["gear1"]! && slowRep["gear1"]! > slowRep["gear2"]! && slowRep["gear2"]! >= 1,
           "Decel held-key auto-repeat: normal > Gear 1 > Gear 2 (got \(slowRep))")

    // Digital button bound to Gear 1 produces identical output to full analog trigger pull at same scale.
    let digitalGear1Held = motionMetrics(buttons: [.square], extraMod: { $0.bindings[.square] = .sniperHold })
    expect(digitalGear1Held.cursor == boostGear1.cursor && digitalGear1Held.scroll == boostGear1.scroll,
           "Digital button bound to .sniperHold applies identical full Gear 1 speed to analog L2 full pull")

    // 3. balancedSplit preset & dynamic labels / matchingSpeedPreset.
    do {
        var cfg = RestpadConfig()
        expect(cfg.matchingSpeedPreset == .precisionBaseTwoStageBoost &&
               SpeedProfilePreset.precisionBaseTwoStageBoost.title == "默认精瞄 · 逐级提速" &&
               SpeedProfilePreset.balancedSplit.title == "默认常速 · 一慢一快" &&
               SpeedProfilePreset.fastBaseTwoStageSlow.title == "默认高速 · 逐级减速" &&
               SpeedProfilePreset.allCases.count == 3,
               "Preset titles and default matchingSpeedPreset are exact")

        cfg.applySpeedPreset(.balancedSplit)
        expect(cfg.cursorSpeed == 0.80 && cfg.scrollSpeed == 0.70 && cfg.sniperScale == 0.32 && cfg.turboScale == 1.85 &&
               cfg.matchingSpeedPreset == .balancedSplit,
               "balancedSplit applies 0.80/0.70/0.32/1.85 values and matches preset")

        let balNormal = motionMetrics(.balancedSplit)
        let balGear1 = motionMetrics(.balancedSplit, buttons: [.l2Press])
        let balGear2 = motionMetrics(.balancedSplit, buttons: [.l1])
        expect(balGear1.cursor < balNormal.cursor && balNormal.cursor < balGear2.cursor &&
               balGear1.scroll < balNormal.scroll && balNormal.scroll < balGear2.scroll &&
               balGear1.zoom < balNormal.zoom && balNormal.zoom < balGear2.zoom,
               "balancedSplit: Gear 1 slows while Gear 2 boosts relative to normal baseline")
        expect(cfg.displayTitle(for: .sniperHold) == "一档减速" && cfg.displayTitle(for: .turboHold) == "二档提速" &&
               cfg.gearSliderTitle(for: .chord) == "一档倍率 · 减速" && cfg.gearSliderTitle(for: .fastChord) == "二档倍率 · 提速" &&
               cfg.gearSliderTitle(for: .primary) == "默认速度" && cfg.displayTitle(for: .leftClick) == "左键",
               "balancedSplit dynamic displayTitle and gearSliderTitle labels match 减速/提速")

        cfg.applySpeedPreset(.fastBaseTwoStageSlow)
        expect(cfg.matchingSpeedPreset == .fastBaseTwoStageSlow &&
               cfg.displayTitle(for: .sniperHold) == "一档减速" && cfg.displayTitle(for: .turboHold) == "二档减速" &&
               cfg.gearSliderTitle(for: .chord) == "一档倍率 · 减速" && cfg.gearSliderTitle(for: .fastChord) == "二档倍率 · 减速",
               "fastBaseTwoStageSlow labels both gears as 减速")

        cfg.sniperScale = 1.0
        cfg.turboScale = 1.0
        expect(cfg.matchingSpeedPreset == nil &&
               cfg.displayTitle(for: .sniperHold) == "一档组合" && cfg.displayTitle(for: .turboHold) == "二档组合" &&
               cfg.gearSliderTitle(for: .chord) == "一档倍率 · 原速" && cfg.gearSliderTitle(for: .fastChord) == "二档倍率 · 原速",
               "Exact 1.00× original speed yields 组合 / 原速 labels and nil matchingSpeedPreset")

        cfg.sniperScale = 2.0
        cfg.turboScale = 0.5
        expect(cfg.matchingSpeedPreset == .balancedSplit && cfg.displayTitle(for: .sniperHold) == "一档提速" &&
               cfg.displayTitle(for: .turboHold) == "二档减速" && cfg.gearSliderTitle(for: .chord) == "一档倍率 · 提速" &&
               cfg.gearSliderTitle(for: .fastChord) == "二档倍率 · 减速",
               "Mixed fast-Gear1 + slow-Gear2 profile matches balancedSplit and renders 提速/减速 labels")

        cfg.applySpeedPreset(.precisionBaseTwoStageBoost)
        expect(cfg.cursorSpeed == 0.35 && cfg.scrollSpeed == 0.32 && cfg.sniperScale == 2.20 && cfg.turboScale == 3.80 &&
               cfg.matchingSpeedPreset == .precisionBaseTwoStageBoost &&
               ButtonBinding.sniperHold.shortTitle == "按住一档" && ButtonBinding.turboHold.shortTitle == "按住二档",
               "precisionBaseTwoStageBoost restores exact defaults and shortTitle uses 按住一档 / 按住二档")
    }
}

// Architectural root-cause regression test: controller buttons must NEVER cross-talk into KeyRecorderPopover,
// while cursor movement, right-stick scroll, L2 slow-down, and mouse clicks remain active for UI operation.
do {
    let run = ControllerRun()
    let keyboard = CockpitKeyboard(frame: .zero)
    keyboard.recordingInput = .triangle
    keyboard.onAction = { action in
        if case .record(let input, let binding) = action {
            run.pad.setBinding(binding, for: input)
            return true
        }
        return false
    }
    let originalPost = run.pad.synthesizer.postEvent
    run.pad.synthesizer.postEvent = { cg in
        originalPost(cg)
        if let ns = NSEvent(cgEvent: cg), ns.type == .keyDown || ns.type == .flagsChanged {
            _ = keyboard.handle(ns)
        }
    }

    // Layer 1: Coordinator suppresses gamepad keyboard/modifier dispatch while recording, keeping mouse/scroll active.
    run.pad.isRecordingShortcut = true
    run.tick([.square])      // ⌫
    run.tick([.cross])       // Esc
    run.tick([.circle])      // fn × 2
    run.tick([.dpadDown])    // ↓
    run.tick([.l1])          // L1 Gear 2
    run.tick([.r2Press], x: 0.85, ry: 0.85) // Mouse click + cursor + scroll must keep working!
    run.tick()
    RunLoop.main.run(until: Date().addingTimeInterval(0.08))
    expect(run.pad.config.binding(for: .triangle) == .keyShortcut(KeyShortcut(keyCode: 0x24)),
           "Pressing DualSense buttons while recording must NEVER overwrite the edited button's shortcut")
    expect(run.types.contains(.leftMouseDown) && run.types.contains(.leftMouseUp) &&
           run.types.contains(.scrollWheel) &&
           !run.types.contains(.keyDown) && !run.types.contains(.flagsChanged),
           "While recording, mouse clicks/cursor/scroll still work for UI control while gamepad keys stay silent")

    // Layer 2: Even if an in-flight synthesized CGEvent arrives directly at CockpitKeyboard, eventSourceUserData rejects it.
    run.pad.isRecordingShortcut = false
    run.events.removeAll()
    run.tick([.square]) // Synthesizes tagged ⌫ keyDown/keyUp -> forwarded to keyboard.handle(ns)
    waitForEvents { run.events.count >= 2 }
    expect(run.events.first?.getIntegerValueField(.eventSourceUserData) == DesktopEventSynthesizer.synthesizedEventTag,
           "Every keyboard event synthesized by DesktopEventSynthesizer carries synthesizedEventTag")
    expect(run.pad.config.binding(for: .triangle) == .keyShortcut(KeyShortcut(keyCode: 0x24)),
           "CockpitKeyboard must reject Restpad-synthesized key events even if already in-flight")

    // Physical keyboard event (untagged) STILL records immediately!
    let physicalCmdC = keyEvent(0x08, "c", .command)
    expect(keyboard.handle(physicalCmdC) &&
           run.pad.config.binding(for: .triangle) == .keyShortcut(KeyShortcut(keyCode: 0x08, modifiersRaw: CGEventFlags.maskCommand.rawValue)),
           "Real physical keyboard shortcut ⌘C records immediately onto the edited button")
}

// Swap Left & Right sticks (right stick -> cursor, left stick -> scroll) + L2 Gear 1 scaling + config persistence.
do {
    let run = ControllerRun()
    run.pad.config.swapSticks = false
    run.tick(x: 0.85)
    expect(run.types == [.mouseMoved], "Default stick layout maps left stick to cursor")
    run.events.removeAll()
    run.tick(ry: 0.85)
    expect(run.types == [.scrollWheel], "Default stick layout maps right stick to scroll")

    run.pad.config.swapSticks = true
    run.events.removeAll()
    for _ in 0..<10 { run.tick(rx: 0.85) }
    let swappedCurNormal = run.events.filter { $0.type == .mouseMoved }.reduce(Int64(0)) { $0 + abs($1.getIntegerValueField(.mouseEventDeltaX)) }
    expect(run.types.allSatisfy { $0 == .mouseMoved } && !run.types.isEmpty && swappedCurNormal > 20,
           "With swapSticks=true, right stick controls cursor movement (got \(run.types), delta \(swappedCurNormal))")

    let boostRun = ControllerRun()
    boostRun.pad.config.swapSticks = true
    for _ in 0..<10 { boostRun.tick(l2: 1.0, rx: 0.85) }
    let swappedCurBoost = boostRun.events.filter { $0.type == .mouseMoved }.reduce(Int64(0)) { $0 + abs($1.getIntegerValueField(.mouseEventDeltaX)) }
    expect(swappedCurBoost > swappedCurNormal * 2,
           "L2 Gear 1 boost (2.20×) still scales cursor speed when sticks are swapped (normal=\(swappedCurNormal), boost=\(swappedCurBoost))")

    run.events.removeAll()
    run.tick(x: 0.85)
    expect(run.types == [.scrollWheel], "With swapSticks=true, left stick controls scroll wheel")

    var swapCfg = RestpadConfig()
    swapCfg.swapSticks = true
    do {
        try swapCfg.save(to: tmpFile)
        expect(RestpadConfig.load(from: tmpFile).swapSticks == true, "swapSticks persists cleanly across save/load")
    } catch {
        expect(false, "swapSticks config save threw: \(error)")
    }
}

// L2 + Second-Layer Chord Bindings (Solution B): default ⌘C / ⌘V, release ordering, fallthrough, and persistence.
do {
    let run = ControllerRun()
    // 1. Primary □ -> ⌫, L2 + □ -> ⌘C; Primary △ -> ↩, L2 + △ -> ⌘V
    run.tick([.square])
    waitForEvents { run.events.count >= 2 }
    expect(run.events[0].type == .keyDown &&
           run.events[0].getIntegerValueField(.keyboardEventKeycode) == 0x33 &&
           run.events[0].flags.isEmpty,
           "Tapping □ alone fires primary ⌫")
    run.tick()

    run.events.removeAll()
    run.tick(l2: 1.0)
    run.tick([.square], l2: 1.0)
    waitForEvents { run.events.count >= 2 }
    expect(run.events[0].type == .keyDown &&
           run.events[0].getIntegerValueField(.keyboardEventKeycode) == 0x08 &&
           run.events[0].flags == .maskCommand,
           "Holding L2 + tapping □ fires second-layer ⌘C (Copy)")

    // 2. Releasing L2 BEFORE releasing □ must NOT fire primary ⌫!
    run.events.removeAll()
    run.tick([.square], l2: 0.0)
    run.tick()
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    expect(run.events.isEmpty, "Releasing L2 before releasing □ must not trigger stray primary ⌫")

    // 3. L2 + △ -> ⌘V
    run.tick(l2: 1.0)
    run.tick([.triangle], l2: 1.0)
    waitForEvents { run.events.count >= 2 }
    expect(run.events[0].type == .keyDown &&
           run.events[0].getIntegerValueField(.keyboardEventKeycode) == 0x09 &&
           run.events[0].flags == .maskCommand,
           "Holding L2 + tapping △ fires second-layer ⌘V (Paste)")
    run.tick()

    // 4. Unchorded buttons (R2 leftClick, R3 zoomIn) fall through cleanly while L2 is held!
    run.events.removeAll()
    run.tick([.r2Press], l2: 1.0, x: 0.85)
    run.tick(l2: 1.0)
    expect(run.types == [.leftMouseDown, .leftMouseDragged, .leftMouseUp],
           "Unchorded R2 still performs slow left-click/drag while L2 is held")

    run.events.removeAll()
    run.tick([.r3], l2: 1.0)
    run.tick()
    let chordZoom = run.events.compactMap { NSEvent(cgEvent: $0) }.filter { $0.type == .magnify }
    expect(chordZoom.first?.phase == .began && chordZoom.last?.phase == .ended && (chordZoom[1].magnification > 0),
           "Unchorded R3 still performs slow pinch-zoom while L2 is held")

    // 5. Persistence: missing chordBindings in older JSON receives default ⌘C/⌘V; explicit empty chordBindings stays empty.
    do {
        try Data(#"{"cursorSpeed":0.8,"bindings":["cross",{"keyShortcut":{"_0":{"display":"Esc","keyCode":53,"modifiersRaw":0}}}]}"#.utf8).write(to: tmpFile)
        let upgraded = RestpadConfig.load(from: tmpFile)
        expect(upgraded.chordBinding(for: .square) == RestpadConfig.defaultChordBindings[.square] &&
               upgraded.chordBinding(for: .triangle) == RestpadConfig.defaultChordBindings[.triangle],
               "Pre-chord config.json without chordBindings automatically receives default L2+□ (⌘C) and L2+△ (⌘V)")

        var cleared = RestpadConfig()
        cleared.chordBindings = [:]
        try cleared.save(to: tmpFile)
        let reloadedEmpty = RestpadConfig.load(from: tmpFile)
        expect(reloadedEmpty.chordBindings.isEmpty && reloadedEmpty.chordBinding(for: .square).isUnbound,
               "Explicitly cleared chordBindings persists as empty across save/load restarts")
    } catch {
        expect(false, "chordBindings persistence test threw: \(error)")
    }
}

// L2-held direct chord layer opening + window-level click-outside popover dismissal.
do {
    let presentation = CockpitPresentation()
    presentation.select(.square, layer: .chord)
    expect(presentation.recordingInput == .square && presentation.recordingLayer == .chord,
           "Clicking a button while holding L2 opens KeyRecorderPopover directly on the L2+ chord tab")
    presentation.select(.square, layer: .primary)
    expect(presentation.recordingInput == .square && presentation.recordingLayer == .primary,
           "Clicking the same button without L2 switches the open popover to primary layer instead of leaving chord stuck")
    presentation.select(.square, layer: .primary)
    expect(presentation.recordingInput == nil && presentation.recordingLayer == .primary,
           "Clicking the same button on the same layer toggles the popover closed")

    // Window-level outside-click dismissal with real NSWindow + flipped stage/popover anchor views.
    final class FlippedBox: NSView { override var isFlipped: Bool { true } }
    let win = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1060, height: 680), styleMask: .borderless, backing: .buffered, defer: false)
    let root = FlippedBox(frame: CGRect(x: 0, y: 0, width: 1060, height: 680))
    win.contentView = root
    let stageBox = FlippedBox(frame: CGRect(x: 286, y: 168.5, width: 488, height: 335))
    let popoverBox = FlippedBox(frame: CGRect(x: 764, y: 66, width: 278, height: 344))
    let keyboard = CockpitKeyboard(frame: .zero)
    root.addSubview(stageBox)
    root.addSubview(popoverBox)
    root.addSubview(keyboard)
    keyboard.stageView = stageBox
    keyboard.popoverView = popoverBox
    keyboard.recordingInput = .r1

    var dismissedCount = 0
    keyboard.onAction = { action in
        if action == .dismissRecorder {
            dismissedCount += 1
            keyboard.recordingInput = nil
            return true
        }
        return false
    }

    func mouseDown(atTopLeft pt: CGPoint) -> NSEvent {
        // Convert top-left SwiftUI point to AppKit bottom-left NSWindow point
        let winPt = CGPoint(x: pt.x, y: 680 - pt.y)
        return NSEvent.mouseEvent(with: .leftMouseDown, location: winPt, modifierFlags: [], timestamp: 1,
                                  windowNumber: win.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    }

    // 1. Clicking inside KeyRecorderPopover must NOT dismiss it.
    let insideConsumed = keyboard.handleMouseDown(mouseDown(atTopLeft: CGPoint(x: 850, y: 200)))
    expect(!insideConsumed && dismissedCount == 0 && keyboard.recordingInput == .r1,
           "Clicking inside KeyRecorderPopover keeps it open and passes event to popover controls")

    // 2. Clicking directly on another DualSense button (Square at u=0.725, v=0.304) must NOT dismiss before stage switches.
    let squarePt = CGPoint(x: 286 + 0.725 * 488, y: 168.5 + 0.304 * 335)
    let onButtonConsumed = keyboard.handleMouseDown(mouseDown(atTopLeft: squarePt))
    expect(!onButtonConsumed && dismissedCount == 0 && keyboard.recordingInput == .r1,
           "Clicking directly on a DualSense button passes through so DualSenseStageView switches to that button")

    // 3. Clicking empty outer white margin immediately dismisses on mouseDown!
    _ = keyboard.handleMouseDown(mouseDown(atTopLeft: CGPoint(x: 100, y: 340)))
    expect(dismissedCount == 1 && keyboard.recordingInput == nil,
           "Left-clicking outer white canvas immediately dismisses KeyRecorderPopover")

    // 4. Clicking top hidden-titlebar band immediately dismisses!
    keyboard.recordingInput = .r1
    _ = keyboard.handleMouseDown(mouseDown(atTopLeft: CGPoint(x: 530, y: 16)))
    expect(dismissedCount == 2 && keyboard.recordingInput == nil,
           "Left-clicking top titlebar strip immediately dismisses KeyRecorderPopover")

    // 5. Clicking empty white space between controller grips (inside stage rect, hitTest == nil) immediately dismisses!
    keyboard.recordingInput = .r1
    _ = keyboard.handleMouseDown(mouseDown(atTopLeft: CGPoint(x: 286 + 0.50 * 488, y: 168.5 + 0.85 * 335)))
    expect(dismissedCount == 3 && keyboard.recordingInput == nil,
           "Left-clicking empty white gap between controller grips immediately dismisses KeyRecorderPopover")

    // 6. Inside Settings modal, clicking outside KeyRecorderPopover dismisses AND consumes event so modal stays open!
    keyboard.recordingInput = .r1
    keyboard.isModalOpen = true
    let modalOutsideConsumed = keyboard.handleMouseDown(mouseDown(atTopLeft: CGPoint(x: 100, y: 340)))
    expect(modalOutsideConsumed && dismissedCount == 4 && keyboard.recordingInput == nil,
           "Clicking outside KeyRecorderPopover inside Settings dismisses and consumes event so modal stays open")

    // 7. Window losing focus (user clicks another app) dismisses open recorder!
    keyboard.recordingInput = .r1
    NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: win)
    expect(dismissedCount == 5 && keyboard.recordingInput == nil,
           "Window resigning key immediately dismisses open KeyRecorderPopover")
}

// Unified vs. Left/Right Split Touchpad Press mode: latching, mid-drag stability, L2+ chord, and persistence.
do {
    let run = ControllerRun()
    // 1. Default unified mode: clicking left or right side of touchpad both fire .touchpadPress (.leftClick)
    run.pad.config.touchpadSplitClickEnabled = false
    run.tick([.touchpadPress], tpActive: true, tpX: -0.6)
    run.tick(tpActive: true, tpX: -0.6)
    run.tick([.touchpadPress], tpActive: true, tpX: 0.6)
    run.tick(tpActive: true, tpX: 0.6)
    expect(run.types == [.leftMouseDown, .leftMouseUp, .leftMouseDown, .leftMouseUp],
           "Unified touchpad mode triggers .touchpadPress (.leftClick) regardless of left/right touch X")

    // 2. Split mode: left half -> .touchpadLeft (.leftClick), right half -> .touchpadRight (.rightClick)
    run.pad.config.touchpadSplitClickEnabled = true
    run.events.removeAll()
    run.tick([.touchpadPress], tpActive: true, tpX: -0.5)
    // Slide finger across x = 0 while keeping physical touchpad click held: must stay latched to .touchpadLeft!
    run.tick([.touchpadPress], tpActive: true, tpX: 0.5)
    run.tick(tpActive: true, tpX: 0.5)
    expect(run.types.contains(.leftMouseDown) && run.types.contains(.leftMouseUp) &&
           !run.types.contains(.rightMouseDown),
           "Split touchpad latches left-half press cleanly even if finger slides across center while held")

    run.tick() // Lift finger before tapping right half
    run.events.removeAll()
    run.tick([.touchpadPress], tpActive: true, tpX: 0.55)
    run.tick(tpActive: true, tpX: 0.55)
    expect(run.types == [.rightMouseDown, .rightMouseUp],
           "Split touchpad right-half press fires .touchpadRight (.rightClick)")

    // 3. L2 + Split touchpad chord support
    run.pad.setBinding(.keyShortcut(KeyShortcut(keyCode: 0x08, modifiersRaw: CGEventFlags.maskCommand.rawValue)),
                       for: .touchpadLeft, layer: .chord)
    run.events.removeAll()
    run.tick(l2: 1.0, tpActive: true, tpX: -0.5)
    run.tick([.touchpadPress], l2: 1.0, tpActive: true, tpX: -0.5)
    waitForEvents { run.events.count >= 2 }
    expect(run.events.first?.type == .keyDown &&
           run.events.first?.getIntegerValueField(.keyboardEventKeycode) == 0x08 &&
           run.events.first?.flags == .maskCommand,
           "Split touchpad supports independent L2+ chord bindings on left/right halves")
    run.tick()

    // 4. Persistence & legacy upgrade seeding
    do {
        try Data(#"{"bindings":["touchpadPress",{"leftClick":{}}]}"#.utf8).write(to: tmpFile)
        let upgraded = RestpadConfig.load(from: tmpFile)
        expect(!upgraded.touchpadSplitClickEnabled &&
               upgraded.binding(for: .touchpadLeft) == .leftClick &&
               upgraded.binding(for: .touchpadRight) == .rightClick,
               "Pre-split config.json stays unified by default while seeding leftClick/rightClick defaults for split mode")

        var splitCfg = RestpadConfig()
        splitCfg.touchpadSplitClickEnabled = true
        splitCfg.bindings[.touchpadLeft] = .zoomOut
        splitCfg.bindings[.touchpadRight] = .zoomIn
        try splitCfg.save(to: tmpFile)
        let reloaded = RestpadConfig.load(from: tmpFile)
        expect(reloaded.touchpadSplitClickEnabled &&
               reloaded.binding(for: .touchpadLeft) == .zoomOut &&
               reloaded.binding(for: .touchpadRight) == .zoomIn,
               "Split touchpad mode and independent left/right bindings persist cleanly across restarts")
    } catch {
        expect(false, "Split touchpad persistence test threw: \(error)")
    }
}

// Deterministic seeded 2,500-step state-machine property test (mouse button pairing + zero stuck modifiers/buttons/zoom).
do {
    struct SplitMix64 {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
        mutating func int(_ upperBound: Int) -> Int {
            Int(next() % UInt64(upperBound))
        }
    }

    let run = ControllerRun()
    var rng = SplitMix64(state: 0x5245_5354_5041_4401)
    let allInputs = GamepadInputID.allCases
    let sampleBindings: [ButtonBinding] = [
        .leftClick, .rightClick, .middleClick,
        .zoomIn, .zoomOut,
        .holdModifier(.shift), .holdModifier(.command), .holdModifier(.option),
        .sniperHold, .turboHold, .toggleIntercept, .none,
        .keyShortcut(KeyShortcut(keyCode: 0x33)),
        .doubleTapModifier(.fn),
    ]
    let triggerLevels: [Double] = [0.0, 0.24, 0.32, 0.55, 1.0]
    let stickYLevels: [Double] = [-0.85, 0.0, 0.85]
    let stickModes = ScrollStickGearMode.allCases

    var downButtons: Set<CGMouseButton> = []
    var currentFlags: CGEventFlags = []
    var zoomOpen = false
    var zoomSign = 0
    var processedEvents = 0
    var pairingViolations = 0
    var dragViolations = 0
    var zoomViolations = 0
    var stuckViolations = 0

    var clickTransitions = 0
    var modifierTransitions = 0
    var zoomGestures = 0
    var midHoldRebinds = 0
    var midHoldPauses = 0
    var hotSwaps = 0

    func verifyEventStream() {
        while processedEvents < run.events.count {
            let ev = run.events[processedEvents]
            processedEvents += 1
            if ev.type.rawValue == 29 && ev.getIntegerValueField(CGEventField(rawValue: 110)!) == DesktopEventSynthesizer.zoomHIDSubtype {
                let phase = ev.getIntegerValueField(CGEventField(rawValue: 132)!)
                let delta = ev.getDoubleValueField(CGEventField(rawValue: 113)!)
                switch phase {
                case Int64(CGGesturePhase.began.rawValue):
                    if zoomOpen || delta != 0 { zoomViolations += 1 }
                    zoomOpen = true
                    zoomSign = 0
                    zoomGestures += 1
                case Int64(CGGesturePhase.changed.rawValue):
                    let sign = delta > 0 ? 1 : (delta < 0 ? -1 : 0)
                    if !zoomOpen || sign == 0 || (zoomSign != 0 && sign != zoomSign) { zoomViolations += 1 }
                    if zoomSign == 0 { zoomSign = sign }
                case Int64(CGGesturePhase.ended.rawValue):
                    if !zoomOpen || delta != 0 { zoomViolations += 1 }
                    zoomOpen = false
                    zoomSign = 0
                default:
                    zoomViolations += 1
                }
                continue
            }
            switch ev.type {
            case .leftMouseDown:
                if !downButtons.insert(.left).inserted { pairingViolations += 1 }
                clickTransitions += 1
            case .leftMouseUp:
                if downButtons.remove(.left) == nil { pairingViolations += 1 }
            case .rightMouseDown:
                if !downButtons.insert(.right).inserted { pairingViolations += 1 }
                clickTransitions += 1
            case .rightMouseUp:
                if downButtons.remove(.right) == nil { pairingViolations += 1 }
            case .otherMouseDown:
                if !downButtons.insert(.center).inserted { pairingViolations += 1 }
                clickTransitions += 1
            case .otherMouseUp:
                if downButtons.remove(.center) == nil { pairingViolations += 1 }
            case .leftMouseDragged:
                if !downButtons.contains(.left) { dragViolations += 1 }
            case .rightMouseDragged:
                if !downButtons.contains(.right) { dragViolations += 1 }
            case .otherMouseDragged:
                if !downButtons.contains(.center) { dragViolations += 1 }
            case .flagsChanged:
                currentFlags = ev.flags.intersection([.maskShift, .maskCommand, .maskAlternate, .maskControl, .maskSecondaryFn])
                modifierTransitions += 1
            default:
                break
            }
        }
    }

    var activeButtons: Set<GamepadInputID> = []
    var l2 = 0.0
    var r2 = 0.0
    var ry = 0.0
    var connected = true
    run.pad.handleHIDConnectionChange(connected: true, name: "USB", transport: "USB")

    for step in 0..<2500 {
        let roll = rng.int(100)
        if roll < 52 {
            // Toggle 1..3 buttons and adjust triggers + stick
            let toggleCount = 1 + rng.int(3)
            for _ in 0..<toggleCount {
                let btn = allInputs[rng.int(allInputs.count)]
                if activeButtons.contains(btn) { activeButtons.remove(btn) } else { activeButtons.insert(btn) }
            }
            l2 = triggerLevels[rng.int(triggerLevels.count)]
            r2 = triggerLevels[rng.int(triggerLevels.count)]
            let sx = rng.int(3) == 0 ? 0.9 : 0.0
            ry = stickYLevels[rng.int(stickYLevels.count)]
            if connected {
                run.tick(activeButtons, l2: l2, r2: r2, x: sx, ry: ry)
            }
        } else if roll < 68 {
            // Live rebind, stick-mode toggle, or reset while buttons/sticks may be held
            if !downButtons.isEmpty || !currentFlags.isEmpty { midHoldRebinds += 1 }
            let action = rng.int(10)
            if action == 0 {
                run.pad.resetDefaultBindings()
            } else if action == 1 {
                run.pad.config.chordScrollStickMode = stickModes[rng.int(stickModes.count)]
            } else if action == 2 {
                run.pad.config.fastChordScrollStickMode = stickModes[rng.int(stickModes.count)]
            } else {
                let target = allInputs[rng.int(allInputs.count)]
                let binding = sampleBindings[rng.int(sampleBindings.count)]
                let layers: [BindingLayer] = [.primary, .chord, .fastChord]
                let layer = layers[rng.int(3)]
                run.pad.setBinding(binding, for: target, layer: layer)
            }
        } else if roll < 80 {
            // Toggle pause / resume mid-stream
            if !downButtons.isEmpty || !currentFlags.isEmpty || zoomOpen { midHoldPauses += 1 }
            run.pad.config.interceptEnabled.toggle()
            verifyEventStream()
            if !run.pad.config.interceptEnabled && (!downButtons.isEmpty || !currentFlags.isEmpty || zoomOpen) {
                stuckViolations += 1
            }
        } else if roll < 92 {
            // USB <-> Bluetooth hot-swap or disconnect (including BT wake with PS held)
            hotSwaps += 1
            let mode = rng.int(3)
            if mode == 0 {
                connected = false
                activeButtons.removeAll(); l2 = 0; r2 = 0; ry = 0
                run.pad.handleHIDConnectionChange(connected: false, name: "", transport: "USB")
                verifyEventStream()
                if !downButtons.isEmpty || !currentFlags.isEmpty || zoomOpen { stuckViolations += 1 }
            } else {
                connected = true
                let transport = mode == 1 ? "USB" : "Bluetooth"
                ry = 0
                run.pad.handleHIDConnectionChange(connected: true, name: "DualSense", transport: transport)
                verifyEventStream()
                if !downButtons.isEmpty || !currentFlags.isEmpty || zoomOpen { stuckViolations += 1 }
                if transport == "Bluetooth" && rng.int(2) == 0 {
                    activeButtons = [.ps]
                    l2 = 0; r2 = 0; ry = 0
                    run.tick(activeButtons, l2: 0, r2: 0)
                }
            }
        } else {
            // Full physical release quiescence check
            activeButtons.removeAll(); l2 = 0; r2 = 0; ry = 0
            if connected {
                run.tick([], l2: 0, r2: 0, ry: 0)
            }
            verifyEventStream()
            if !downButtons.isEmpty || zoomOpen { stuckViolations += 1 }
        }

        verifyEventStream()
        // Exact per-step ownership invariant: Shift/Command/Option flags and zoom gestures can ONLY be active while
        // control is enabled, connected, and a currently pressed input (or active pinch-zoom stick) owns that action.
        let heldModFlags = currentFlags.intersection([.maskShift, .maskCommand, .maskAlternate])
        var allowedModFlags: CGEventFlags = []
        var canZoom = false
        if connected && run.pad.config.interceptEnabled {
            var slowLayerHeld = false
            var fastLayerHeld = false
            func allow(_ binding: ButtonBinding, primary: Bool = false) {
                switch binding {
                case .holdModifier(let m): allowedModFlags.formUnion(m.cgFlag)
                case .zoomIn, .zoomOut: canZoom = true
                case .sniperHold where primary: slowLayerHeld = true
                case .turboHold where primary: fastLayerHeld = true
                default: break
                }
            }
            for btn in activeButtons {
                allow(run.pad.config.binding(for: btn), primary: true)
                allow(run.pad.config.chordBinding(for: btn))
                allow(run.pad.config.fastChordBinding(for: btn))
            }
            if l2 >= 0.25 {
                allow(run.pad.config.binding(for: .l2Press), primary: true)
                allow(run.pad.config.chordBinding(for: .l2Press))
                allow(run.pad.config.fastChordBinding(for: .l2Press))
            }
            if r2 >= 0.25 {
                allow(run.pad.config.binding(for: .r2Press), primary: true)
                allow(run.pad.config.chordBinding(for: .r2Press))
                allow(run.pad.config.fastChordBinding(for: .r2Press))
            }
            if abs(ry) > 0.10 {
                if slowLayerHeld && run.pad.config.chordScrollStickMode == .pinchZoom { canZoom = true }
                if fastLayerHeld && run.pad.config.fastChordScrollStickMode == .pinchZoom { canZoom = true }
            }
        }
        if !heldModFlags.subtracting(allowedModFlags).isEmpty || (zoomOpen && !canZoom) {
            stuckViolations += 1
        }
        if step % 125 == 124 {
            // Periodic quiescence checkpoint: pause + drain async keyboard strokes -> everything must be strictly 0
            let wasEnabled = run.pad.config.interceptEnabled
            run.pad.config.interceptEnabled = false
            verifyEventStream()
            if !downButtons.isEmpty || !currentFlags.isEmpty || zoomOpen { stuckViolations += 1 }
            activeButtons.removeAll(); l2 = 0; r2 = 0; ry = 0
            if connected { run.tick([], l2: 0, r2: 0, ry: 0) }
            run.pad.config.interceptEnabled = wasEnabled
        }
    }

    // Final release + drain
    activeButtons.removeAll(); l2 = 0; r2 = 0
    if connected { run.tick([], l2: 0, r2: 0) }
    run.pad.config.interceptEnabled = false
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    verifyEventStream()
    if !downButtons.isEmpty || !currentFlags.isEmpty || zoomOpen { stuckViolations += 1 }

    expect(pairingViolations == 0, "Seeded 2,500-step PBT must never double-down or double-up any mouse button (got \(pairingViolations))")
    expect(dragViolations == 0, "Seeded 2,500-step PBT must never emit MouseDragged while button is up (got \(dragViolations))")
    expect(zoomViolations == 0, "Seeded 2,500-step PBT must strictly bracket magnify began -> changed -> ended phases (got \(zoomViolations))")
    expect(stuckViolations == 0, "Seeded 2,500-step PBT must leave zero stuck mouse buttons, modifiers, or zoom gestures (got \(stuckViolations))")
    expect(clickTransitions > 50 && modifierTransitions > 50 && zoomGestures > 20 && midHoldRebinds > 20 && midHoldPauses > 15 && hotSwaps > 20,
           "PBT must be non-vacuous (clicks=\(clickTransitions), mods=\(modifierTransitions), zooms=\(zoomGestures), rebinds=\(midHoldRebinds), pauses=\(midHoldPauses), swaps=\(hotSwaps))")
}

// Role-based dual speed modifiers (.sniperHold Slow + .turboHold Fast) on arbitrary non-L1/L2 keys.
do {
    expect(ButtonBinding.turboHold.shortTitle == "按住二档" &&
           ButtonBinding.sniperHold.shortTitle == "按住一档" &&
           ButtonBinding.sniperHold.speedModifierLayer == .chord &&
           ButtonBinding.turboHold.speedModifierLayer == .fastChord &&
           ButtonBinding.leftClick.speedModifierLayer == nil &&
           BindingLayer.allCases == [.primary, .chord, .fastChord],
           "sniperHold/turboHold format as 按住一档/按住二档 and map roles cleanly to chord / fastChord layers")

    func cursorDistance(buttons: Set<GamepadInputID>, configMod: (inout RestpadConfig) -> Void = { _ in }) -> Int64 {
        let run = ControllerRun()
        var cfg = run.pad.config
        configMod(&cfg)
        run.pad.config = cfg
        for _ in 0..<12 { run.tick(buttons, x: 0.85) }
        return run.events.filter { $0.type == .mouseMoved }.reduce(Int64(0)) { $0 + abs($1.getIntegerValueField(.mouseEventDeltaX)) }
    }
    let curNormal = cursorDistance(buttons: [])
    let curFastL1 = cursorDistance(buttons: [.l1]) { $0.bindings[.l1] = .turboHold }
    let curFastAnalogHalf: Int64 = {
        let run = ControllerRun()
        run.pad.setBinding(.turboHold, for: .r2Press)
        for _ in 0..<12 { run.tick(r2: 0.5, x: 0.85) }
        return run.events.filter { $0.type == .mouseMoved }.reduce(Int64(0)) { $0 + abs($1.getIntegerValueField(.mouseEventDeltaX)) }
    }()
    expect(curFastL1 > curNormal && Double(curFastL1) / Double(curNormal) > 3.5 && Double(curFastL1) / Double(curNormal) < 4.1,
           "L1 bound to .turboHold accelerates left-stick cursor by default turboScale 3.80× (fast=\(curFastL1), normal=\(curNormal))")
    expect(curFastAnalogHalf > curNormal && Double(curFastAnalogHalf) / Double(curNormal) > 2.2 && Double(curFastAnalogHalf) / Double(curNormal) < 2.6,
           "Analog pull on arbitrary .turboHold trigger scales speed to ~2.40× at half pull (half=\(curFastAnalogHalf), normal=\(curNormal))")

    func touchpadDistance(fast: Bool) -> Int64 {
        let run = ControllerRun()
        if fast { run.pad.setBinding(.turboHold, for: .l1) }
        run.tick(fast ? [.l1] : [], tpActive: true, tpX: 0, tpY: 0)
        for i in 1...4 { run.tick(fast ? [.l1] : [], tpActive: true, tpX: Double(i) * 0.02, tpY: 0) }
        return run.events.filter { $0.type == .mouseMoved }.reduce(Int64(0)) { $0 + abs($1.getIntegerValueField(.mouseEventDeltaX)) }
    }
    let tpNormal = touchpadDistance(fast: false)
    let tpFast = touchpadDistance(fast: true)
    expect(tpFast > tpNormal && Double(tpFast) / Double(tpNormal) > 1.6,
           "TurboHold accelerates touchpad micro-aim gain (fast=\(tpFast), normal=\(tpNormal))")

    func scrollDistance(fast: Bool) -> (x: Int64, y: Int64) {
        let run = ControllerRun()
        if fast { run.pad.setBinding(.turboHold, for: .create) } // Non-shoulder arbitrary button as Fast trigger
        for _ in 0..<10 { run.tick(fast ? [.create] : [], rx: 0.85, ry: 0.85) }
        let scrolls = run.events.filter { $0.type == .scrollWheel }
        let sx = scrolls.reduce(Int64(0)) { $0 + abs($1.getIntegerValueField(.scrollWheelEventPointDeltaAxis2)) }
        let sy = scrolls.reduce(Int64(0)) { $0 + abs($1.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)) }
        return (sx, sy)
    }
    let scrNormal = scrollDistance(fast: false)
    let scrFast = scrollDistance(fast: true)
    expect(scrFast.x > scrNormal.x && scrFast.y > scrNormal.y &&
           Double(scrFast.x) / Double(scrNormal.x) > 1.5 && Double(scrFast.y) / Double(scrNormal.y) > 1.5,
           "TurboHold on non-shoulder Create button accelerates 2D scroll on both axes (fast=\(scrFast), normal=\(scrNormal))")

    func zoomMagnitudes(fast: Bool) -> [Double] {
        let run = ControllerRun()
        if fast { run.pad.setBinding(.turboHold, for: .l1) }
        if fast { run.tick([.l1]) }
        run.events.removeAll()
        run.tick(fast ? [.l1, .r3] : [.r3])
        run.tick(fast ? [.l1, .r3] : [.r3])
        var result: [Double] = []
        for ev in run.events where ev.type.rawValue == 29 {
            let phase = ev.getIntegerValueField(CGEventField(rawValue: 132)!)
            if phase == Int64(CGGesturePhase.changed.rawValue) {
                result.append(ev.getDoubleValueField(CGEventField(rawValue: 113)!))
            }
        }
        return result
    }
    let magNormal = zoomMagnitudes(fast: false)
    let magFast = zoomMagnitudes(fast: true)
    expect(magNormal.count >= 2 && magFast.count >= 2 &&
           abs(magFast[0] - magNormal[0] * 3.80) < 0.004 &&
           abs(magFast[1] - magNormal[1] * 3.80) < 0.002,
           "TurboHold accelerates pinch-zoom initial and continuous magnitudes by default 3.80× (normal=\(magNormal), fast=\(magFast))")

    // Held-key auto-repeat accelerates with default turboScale 3.80 (0.055 / 3.80 ≈ 14.5ms, floored to 22ms < 35ms probe < 55ms normal).
    func repeatCountAt35msAfterFirstRepeat(fast: Bool) -> Int {
        let run = ControllerRun()
        if fast { run.pad.setBinding(.turboHold, for: .l1) }
        var now: TimeInterval = 500.0
        run.pad.uptime = { now }
        let held: Set<GamepadInputID> = fast ? [.l1, .dpadRight] : [.dpadRight]
        run.tick(held)
        waitForEvents { run.events.count >= 2 }
        now = 500.36
        run.tick(held)
        waitForEvents { run.events.count >= 4 }
        now = 500.395
        run.tick(held)
        RunLoop.main.run(until: Date().addingTimeInterval(0.09))
        return run.events.count
    }
    let repNormal = repeatCountAt35msAfterFirstRepeat(fast: false)
    let repFast = repeatCountAt35msAfterFirstRepeat(fast: true)
    expect(repNormal == 4 && repFast >= 6,
           "TurboHold accelerates held shortcut auto-repeat cadence (normal events=\(repNormal), fast events=\(repFast))")

    // Fast layer activation + telemetry + unambiguous activeModifierLayer for chord routing.
    let run = ControllerRun()
    run.pad.setBinding(.turboHold, for: .l1)
    run.pad.setBinding(.leftClick, for: .square)
    run.pad.setBinding(.rightClick, for: .square, layer: .chord)
    run.pad.setBinding(.middleClick, for: .square, layer: .fastChord)
    run.tick()
    run.events.removeAll()
    run.tick([.l1])
    expect(run.pad.telemetry.activeModifierLayer == .fastChord && run.pad.telemetry.sniperMultiplier > 1.8 &&
           run.pad.config.hasTrigger(for: .fastChord) && run.pad.config.triggers(for: .fastChord) == [.l1],
           "Holding arbitrary .turboHold key sets telemetry.activeModifierLayer = .fastChord and turbo speedMult")
    run.tick([.l1, .square])
    expect(run.types == [.otherMouseDown], "Holding Fast trigger + Square fires fastChord binding, not primary or slowChord")
    run.tick()
    expect(run.types == [.otherMouseDown, .otherMouseUp], "Fast chord mouse binding releases cleanly")

    run.events.removeAll()
    run.pad.setBinding(.sniperHold, for: .r1)
    run.tick([.r1])
    expect(run.pad.telemetry.activeModifierLayer == .chord &&
           abs(run.pad.telemetry.sniperMultiplier - run.pad.config.sniperScale) < 0.001 &&
           Set(run.pad.config.triggers(for: .chord)) == Set([.l2Press, .r1]),
           "Holding arbitrary R1 .sniperHold key sets telemetry.activeModifierLayer = .chord and Gear 1 speedMult")
    run.tick([.r1, .square])
    expect(run.types == [.rightMouseDown], "Holding Slow trigger + Square fires slowChord binding")
    run.tick()
    expect(run.types.last == .rightMouseUp, "Slow chord mouse binding releases cleanly")
}

// Multi-key conflict-free rules, simultaneous Slow + Fast recency order, and self-chord protection.
do {
    let run = ControllerRun()
    run.pad.setBinding(.leftClick, for: .l2Press) // Remove default trigger from L2 so only chosen roles count
    run.pad.setBinding(.sniperHold, for: .r1)
    run.pad.setBinding(.sniperHold, for: .l3)
    run.pad.setBinding(.leftClick, for: .square)
    run.pad.setBinding(.rightClick, for: .square, layer: .chord)

    run.events.removeAll()
    run.tick([.r1, .l3])
    expect(run.events.isEmpty && run.pad.telemetry.activeModifierLayer == .chord,
           "Two simultaneous .sniperHold keys emit zero self-trigger actions and keep Slow active")
    run.tick([.r1, .l3, .square])
    expect(run.types == [.rightMouseDown], "Multi-sniper Slow layer fires chord binding exactly once without self-conflict")
    run.tick([.r1, .l3])
    expect(run.types == [.rightMouseDown, .rightMouseUp], "Chord button releases cleanly while both Slow modifiers stay held")

    run.pad.setBinding(.zoomIn, for: .r1, layer: .chord)
    run.pad.setBinding(.zoomOut, for: .r1, layer: .fastChord)
    expect(run.pad.config.chordBindings[.r1] == nil && run.pad.config.fastChordBindings[.r1] == nil &&
           run.pad.config.chordBinding(for: .r1).isUnbound && run.pad.config.fastChordBinding(for: .r1).isUnbound,
           "Speed-modifier buttons reject .chord and .fastChord writes and expose no chord bindings")

    // Setting a key with existing chords to .turboHold clears both chord maps.
    run.pad.setBinding(.rightClick, for: .circle, layer: .chord)
    run.pad.setBinding(.middleClick, for: .circle, layer: .fastChord)
    expect(run.pad.config.chordBindings[.circle] != nil && run.pad.config.fastChordBindings[.circle] != nil,
           "Precondition: .circle starts with non-empty chord and fastChord bindings")
    run.pad.setBinding(.turboHold, for: .circle)
    expect(run.pad.config.chordBindings[.circle] == nil && run.pad.config.fastChordBindings[.circle] == nil &&
           run.pad.config.chordBinding(for: .circle).isUnbound && run.pad.config.fastChordBinding(for: .circle).isUnbound,
           "Setting primary binding to .turboHold clears any self-chord in both slow and fast maps")

    // Simultaneous Slow + Fast recency arbitration on clean coordinator.
    let duel = ControllerRun()
    duel.pad.setBinding(.leftClick, for: .l2Press)
    duel.pad.setBinding(.sniperHold, for: .r1)
    duel.pad.setBinding(.turboHold, for: .l1)
    duel.pad.setBinding(.leftClick, for: .square)
    duel.pad.setBinding(.rightClick, for: .square, layer: .chord)
    duel.pad.setBinding(.middleClick, for: .square, layer: .fastChord)

    duel.tick([.l1])
    expect(duel.pad.telemetry.activeModifierLayer == .fastChord &&
           abs(duel.pad.telemetry.sniperMultiplier - duel.pad.config.turboScale) < 0.001,
           "Gear 2 alone activates .fastChord with turboScale speedMult")
    duel.tick([.l1, .r1])
    expect(duel.pad.telemetry.activeModifierLayer == .chord &&
           abs(duel.pad.telemetry.sniperMultiplier - duel.pad.config.sniperScale) < 0.001,
           "Holding Gear 2 then pressing Gear 1 switches winner to Gear 1 (.chord, sniperScale speedMult)")
    duel.events.removeAll()
    duel.tick([.l1, .r1, .square])
    expect(duel.types == [.rightMouseDown], "While Slow wins simultaneous hold, Square fires slowChord binding")
    duel.tick()

    duel.tick([.l1])
    expect(duel.pad.telemetry.activeModifierLayer == .fastChord, "Releasing Slow while Fast still held returns to .fastChord")
    duel.tick([.l1, .r1]) // hold Fast, add Slow -> Slow, then switch to Slow-only then press Fast
    duel.tick([.r1]) // Slow only
    expect(duel.pad.telemetry.activeModifierLayer == .chord, "Holding Slow alone after conflict resolves to .chord")
    duel.tick([.r1, .l1]) // Holding Gear 1 then pressing Gear 2 -> Gear 2 wins
    expect(duel.pad.telemetry.activeModifierLayer == .fastChord &&
           abs(duel.pad.telemetry.sniperMultiplier - duel.pad.config.turboScale) < 0.001,
           "Holding Gear 1 then pressing Gear 2 switches winner to Gear 2 (.fastChord)")
    duel.events.removeAll()
    duel.tick([.r1, .l1, .square])
    expect(duel.types == [.otherMouseDown], "While Gear 2 wins simultaneous hold, Square fires fastChord binding")

    duel.tick()
    duel.tick([.r1, .l1]) // Same-frame press of both -> tie-break .chord
    expect(duel.pad.telemetry.activeModifierLayer == .chord &&
           abs(duel.pad.telemetry.sniperMultiplier - duel.pad.config.sniperScale) < 0.001,
           "Same-frame simultaneous Gear 1 + Gear 2 press tie-breaks to .chord (Gear 1)")

    // Analog trigger Gear 1 + digital shoulder Gear 2: digital engage order arbitrates chord layer.
    let trig = ControllerRun()
    trig.tick(l2: 1.0)
    expect(trig.pad.telemetry.activeModifierLayer == .chord, "Default L2 digital pull (> 0.45) activates Gear 1 chord layer")
    trig.tick([.l1], l2: 1.0)
    expect(trig.pad.telemetry.activeModifierLayer == .fastChord, "Pressing .turboHold key while L2 fully pulled switches to Gear 2 layer")
    trig.tick([], l2: 1.0)
    expect(trig.pad.telemetry.activeModifierLayer == .chord, "Releasing Gear 2 key falls back to still-held L2 Gear 1 layer")
    trig.pad.config.interceptEnabled = false
    trig.tick([.l1], l2: 0)
    expect(trig.pad.telemetry.activeModifierLayer == .fastChord && trig.pad.telemetry.sniperMultiplier == 1.0,
           "While paused, telemetry still reflects held speed modifier layer for UI hold-to-open while keeping speedMult neutral")
    trig.pad.config.interceptEnabled = true
    trig.tick()

    // resetDefaultBindings covers fastChordBindings.
    var cfg = trig.pad.config
    cfg.fastChordBindings[.square] = .zoomIn
    trig.pad.config = cfg
    trig.pad.resetDefaultBindings()
    expect(trig.pad.config.fastChordBindings.isEmpty && trig.pad.config.fastChordBinding(for: .square).isUnbound,
           "resetDefaultBindings resets fastChordBindings back to empty defaults")
}

// turboScale & fastChordBindings Codable persistence, clamping, backward compatibility, and trigger queries.
do {
    var cfg = RestpadConfig()
    cfg.turboScale = 2.35
    cfg.fastChordBindings = [.square: .zoomIn, .l3: .holdModifier(.command)]
    try cfg.save(to: tmpFile)
    let loaded = RestpadConfig.load(from: tmpFile)
    expect(loaded == cfg && loaded.turboScale == 2.35 &&
           loaded.fastChordBinding(for: .square) == .zoomIn &&
           loaded.binding(for: .l3, layer: .fastChord) == .holdModifier(.command) &&
           loaded.binding(for: .l3, layer: .primary) == cfg.binding(for: .l3),
           "turboScale and fastChordBindings persist losslessly through save/load with layer routing")

    try Data(#"{"cursorSpeed":0.9,"chordBindings":["square",{"rightClick":{}}]}"#.utf8).write(to: tmpFile)
    let legacy = RestpadConfig.load(from: tmpFile)
    try legacy.save(to: tmpFile)
    let savedJSON = try JSONSerialization.jsonObject(with: Data(contentsOf: tmpFile)) as? [String: Any]
    expect(legacy.turboScale == 3.80 && legacy.sniperScale == 2.20 && legacy.fastChordBindings.isEmpty &&
           legacy.chordBinding(for: .square) == .rightClick &&
           legacy.binding(for: .square, layer: .fastChord).isUnbound &&
           savedJSON?["chordBindings"] != nil && savedJSON?["slowChordBindings"] == nil && savedJSON?["fastChordBindings"] != nil,
           "Existing config.json without turboScale/fastChordBindings loads current defaults while keeping chordBindings JSON key")

    // Legacy config.json with explicit sniperScale/turboScale (e.g. 0.28 / 1.85) preserves user gains within new wider range.
    let userLegacy = try JSONDecoder().decode(RestpadConfig.self, from: Data(#"{"sniperScale":0.28,"turboScale":1.85,"bindings":["l1",{"holdModifier":{"_0":"shift"}}]}"#.utf8))
    expect(userLegacy.sniperScale == 0.28 && userLegacy.turboScale == 1.85 &&
           userLegacy.binding(for: .l1) == .holdModifier(.shift) && userLegacy.matchingSpeedPreset == .balancedSplit,
           "Existing user gains (0.28 / 1.85) and custom bindings load without data loss or forced preset overwrite")

    let high = try JSONDecoder().decode(RestpadConfig.self, from: Data(#"{"sniperScale":9.0,"turboScale":9.0}"#.utf8))
    let low = try JSONDecoder().decode(RestpadConfig.self, from: Data(#"{"sniperScale":0.05,"turboScale":0.1}"#.utf8))
    expect(high.sniperScale == 4.50 && low.sniperScale == 0.15 && high.turboScale == 4.50 && low.turboScale == 0.15 &&
           CalibrationSliderID.sniperScale.range == 0.15...4.50 && CalibrationSliderID.turboScale.range == 0.15...4.50 &&
           CalibrationSliderID.cursorSpeed.range == 0.15...1.50 && CalibrationSliderID.scrollSpeed.range == 0.15...1.50,
           "Decoded sniperScale and turboScale both clamp to unlocked 0.15...4.50 range and keep 0.01 step")
    var stepped = RestpadConfig(sniperScale: 2.20, turboScale: 1.85)
    stepped.stepSlider(.turboScale, by: 5)
    expect(abs(stepped.turboScale - 1.90) < 0.0001, "stepSlider(.turboScale) steps by 0.01 precision")
    stepped.stepSlider(.turboScale, by: -500)
    expect(stepped.turboScale == 0.15, "stepSlider(.turboScale) clamps at 0.15 lower bound")
    stepped.stepSlider(.turboScale, by: 1000)
    expect(stepped.turboScale == 4.50, "stepSlider(.turboScale) clamps at 4.50 upper bound")
    stepped.stepSlider(.sniperScale, by: -500)
    expect(stepped.sniperScale == 0.15, "stepSlider(.sniperScale) crosses 1.0x and clamps at 0.15 lower bound")
    stepped.stepSlider(.sniperScale, by: 1000)
    expect(stepped.sniperScale == 4.50, "stepSlider(.sniperScale) crosses 1.0x and clamps at 4.50 upper bound")

    // JSON case names (sniperHold / turboHold) and CodingKeys stay stable across encode/decode round-trip.
    let roundTrip = try JSONDecoder().decode(RestpadConfig.self, from: JSONEncoder().encode(cfg))
    expect(roundTrip == cfg && roundTrip.binding(for: .l2Press) == .sniperHold && roundTrip.binding(for: .l1) == .turboHold,
           "Config with default Gear 1 / Gear 2 bindings round-trips losslessly through Codable")

    var triggerCfg = RestpadConfig()
    expect(triggerCfg.hasTrigger(for: .chord) && triggerCfg.triggers(for: .chord).contains(.l2Press) &&
           triggerCfg.hasTrigger(for: .fastChord) && triggerCfg.triggers(for: .fastChord).contains(.l1) &&
           triggerCfg.triggers(for: .primary).isEmpty,
           "triggers(for:)/hasTrigger(for:) report default Gear 1 (.l2Press) and Gear 2 (.l1) triggers")
    triggerCfg.bindings[.l1] = .holdModifier(.shift)
    expect(!triggerCfg.hasTrigger(for: .fastChord) && triggerCfg.hasTrigger(for: .chord),
           "Rebinding default L1 away from .turboHold removes the default Gear 2 trigger")
    triggerCfg.bindings[.touchpadLeft] = .sniperHold
    expect(!triggerCfg.triggers(for: .chord).contains(.touchpadLeft), "Inactive split-touchpad key excluded from triggers(for:)")
    triggerCfg.touchpadSplitClickEnabled = true
    expect(triggerCfg.triggers(for: .chord).contains(.touchpadLeft), "Active split-touchpad key included in triggers(for:)")
}

// 1. ScrollStickGearMode defaults, ⌘Space default chord binding, Codable round-trip, and legacy JSON migration.
do {
    let defaults = RestpadConfig()
    let expectedCmdSpace = ButtonBinding.keyShortcut(KeyShortcut(keyCode: 0x31, modifiersRaw: CGEventFlags.maskCommand.rawValue))
    expect(defaults.chordScrollStickMode == .pinchZoom &&
           defaults.fastChordScrollStickMode == .variableScroll &&
           defaults.scrollStickMode(for: .chord) == .pinchZoom &&
           defaults.scrollStickMode(for: .fastChord) == .variableScroll &&
           defaults.scrollStickMode(for: .primary) == .variableScroll &&
           defaults.scrollStickMode(for: nil) == .variableScroll,
           "Default scroll-stick gear modes route Gear 1 to .pinchZoom and Gear 2/primary to .variableScroll")
    expect(RestpadConfig.defaultChordBindings[.touchpadPress] == expectedCmdSpace &&
           defaults.chordBinding(for: .touchpadPress) == expectedCmdSpace &&
           expectedCmdSpace.shortTitle == "⌘Space",
           "Default L2 + Touchpad chord binding is ⌘Space")
    expect(ScrollStickGearMode.pinchZoom.shortTitle == "无极缩放" &&
           ScrollStickGearMode.variableScroll.shortTitle == "变速滚屏" &&
           ScrollStickGearMode.commandWheel.shortTitle == "⌘滚轮" &&
           ScrollStickGearMode.pinchZoom.compactPillTitle == "缩放" &&
           ScrollStickGearMode.variableScroll.compactPillTitle == "滚屏" &&
           ScrollStickGearMode.commandWheel.compactPillTitle == "⌘滚轮",
           "ScrollStickGearMode display titles match UI copy")

    var custom = RestpadConfig()
    custom.chordScrollStickMode = .commandWheel
    custom.fastChordScrollStickMode = .pinchZoom
    try custom.save(to: tmpFile)
    let reloaded = RestpadConfig.load(from: tmpFile)
    expect(reloaded == custom &&
           reloaded.chordScrollStickMode == .commandWheel &&
           reloaded.fastChordScrollStickMode == .pinchZoom,
           "Custom ScrollStickGearMode settings survive Codable save/load round-trip")

    try Data(#"{"cursorSpeed":0.6}"#.utf8).write(to: tmpFile)
    let legacy = RestpadConfig.load(from: tmpFile)
    expect(legacy.chordScrollStickMode == .pinchZoom && legacy.fastChordScrollStickMode == .variableScroll,
           "Legacy config.json without scrollStickMode keys defaults chordScrollStickMode to .pinchZoom")
} catch {
    expect(false, "ScrollStickGearMode persistence test threw: \(error)")
}

// 2. L2 + right stick .pinchZoom: sign-monotonic sweep across 0, invertScroll independence, release/center closure, and swapSticks routing.
do {
    func magnifyEvents(from raw: [CGEvent]) -> [NSEvent] {
        raw.compactMap { NSEvent(cgEvent: $0) }.filter { $0.type == .magnify }
    }

    let run = ControllerRun()
    run.pad.config.invertScroll = true // Pinch zoom must stay +Y zoom in / -Y zoom out regardless of invertScroll!
    run.tick(l2: 1.0, ry: 0.85)
    run.tick(l2: 1.0, ry: 0.85)
    let upEvents = magnifyEvents(from: run.events)
    expect(upEvents.map(\.phase) == [.began, .changed, .changed] &&
           upEvents[1].magnification > 0 && upEvents[2].magnification > 0,
           "L2 + ry=+0.85 emits .began -> .changed(>0) even when invertScroll=true (got \(upEvents.map { ($0.phase, $0.magnification) }))")

    // Sweep directly from +0.85 to -0.85 without centering: must strictly close positive session before opening negative session.
    run.events.removeAll()
    run.tick(l2: 1.0, ry: -0.85)
    let flipEvents = magnifyEvents(from: run.events)
    expect(flipEvents.map(\.phase) == [.ended, .began, .changed] &&
           flipEvents[0].magnification == 0 && flipEvents[1].magnification == 0 && flipEvents[2].magnification < 0,
           "Direct sweep from +Y to -Y closes prior gesture (.ended) before opening negative (.began -> .changed(<0))")

    // Centering stick while L2 stays held emits .ended.
    run.events.removeAll()
    run.tick(l2: 1.0, ry: 0.0)
    expect(magnifyEvents(from: run.events).map(\.phase) == [.ended],
           "Centering scroll stick closes stick pinch-zoom gesture with .ended")

    // Releasing L2 while stick is still tilted emits .ended immediately.
    run.events.removeAll()
    run.tick(l2: 1.0, ry: 0.85)
    run.events.removeAll()
    run.tick(l2: 0.0, ry: 0.85)
    expect(magnifyEvents(from: run.events).map(\.phase) == [.ended],
           "Releasing L2 while right stick is tilted closes stick pinch-zoom with .ended")

    // With swapSticks=true, L2 + left stick Y drives pinchZoom while right stick moves cursor.
    let swapRun = ControllerRun()
    swapRun.pad.config.swapSticks = true
    swapRun.tick(l2: 1.0, y: 0.85, rx: 0.85)
    let swapMag = magnifyEvents(from: swapRun.events)
    let swapMoves = swapRun.events.filter { $0.type == .mouseMoved }
    expect(swapMag.map(\.phase) == [.began, .changed] && swapMag[1].magnification > 0 && !swapMoves.isEmpty,
           "With swapSticks=true, L2 + left stick Y zooms in while right stick moves cursor")
    swapRun.events.removeAll()
    swapRun.tick(l2: 1.0, y: 0.0, rx: 0.0)
    expect(magnifyEvents(from: swapRun.events).map(\.phase) == [.ended],
           "Centering swapped left stick closes stick pinch-zoom cleanly")
}

// 3. .commandWheel mode: L2 + ry emits ⌘+scrollWheel (+Y > 0, -Y < 0) without leaking .maskCommand onto subsequent clicks.
do {
    let run = ControllerRun()
    run.pad.config.chordScrollStickMode = .commandWheel
    run.pad.config.invertScroll = true // Independent of invertScroll

    for _ in 0..<4 { run.tick(l2: 1.0, ry: 0.85) }
    let upWheels = run.events.filter { $0.type == .scrollWheel }
    expect(!upWheels.isEmpty &&
           upWheels.allSatisfy {
               $0.getIntegerValueField(.scrollWheelEventPointDeltaAxis1) > 0 &&
               $0.getIntegerValueField(.scrollWheelEventPointDeltaAxis2) == 0 &&
               $0.flags.contains(.maskCommand)
           },
           "L2 + ry=+0.85 in .commandWheel emits vertical axis1 > 0 with .maskCommand")

    run.events.removeAll()
    for _ in 0..<4 { run.tick(l2: 1.0, ry: -0.85) }
    let downWheels = run.events.filter { $0.type == .scrollWheel }
    expect(!downWheels.isEmpty &&
           downWheels.allSatisfy {
               $0.getIntegerValueField(.scrollWheelEventPointDeltaAxis1) < 0 &&
               $0.getIntegerValueField(.scrollWheelEventPointDeltaAxis2) == 0 &&
               $0.flags.contains(.maskCommand)
           },
           "L2 + ry=-0.85 in .commandWheel emits vertical axis1 < 0 with .maskCommand")

    // Release L2 & stick, then perform a regular click -> must carry ZERO .maskCommand leakage.
    run.events.removeAll()
    run.tick(l2: 0.0, ry: 0.0)
    run.tick([.r2Press])
    run.tick()
    expect(run.types == [.leftMouseDown, .leftMouseUp] &&
           run.events.allSatisfy { !$0.flags.contains(.maskCommand) },
           "Releasing .commandWheel never leaks .maskCommand onto subsequent clicks")
}

// 4. CockpitKeyboard dual-layer system shortcut capture: ⌘Space swallowing, synthesized rejection, flagsChanged pass-through, and balanced push/pop hooks.
do {
    _ = NSApplication.shared
    let win = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 120), styleMask: .borderless, backing: .buffered, defer: false)
    var pushCount = 0
    var popCount = 0
    var poppedTokens: [UnsafeMutableRawPointer] = []
    var eligible = true
    var nextTokenRaw = 0x1000

    autoreleasepool {
        let keyboard = CockpitKeyboard(frame: .zero)
        win.contentView?.addSubview(keyboard)
        keyboard.setSystemCaptureHooksForTesting(
            isEligible: { eligible },
            push: {
                pushCount += 1
                nextTokenRaw += 0x10
                return UnsafeMutableRawPointer(bitPattern: nextTokenRaw)
            },
            pop: { token in
                popCount += 1
                poppedTokens.append(token)
            },
            installEventTap: false
        )

        var actions: [CockpitKeyboard.Action] = []
        keyboard.onAction = { action in
            actions.append(action)
            if case .dismissRecorder = action {
                keyboard.recordingInput = nil
            }
            return true
        }

        expect(!keyboard.isCapturingSystemShortcuts && pushCount == 0 && popCount == 0,
               "System shortcut capture stays inactive until recording begins")

        keyboard.recordingInput = .touchpadPress
        expect(keyboard.isCapturingSystemShortcuts && pushCount == 1 && popCount == 0,
               "Entering recording mode while window is eligible pushes symbolic hotkey suspension once")

        // Record ⌘Space through handleCGEvent: keyDown records & swallows, matching keyUp swallows.
        let cmdSpaceDown = CGEvent(keyboardEventSource: nil, virtualKey: 0x31, keyDown: true)!
        cmdSpaceDown.flags = .maskCommand
        let swallowedDown = keyboard.handleCGEvent(type: .keyDown, cgEvent: cmdSpaceDown)
        let cmdSpaceUp = CGEvent(keyboardEventSource: nil, virtualKey: 0x31, keyDown: false)!
        cmdSpaceUp.flags = .maskCommand
        let swallowedUp = keyboard.handleCGEvent(type: .keyUp, cgEvent: cmdSpaceUp)
        expect(swallowedDown && swallowedUp &&
               actions == [.record(.touchpadPress, .keyShortcut(KeyShortcut(keyCode: 0x31, modifiersRaw: CGEventFlags.maskCommand.rawValue)))],
               "handleCGEvent records ⌘Space and swallows both keyDown and matching keyUp (got \(actions))")

        // Controller-synthesized CGEvent is swallowed on keyDown/keyUp and never overwrites bindings.
        actions.removeAll()
        let synthDown = CGEvent(keyboardEventSource: nil, virtualKey: 0x33, keyDown: true)!
        synthDown.setIntegerValueField(.eventSourceUserData, value: DesktopEventSynthesizer.synthesizedEventTag)
        let synthSwallowed = keyboard.handleCGEvent(type: .keyDown, cgEvent: synthDown)
        expect(synthSwallowed && actions.isEmpty,
               "handleCGEvent swallows synthesizedEventTag keystrokes without recording them")

        // .flagsChanged passes through (returns false) while still feeding modifier double-tap detection.
        func makeFlagsCGEvent(keyCode: CGKeyCode, flags: CGEventFlags, nanos: UInt64) -> CGEvent {
            let ev = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: !flags.isEmpty)!
            ev.type = .flagsChanged
            ev.flags = flags
            ev.timestamp = nanos
            return ev
        }
        let baseNanos: UInt64 = 10_000_000_000
        let f1 = keyboard.handleCGEvent(type: .flagsChanged, cgEvent: makeFlagsCGEvent(keyCode: 0x37, flags: .maskCommand, nanos: baseNanos))
        let f2 = keyboard.handleCGEvent(type: .flagsChanged, cgEvent: makeFlagsCGEvent(keyCode: 0x37, flags: [], nanos: baseNanos + 50_000_000))
        let f3 = keyboard.handleCGEvent(type: .flagsChanged, cgEvent: makeFlagsCGEvent(keyCode: 0x37, flags: .maskCommand, nanos: baseNanos + 140_000_000))
        let f4 = keyboard.handleCGEvent(type: .flagsChanged, cgEvent: makeFlagsCGEvent(keyCode: 0x37, flags: [], nanos: baseNanos + 190_000_000))
        expect(!f1 && !f2 && !f3 && !f4 && actions == [.record(.touchpadPress, .doubleTapModifier(.command))],
               "handleCGEvent always passes .flagsChanged through while recording modifier double-tap (got \(actions))")

        // Stopping recording pops symbolic hotkey suspension cleanly.
        keyboard.recordingInput = nil
        expect(!keyboard.isCapturingSystemShortcuts && pushCount == 1 && popCount == 1,
               "Clearing recordingInput immediately pops symbolic hotkey suspension")

        // Window resigning key pops suspension and dismisses recorder cleanly.
        keyboard.recordingInput = .cross
        expect(keyboard.isCapturingSystemShortcuts && pushCount == 2 && popCount == 1,
               "Re-entering recording pushes a fresh symbolic hotkey token")
        eligible = false
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: win)
        expect(!keyboard.isCapturingSystemShortcuts && keyboard.recordingInput == nil && popCount == 2,
               "Window resigning key immediately pops suspension and dismisses recorder")

        // App resigning active pops suspension, and becoming active while recording re-engages it.
        eligible = true
        keyboard.recordingInput = .square
        expect(keyboard.isCapturingSystemShortcuts && pushCount == 3 && popCount == 2,
               "Recording while eligible pushes token #3")
        eligible = false
        NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: nil)
        expect(!keyboard.isCapturingSystemShortcuts && popCount == 3,
               "App resigning active immediately pops token #3")
        eligible = true
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        expect(keyboard.isCapturingSystemShortcuts && pushCount == 4 && popCount == 3,
               "App becoming active while still recording re-pushes token #4")

        // Removing from superview / deinit pops any active token cleanly.
        keyboard.removeFromSuperview()
        expect(!keyboard.isCapturingSystemShortcuts && pushCount == 4 && popCount == 4 && poppedTokens.count == 4,
               "Removing CockpitKeyboard balances every push with its matching pop (push=\(pushCount), pop=\(popCount))")
    }
    expect(pushCount == popCount, "All symbolic hotkey push/pop calls remain strictly balanced after deinit")
}

// 5. BluetoothCoordinator MAC address masking (never leak full hardware MAC into detailText).
do {
    expect(BluetoothCoordinator.maskedAddress("12-34-56-78-9a-bc") == "…9A:BC" &&
           BluetoothCoordinator.maskedAddress("AA:BB:CC:DD:EE:FF") == "…EE:FF" &&
           BluetoothCoordinator.maskedAddress("ab") == "…AB" &&
           BluetoothCoordinator.maskedAddress("---") == nil &&
           BluetoothCoordinator.maskedAddress(nil) == nil,
           "BluetoothCoordinator.maskedAddress formats last 4 hex digits as …XX:YY and handles edge inputs")

    let rawMAC = "12-34-56-78-9a-bc"
    let bt = BluetoothCoordinator(demoStatus: BluetoothStatusSnapshot(
        bluetoothPoweredOn: true,
        pairedControllerName: "DualSense Wireless Controller",
        pairedControllerAddress: rawMAC
    ))
    bt.refreshPairedDevices(isUSBConnected: true, isBTConnected: false)
    expect(bt.status.phase == .usbPluggedKnownPaired &&
           bt.status.detailText.contains("…9A:BC") &&
           !bt.status.detailText.contains(rawMAC) &&
           !bt.status.detailText.contains("12-34"),
           "usbPluggedKnownPaired detailText masks hardware MAC address cleanly (got \(bt.status.detailText))")
}

// 6. DualSenseLineArt.png touchpad channel pixel cleanliness & proud crown occlusion check.
do {
    let artURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent("Resources/DualSenseLineArt.png")
    let artData = try? Data(contentsOf: artURL)
    let rep = artData.flatMap { NSBitmapImageRep(data: $0) }
    expect(rep != nil && rep?.pixelsWide == 1846 && rep?.pixelsHigh == 1266,
           "Resources/DualSenseLineArt.png must be present at @2x 1846x1266")
    if let rep {
        func rgb(canonicalX: Double, canonicalY: Double) -> (r: Int, g: Int, b: Int) {
            let px = Int((canonicalX * 2.0).rounded())
            let py = Int((canonicalY * 2.0).rounded())
            guard let c = rep.colorAt(x: px, y: py)?.usingColorSpace(.deviceRGB) else {
                return (0, 0, 0)
            }
            return (Int((c.redComponent * 255).rounded()),
                    Int((c.greenComponent * 255).rounded()),
                    Int((c.blueComponent * 255).rounded()))
        }

        // Midpoints of the breathing channel between tpOuter and right seam (plus mirrored left side) must be pure white.
        let rightChannelMidpoints: [(Double, Double)] = [
            (636.9, 55.0),
            (637.9, 72.0),
            (630.5, 110.0),
            (621.4, 155.0),
        ]
        for (cx, cy) in rightChannelMidpoints {
            let rPx = rgb(canonicalX: cx, canonicalY: cy)
            let lPx = rgb(canonicalX: 923.0 - cx, canonicalY: cy)
            expect(rPx.r >= 252 && rPx.g >= 252 && rPx.b >= 252,
                   "Touchpad right channel midpoint (\(cx), \(cy)) must be pure white without crossing strokes (got \(rPx))")
            expect(lPx.r >= 252 && lPx.g >= 252 && lPx.b >= 252,
                   "Touchpad left channel midpoint (\(923.0 - cx), \(cy)) must be pure white without crossing strokes (got \(lPx))")
        }

        // Proud touchpad top crown has crisp ink at (461.5, 35.5), while tucked bodyPath bridge at (461.5, 46.0) is occluded pure white.
        let crown = rgb(canonicalX: 461.5, canonicalY: 35.5)
        let tuckedBridge = rgb(canonicalX: 461.5, canonicalY: 46.0)
        expect(crown.r < 200 && crown.g < 210 && crown.b < 220,
               "Touchpad top crown (461.5, 35.5) must carry primary stroke ink (got \(crown))")
        expect(tuckedBridge.r >= 252 && tuckedBridge.g >= 252 && tuckedBridge.b >= 252,
               "Tucked body bridge inside touchpad (461.5, 46.0) must be cleanly occluded to pure white (got \(tuckedBridge))")
    }
}

// 7. StageThemeCatalog contract: 15 built-in presets across 2 categories, RestpadConfig round-trip, safety clamping & custom SVG loading.
do {
    expect(StageThemeCatalog.builtInThemes.map(\.id) == [
        "constructRipple", "floatingSketch", "vernier", "causticPrism",
        "magneticField", "celestialAstrolabe", "aeroContours", "lissajousHarmonic",
        "sunsetHorizon", "ballisticReticle", "spiritHorizon", "arcaneAstrolabe",
        "trilaneManifold", "hexFrontier", "wildernessIsolines",
    ],
           "StageThemeCatalog must expose all 15 built-in minimalist presets in order with constructRipple as default")
    let spatialCount = StageThemePreset.allCases.filter { $0.category == .spatialPhysics }.count
    let realmCount = StageThemePreset.allCases.filter { $0.category == .gameRealms }.count
    expect(spatialCount == 8 && realmCount == 7,
           "StageThemePreset must partition into 8 spatialPhysics and 7 gameRealms presets (got \(spatialCount)/\(realmCount))")
    expect(StageThemeCatalog.resolve(id: "pure", in: StageThemeCatalog.builtInThemes).preset == .constructRipple,
           "Legacy pure theme ID must map seamlessly to default constructRipple")
    expect(StageThemeCatalog.resolve(id: "stillLife", in: StageThemeCatalog.builtInThemes).preset == .sunsetHorizon,
           "Legacy stillLife theme ID must map gracefully to sunsetHorizon")

    // RestpadConfig.stageThemeID round-trip & legacy fallback
    var themedCfg = RestpadConfig()
    expect(themedCfg.stageThemeID == StageThemePreset.constructRipple.rawValue,
           "Default RestpadConfig.stageThemeID must be constructRipple")
    themedCfg.stageThemeID = StageThemePreset.vernier.rawValue
    let encodedCfg = try JSONEncoder().encode(themedCfg)
    let decodedCfg = try JSONDecoder().decode(RestpadConfig.self, from: encodedCfg)
    expect(decodedCfg.stageThemeID == StageThemePreset.vernier.rawValue,
           "RestpadConfig.stageThemeID must survive JSON encode/decode round-trip")
    let legacyCfg = try JSONDecoder().decode(RestpadConfig.self, from: Data("{\"cursorSpeed\":0.5}".utf8))
    expect(legacyCfg.stageThemeID == StageThemePreset.constructRipple.rawValue,
           "Legacy config without stageThemeID must default cleanly to constructRipple")

    // Gallery lightness & saturation clamping on hostile dark / neon hex values
    let clampedDark = StageRGBColor.parseClampedCanvasHex("#050814", fallback: .defaultCanvasCenter)
    let clampedNeon = StageRGBColor.parseClampedCanvasHex("#FF00FF", fallback: .defaultCanvasCenter)
    expect(clampedDark.hsb.b >= 0.939 && clampedDark.hsb.s <= 0.081,
           "Dark canvas hex must clamp to brightness>=0.94 & saturation<=0.08 (got \(clampedDark.hsb))")
    expect(clampedNeon.hsb.b >= 0.939 && clampedNeon.hsb.s <= 0.081,
           "Neon canvas hex must clamp to brightness>=0.94 & saturation<=0.08 (got \(clampedNeon.hsb))")

    // Isolated RESTPAD_THEMES_PATH loading, opacity clamping, NSImage SVG render & malformed theme skip
    let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("restpad-themes-test-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempRoot) }
    try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)

    let resolvedEnvDir = StageThemeCatalog.resolveThemesDirectoryURL(environment: ["RESTPAD_THEMES_PATH": tempRoot.path])
    expect(resolvedEnvDir.standardizedFileURL == tempRoot.standardizedFileURL,
           "RESTPAD_THEMES_PATH must override default themes directory")

    let validFolder = tempRoot.appendingPathComponent("zen-arcs", isDirectory: true)
    try FileManager.default.createDirectory(at: validFolder, withIntermediateDirectories: true)
    let validManifest = """
    {
      "name": "禅意弧线",
      "canvasCenter": "#000000",
      "canvasEdge": "#00FFAA",
      "backdropOpacity": 0.95,
      "backdropParallax": 5.0,
      "haloOpacity": 0.99,
      "haloParallax": 1.25,
      "tintWithActiveGear": true
    }
    """
    try validManifest.write(to: validFolder.appendingPathComponent("theme.json"), atomically: true, encoding: .utf8)
    let sampleSVG = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 800">
      <circle cx="600" cy="400" r="320" fill="none" stroke="#94A3B8" stroke-width="1" stroke-linecap="round"/>
    </svg>
    """
    let haloURL = validFolder.appendingPathComponent("halo.svg")
    try sampleSVG.write(to: haloURL, atomically: true, encoding: .utf8)

    let badFolder = tempRoot.appendingPathComponent("broken-json", isDirectory: true)
    try FileManager.default.createDirectory(at: badFolder, withIntermediateDirectories: true)
    try "{ not valid json".write(to: badFolder.appendingPathComponent("theme.json"), atomically: true, encoding: .utf8)

    let loaded = StageThemeCatalog.loadThemes(from: tempRoot)
    expect(loaded.count == 16, "Loaded themes must include 15 built-ins + 1 valid custom theme while skipping malformed JSON (got \(loaded.count))")
    let custom = loaded.first { $0.id == "custom:zen-arcs" }
    expect(custom != nil && custom?.title == "禅意弧线" &&
           (custom?.backdropOpacity ?? 1) <= 0.5501 &&
           (custom?.haloOpacity ?? 1) <= 0.5501 &&
           (custom?.backdropParallax ?? 9) <= 2.0001 &&
           (custom?.canvasCenter.hsb.b ?? 0) >= 0.939 &&
           (custom?.canvasEdge.hsb.s ?? 1) <= 0.081 &&
           custom?.haloSVGURL != nil,
           "Custom SVG theme must clamp opacity/parallax/canvas colors and expose halo.svg URL")

    // CockpitPresentation Stage Gallery Strip state transitions & filtering
    let galleryPres = CockpitPresentation(modal: .settings(initialTab: .calibration))
    galleryPres.openGallery()
    expect(galleryPres.modal == nil && galleryPres.galleryExpanded && !galleryPres.feelExpanded && galleryPres.recordingInput == nil,
           "openGallery() must clear Settings modal while keeping galleryExpanded active")
    galleryPres.galleryFilter = .spatialPhysics
    expect(galleryPres.filteredThemes(in: loaded).count == 8, "spatialPhysics filter must return 8 presets")
    galleryPres.galleryFilter = .gameRealms
    expect(galleryPres.filteredThemes(in: loaded).count == 7, "gameRealms filter must return 7 presets")
    galleryPres.galleryFilter = .custom
    expect(galleryPres.filteredThemes(in: loaded).count == 1, "custom filter must return custom SVG themes when present")
    expect(galleryPres.filteredThemes(in: StageThemeCatalog.builtInThemes).count == 15,
           "custom filter falls back gracefully to all themes when no custom folder exists")
    galleryPres.feelExpanded = true
    expect(!galleryPres.galleryExpanded && galleryPres.feelExpanded, "Expanding feel capsule mutually excludes gallery strip")
    galleryPres.openGallery()
    galleryPres.select(.cross)
    expect(!galleryPres.galleryExpanded && galleryPres.recordingInput == .cross, "Clicking a DualSense button closes gallery strip")
    galleryPres.openGallery()
    galleryPres.dismissPopovers()
    expect(!galleryPres.galleryExpanded, "dismissPopovers() closes gallery strip cleanly")

    if let svgURL = custom?.haloSVGURL {
        let img = NSImage(contentsOf: svgURL)
        expect(img != nil && (img?.size.width ?? 0) > 0 && (img?.size.height ?? 0) > 0,
               "macOS NSImage must natively load and size custom W3C .svg files")
    }

    let spec = StageThemeCatalog.agentPromptSpec(themesDirectory: tempRoot)
    expect(spec.contains("1200") && spec.contains("800") &&
           spec.contains("theme.json") && spec.contains("backdrop.svg") && spec.contains("halo.svg"),
           "agentPromptSpec must specify 1200x800 canvas, theme.json, backdrop.svg, and halo.svg")
}

// 3D pinhole projection / inverse unprojection & tilted button hit-testing + tooltip tracking.
do {
    let stageSize = CGSize(width: 488, height: 335)
    let tilts: [CGPoint] = [
        CGPoint(x: -0.85, y: -0.65),
        CGPoint(x:  0.55, y: -0.65),
        CGPoint(x:  0.82, y:  0.58),
        CGPoint(x: -0.70, y:  0.48),
    ]
    let sampleOffsets: [CGPoint] = [
        CGPoint(x: -210, y: -145),
        CGPoint(x:  195, y: -135),
        CGPoint(x:  205, y:  142),
        CGPoint(x: -185, y:  130),
        CGPoint(x:    0, y:  -90),
    ]
    for tilt in tilts {
        var maxErr: CGFloat = 0
        for pt in sampleOffsets {
            let projected = DualSenseLayoutMap.projectStagePoint(pt, z: 0, parallax: tilt, enabled: true)
            let recovered = DualSenseLayoutMap.unprojectStagePoint(projected, parallax: tilt, enabled: true)
            maxErr = max(maxErr, hypot(recovered.x - pt.x, recovered.y - pt.y))
        }
        expect(maxErr < 1e-6, "projectStagePoint/unprojectStagePoint must invert within <1e-6pt for tilt \(tilt) (got \(maxErr))")
    }

    // Under upper-right tilt (0.55, -0.65), tilted R2 moves down onto flat R1's old space and flat hitTest mis-identifies it,
    // while hitTestProjected must hit the exact visible button for every active DualSense control (both unified & split touchpad).
    let upperRightTilt = CGPoint(x: 0.55, y: -0.65)
    let r2Anchor = DualSenseLayoutMap.anchor(for: .r2Press)
    let r2Offset = CGPoint(
        x: (CGFloat(r2Anchor.u) - 0.5) * stageSize.width,
        y: (CGFloat(r2Anchor.v) - 0.5) * stageSize.height
    )
    let r2Projected = DualSenseLayoutMap.projectStagePoint(r2Offset, z: 0, parallax: upperRightTilt, enabled: true)
    let r2ScreenPt = CGPoint(x: stageSize.width * 0.5 + r2Projected.x, y: stageSize.height * 0.5 + r2Projected.y)
    let flatMisHit = DualSenseLayoutMap.hitTest(u: Double(r2ScreenPt.x / stageSize.width), v: Double(r2ScreenPt.y / stageSize.height))
    expect(flatMisHit != .r2Press, "Unprojected flat hitTest must fail on tilted R2 screen coordinates (got \(String(describing: flatMisHit)))")

    for split in [false, true] {
        for tilt in tilts {
            for input in GamepadInputID.activeCases(splitTouchpad: split) {
                let a = DualSenseLayoutMap.anchor(for: input)
                let local = CGPoint(
                    x: (CGFloat(a.u) - 0.5) * stageSize.width,
                    y: (CGFloat(a.v) - 0.5) * stageSize.height
                )
                let proj = DualSenseLayoutMap.projectStagePoint(local, z: 0, parallax: tilt, enabled: true)
                let screenPt = CGPoint(x: stageSize.width * 0.5 + proj.x, y: stageSize.height * 0.5 + proj.y)
                let hit = DualSenseLayoutMap.hitTestProjected(
                    screenPoint: screenPt,
                    stageSize: stageSize,
                    parallax: tilt,
                    parallaxEnabled: true,
                    splitTouchpad: split
                )
                expect(hit == input, "hitTestProjected must hit \(input.rawValue) at tilted screen pos for tilt \(tilt), split=\(split) (got \(String(describing: hit)))")
            }
        }
    }

    let flatTip = DualSenseLayoutMap.tooltipCenter(for: .r2Press, size: stageSize, parallax: upperRightTilt, parallaxEnabled: false)
    let tiltedTip = DualSenseLayoutMap.tooltipCenter(for: .r2Press, size: stageSize, parallax: upperRightTilt, parallaxEnabled: true)
    expect(hypot(tiltedTip.x - flatTip.x, tiltedTip.y - flatTip.y) > 6.0,
           "tooltipCenter must track the 3D projected button edge when parallax is enabled")

    // Regression guard: hovering D-pad Down must NEVER misfire D-pad Left (44pt bleed offset bug) under flat or tilted stage,
    // and a bleed interaction surface placed BEFORE .position(w/2, h/2) inside .coordinateSpace(name: "DualSenseStage")
    // must report exact frame (-44, -44, w+88, h+88) in DualSenseStage space.
    for tilt in [CGPoint.zero, CGPoint(x: -0.35, y: -0.05)] {
        let downA = DualSenseLayoutMap.anchor(for: .dpadDown)
        let leftA = DualSenseLayoutMap.anchor(for: .dpadLeft)
        let downProj = DualSenseLayoutMap.projectStagePoint(
            CGPoint(x: (CGFloat(downA.u) - 0.5) * stageSize.width, y: (CGFloat(downA.v) - 0.5) * stageSize.height),
            z: 0, parallax: tilt, enabled: tilt != .zero
        )
        let leftProj = DualSenseLayoutMap.projectStagePoint(
            CGPoint(x: (CGFloat(leftA.u) - 0.5) * stageSize.width, y: (CGFloat(leftA.v) - 0.5) * stageSize.height),
            z: 0, parallax: tilt, enabled: tilt != .zero
        )
        let downHit = DualSenseLayoutMap.hitTestProjected(
            screenPoint: CGPoint(x: stageSize.width * 0.5 + downProj.x, y: stageSize.height * 0.5 + downProj.y),
            stageSize: stageSize, parallax: tilt, parallaxEnabled: tilt != .zero
        )
        let leftHit = DualSenseLayoutMap.hitTestProjected(
            screenPoint: CGPoint(x: stageSize.width * 0.5 + leftProj.x, y: stageSize.height * 0.5 + leftProj.y),
            stageSize: stageSize, parallax: tilt, parallaxEnabled: tilt != .zero
        )
        expect(downHit == .dpadDown && leftHit == .dpadLeft,
               "D-pad Down and Left must stay cleanly isolated at tilt \(tilt) (down=\(String(describing: downHit)), left=\(String(describing: leftHit)))")
    }

    final class RectBox { var rect: CGRect = .zero }
    let bleedBox = RectBox()
    let probeView = ZStack {
        Color.clear
            .frame(width: stageSize.width + 88, height: stageSize.height + 88)
            .background(
                GeometryReader { g in
                    let frameInStage = g.frame(in: .named("DualSenseStage"))
                    Color.clear.onAppear { bleedBox.rect = frameInStage }
                }
            )
            .position(x: stageSize.width * 0.5, y: stageSize.height * 0.5)
    }
    .frame(width: stageSize.width, height: stageSize.height)
    .coordinateSpace(name: "DualSenseStage")

    let probeHost = NSHostingView(rootView: probeView)
    probeHost.frame = NSRect(origin: .zero, size: stageSize)
    let probeWin = NSWindow(contentRect: probeHost.frame, styleMask: .borderless, backing: .buffered, defer: false)
    probeWin.contentView = probeHost
    probeWin.layoutIfNeeded()
    probeHost.layoutSubtreeIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    expect(abs(bleedBox.rect.minX - (-44)) < 0.5 && abs(bleedBox.rect.minY - (-44)) < 0.5 &&
           abs(bleedBox.rect.width - (stageSize.width + 88)) < 0.5 && abs(bleedBox.rect.height - (stageSize.height + 88)) < 0.5,
           "Bleed interaction surface before .position() must span (-44, -44, w+88, h+88) in DualSenseStage space (got \(bleedBox.rect))")

    // Exact 3x3 PlanarHomography invariants: H[8]==1, H * H^-1 == I (<1e-12), strict fixed center pivot (<1e-9pt),
    // and exact 1x logical-point parity against Core Animation's CATransform3D projection matrix.
    let center = CGPoint(x: stageSize.width * 0.5, y: stageSize.height * 0.5)
    for tilt in tilts {
        let homo = DualSenseLayoutMap.PlanarHomography(center: center, parallax: tilt, enabled: true)
        expect(abs(homo.matrix[8] - 1.0) < 1e-12, "PlanarHomography must normalize matrix[8] == 1.0")

        var maxProdErr = 0.0
        for row in 0..<3 {
            for col in 0..<3 {
                var sum = 0.0
                for k in 0..<3 {
                    sum += homo.matrix[row * 3 + k] * homo.inverse[k * 3 + col]
                }
                let expected = (row == col) ? 1.0 : 0.0
                maxProdErr = max(maxProdErr, abs(sum - expected))
            }
        }
        expect(maxProdErr < 1e-12, "PlanarHomography H * H^-1 must equal I within <1e-12 for tilt \(tilt) (got \(maxProdErr))")

        let projectedCenter = homo.project(center)
        let pivotDrift = hypot(projectedCenter.x - center.x, projectedCenter.y - center.y)
        expect(pivotDrift < 1e-9, "PlanarHomography must keep stage center strictly fixed across tilts (drift=\(pivotDrift))")

        // Verify 1:1 parity against Core Animation's 1x CATransform3D chain used in StageCamera3D.effectValue(size:).
        let rad = DualSenseLayoutMap.stageMaxTiltDegrees * .pi / 180.0
        let pitch = CATransform3DMakeRotation(-tilt.y * rad, 1, 0, 0)
        let yaw = CATransform3DMakeRotation(tilt.x * rad, 0, 1, 0)
        let rot = CATransform3DConcat(pitch, yaw)
        var persp = CATransform3DIdentity
        persp.m34 = -1.0 / DualSenseLayoutMap.stageFocalLength
        let ca = CATransform3DConcat(
            CATransform3DConcat(
                CATransform3DConcat(CATransform3DMakeTranslation(-center.x, -center.y, 0), rot),
                persp
            ),
            CATransform3DMakeTranslation(center.x, center.y, 0)
        )
        var maxCAErr: CGFloat = 0
        for offset in sampleOffsets {
            let pt = CGPoint(x: center.x + offset.x, y: center.y + offset.y)
            let hp = homo.project(pt)
            let tx = pt.x * ca.m11 + pt.y * ca.m21 + ca.m41
            let ty = pt.x * ca.m12 + pt.y * ca.m22 + ca.m42
            let tw = pt.x * ca.m14 + pt.y * ca.m24 + ca.m44
            let cap = CGPoint(x: tx / tw, y: ty / tw)
            maxCAErr = max(maxCAErr, hypot(hp.x - cap.x, hp.y - cap.y))
        }
        expect(maxCAErr < 1e-9, "PlanarHomography must match 1x CATransform3D projection within <1e-9pt (got \(maxCAErr))")
    }

    // Exact reproduction of the reported 1000x673 (stage 460 x 315.466) left-tilt red-box regression:
    // 2pt inside projected D-pad Left's left edge must hit .dpadLeft; 3pt and 12pt outside to the left must return nil.
    let reportedStage = CGSize(width: 460.0, height: 460.0 / CGFloat(DualSenseLayoutMap.aspectRatio))
    let reportedTilt = CGPoint(x: -0.371, y: -0.198)
    let reportedHomo = DualSenseLayoutMap.PlanarHomography(
        center: CGPoint(x: reportedStage.width * 0.5, y: reportedStage.height * 0.5),
        parallax: reportedTilt,
        enabled: true
    )
    let dpadLeftEdgeLocal = CGPoint(
        x: (116.5 / 923.0) * reportedStage.width,
        y: (193.0 / 633.0) * reportedStage.height
    )
    let dpadLeftEdgeScreen = reportedHomo.project(dpadLeftEdgeLocal)
    let hitInside2pt = DualSenseLayoutMap.hitTestProjected(
        screenPoint: CGPoint(x: dpadLeftEdgeScreen.x + 2.0, y: dpadLeftEdgeScreen.y),
        stageSize: reportedStage, parallax: reportedTilt, parallaxEnabled: true
    )
    let hitOutside3pt = DualSenseLayoutMap.hitTestProjected(
        screenPoint: CGPoint(x: dpadLeftEdgeScreen.x - 3.0, y: dpadLeftEdgeScreen.y),
        stageSize: reportedStage, parallax: reportedTilt, parallaxEnabled: true
    )
    let hitOutside12pt = DualSenseLayoutMap.hitTestProjected(
        screenPoint: CGPoint(x: dpadLeftEdgeScreen.x - 12.0, y: dpadLeftEdgeScreen.y),
        stageSize: reportedStage, parallax: reportedTilt, parallaxEnabled: true
    )
    expect(hitInside2pt == .dpadLeft && hitOutside3pt == nil && hitOutside12pt == nil,
           "Left-tilted D-pad Left must hit 2pt inside edge and return nil 3pt/12pt outside left (got inside=\(String(describing: hitInside2pt)), out3=\(String(describing: hitOutside3pt)), out12=\(String(describing: hitOutside12pt)))")

    // Tightened circular face-button boundary matches the 0.88 hover ring 1:1 (no bloated +48% halo hit).
    let circleA = DualSenseLayoutMap.anchor(for: .circle)
    let circleInside = DualSenseLayoutMap.hitTest(u: circleA.u + circleA.radiusFraction * 0.84, v: circleA.v)
    let circleOutside = DualSenseLayoutMap.hitTest(u: circleA.u + circleA.radiusFraction * 0.92, v: circleA.v)
    expect(circleInside == .circle && circleOutside == nil,
           "Circular face-button hit radius must match 0.88 visual ring (inside=\(String(describing: circleInside)), outside=\(String(describing: circleOutside)))")
}

// 9. Bilingual locale resolution (zh/zh-Hans/zh-Hant/yue -> .zh, all other languages -> .en) & config persistence.
do {
    for zhTag in ["zh", "zh-Hans", "zh-Hans-CN", "zh-Hant", "zh-Hant-TW", "zh-HK", "zh-MO", "zh_TW", "yue", "yue-Hant-HK"] {
        expect(AppLanguage.resolveSystem(preferredLanguages: [zhTag, "en-US"]) == .zh,
               "System primary '\(zhTag)' must resolve to .zh")
    }
    for enTag in ["en", "en-US", "en-GB", "ja-JP", "ko-KR", "fr-FR", "de-DE", "es-ES"] {
        expect(AppLanguage.resolveSystem(preferredLanguages: [enTag, "zh-Hans-CN"]) == .en,
               "System primary '\(enTag)' must resolve to .en even when Chinese is secondary")
    }
    expect(AppLanguage.resolveSystem(preferredLanguages: []) == .en, "Empty preferredLanguages falls back to .en")
    expect(AppLanguage.zhHans.resolved(preferredLanguages: ["en-US"]) == .zh &&
           AppLanguage.en.resolved(preferredLanguages: ["zh-Hans-CN"]) == .en,
           "Explicit language overrides ignore system preferredLanguages")

    let langFile = FileManager.default.temporaryDirectory
        .appendingPathComponent("restpad-lang-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: langFile) }
    var enCfg = RestpadConfig()
    enCfg.language = .en
    do {
        try enCfg.save(to: langFile)
        let loaded = RestpadConfig.load(from: langFile)
        expect(loaded.language == .en, "RestpadConfig persists explicit language selection across save/load")
        try Data(#"{"cursorSpeed":0.5}"#.utf8).write(to: langFile)
        let legacy = RestpadConfig.load(from: langFile)
        expect(legacy.language == .system, "Legacy config without language key defaults cleanly to .system")
    } catch {
        expect(false, "Language config persistence failed: \(error)")
    }

    expect(enCfg.displayTitle(for: .sniperHold, in: .en) == "Gear 1 Boost" &&
           enCfg.gearSliderTitle(for: .fastChord, in: .en) == "Gear 2 · Boost" &&
           StageThemePreset.wildernessIsolines.title(in: .en) == "Outlands" &&
           StageThemePreset.arcaneAstrolabe.title(in: .en) == "Arcana" &&
           GamepadInputID.touchpadLeft.code(in: .en) == "Pad L",
           "English localized labels remain concise and accurate")
    let enSpec = StageThemeCatalog.agentPromptSpec(themesDirectory: URL(fileURLWithPath: "/tmp/themes"), in: .en)
    expect(enSpec.contains("1200") && enSpec.contains("800") && enSpec.contains("theme.json") && enSpec.contains("Stage Skin Spec"),
           "English agentPromptSpec preserves W3C SVG contract fields")
}

// 10. Direct HID DualSense lightbar output packets (USB 0x02 & Bluetooth 0x31 + CRC-32) & background gear color updates.
do {
    // Standard IEEE 802.3 CRC-32 check: seed 0xA2 + payload must match deterministic 32-bit value and mutate on any bit flip.
    let usbReport = DualSenseHIDEngine.buildLightbarOutputReport(transport: "USB", r: 235, g: 136, b: 8)
    expect(usbReport.count == 48 && usbReport[0] == 0x02 && usbReport[2] == 0x04 &&
           usbReport[45] == 235 && usbReport[46] == 136 && usbReport[47] == 8,
           "USB DualSense lightbar output report uses 48-byte 0x02 framing with valid_flag1=0x04 and RGB at 45..47")

    let btReportA = DualSenseHIDEngine.buildLightbarOutputReport(transport: "Bluetooth", r: 128, g: 46, b: 240, btSequence: 5)
    let btReportB = DualSenseHIDEngine.buildLightbarOutputReport(transport: "Bluetooth", r: 128, g: 46, b: 241, btSequence: 5)
    expect(btReportA.count == 78 && btReportA[0] == 0x31 && btReportA[1] == 0x50 && btReportA[2] == 0x10 &&
           btReportA[4] == 0x04 && btReportA[47] == 128 && btReportA[48] == 46 && btReportA[49] == 240,
           "Bluetooth DualSense lightbar output report uses 78-byte 0x31 framing with sequence nibble, 0x10 tag, and RGB at 47..49")
    expect(Array(btReportA[74..<78]) != [0, 0, 0, 0] && Array(btReportA[74..<78]) != Array(btReportB[74..<78]),
           "Bluetooth DualSense output report appends valid little-endian CRC-32 sensitive to payload changes")

    let releaseReport = DualSenseHIDEngine.buildLightbarOutputReport(transport: "USB", r: 0, g: 0, b: 0, releaseLEDs: true, resetLightbarSetup: true)
    expect(releaseReport[2] == 0x08 && releaseReport[39] == 0x02 && releaseReport[42] == 0x02,
           "LED reset/release packet sets DS_OUTPUT_VALID_FLAG1_RELEASE_LEDS (0x08) and lightbar_setup light-out (0x02)")

    // Background-safe lightbar updates across Gear 1 (L2), Gear 2 (L1), and Base without any GCController present.
    let run = ControllerRun()
    var sentPackets: [[UInt8]] = []
    run.pad.hidEngine.onOutputReportSent = { sentPackets.append($0) }
    run.pad.hidEngine.activate(ObjectIdentifier(NSObject()), name: "DualSense Wireless Controller", transport: "Bluetooth")

    // Connect triggers initial LED reset + active base blue (20, 56, 98).
    let initialRGB = sentPackets.last
    expect(initialRGB?.count == 78 && initialRGB?[0] == 0x31 &&
           initialRGB?[47] == 20 && initialRGB?[48] == 56 && initialRGB?[49] == 98,
           "Connecting Bluetooth DualSense emits initial base lightbar color directly via HID")

    // Holding L2 (Gear 1) updates lightbar to Gear-1 amber-gold (235, 136, 8).
    sentPackets.removeAll()
    var gear1HID = DualSenseHIDState()
    gear1HID.connected = true
    gear1HID.transport = "Bluetooth"
    gear1HID.l2 = 1.0
    run.pad.processReport(gear1HID)
    run.pad.processTick(gear1HID)
    expect(sentPackets.count == 1 && sentPackets[0][47] == 235 && sentPackets[0][48] == 136 && sentPackets[0][49] == 8,
           "Pulling L2 in background emits Gear 1 amber-gold lightbar report directly over HID")

    // Holding L1 (Gear 2) updates lightbar to Gear-2 violet (128, 46, 240).
    sentPackets.removeAll()
    var gear2HID = DualSenseHIDState()
    gear2HID.connected = true
    gear2HID.transport = "Bluetooth"
    gear2HID.buttons = [.l1]
    run.pad.processReport(gear2HID)
    run.pad.processTick(gear2HID)
    expect(sentPackets.count == 1 && sentPackets[0][47] == 128 && sentPackets[0][48] == 46 && sentPackets[0][49] == 240,
           "Holding L1 in background emits Gear 2 violet lightbar report directly over HID")

    // Releasing back to idle returns lightbar to base blue (20, 56, 98).
    sentPackets.removeAll()
    var idleHID = DualSenseHIDState()
    idleHID.connected = true
    idleHID.transport = "Bluetooth"
    run.pad.processReport(idleHID)
    run.pad.processTick(idleHID)
    expect(sentPackets.count == 1 && sentPackets[0][47] == 20 && sentPackets[0][48] == 56 && sentPackets[0][49] == 98,
           "Releasing gear triggers restores base blue lightbar report directly over HID")
}

// 11. Zero-config Auto-Yield on Games + per-app pause/allow override & persistence.
do {
    expect(ExternalAppContext.detectIsGame(bundleID: "com.supergiant.hades", infoDictionary: ["LSApplicationCategoryType": "public.app-category.action-games"]),
           "Apple action-games category is detected as a game")
    expect(ExternalAppContext.detectIsGame(bundleID: "com.example.rpg", infoDictionary: ["LSApplicationCategoryType": "public.app-category.games"]),
           "Apple games root category is detected as a game")
    expect(ExternalAppContext.detectIsGame(bundleID: "com.example.port", infoDictionary: ["GCSupportedGameControllers": [["ProfileName": "ExtendedGamepad"]]]),
           "Info.plist GCSupportedGameControllers is detected as a game")
    expect(ExternalAppContext.detectIsGame(bundleID: "com.unknown.indie", bundleURL: URL(fileURLWithPath: "/Applications/Steam/steamapps/common/Hollow Knight/Hollow Knight.app")),
           "Steam steamapps/common bundle path is detected as a game")
    expect(ExternalAppContext.detectIsGame(bundleID: "com.miHoYo.GenshinImpact"),
           "Known game bundle prefix (com.miHoYo.*) is detected as a game")
    expect(!ExternalAppContext.detectIsGame(bundleID: "com.valvesoftware.steam") &&
           !ExternalAppContext.detectIsGame(bundleID: "com.apple.Safari") &&
           !ExternalAppContext.detectIsGame(bundleID: "dev.openadam.restpad"),
           "Steam launcher, Safari, and Restpad itself are not classified as games")

    let run = ControllerRun()
    run.pad.config.bindings = [.r2Press: .leftClick, .ps: .toggleIntercept]
    var sentPackets: [[UInt8]] = []
    run.pad.hidEngine.onOutputReportSent = { sentPackets.append($0) }
    run.pad.hidEngine.activate(ObjectIdentifier(NSObject()), name: "DualSense Wireless Controller", transport: "USB")

    // Hold left click while on desktop, then switch into a game: held click must release synchronously and LEDs release to the game.
    var clickHID = DualSenseHIDState()
    clickHID.connected = true
    clickHID.transport = "USB"
    clickHID.r2 = 1.0
    run.pad.processReport(clickHID)
    expect(run.types.contains(.leftMouseDown), "Desktop left click fires before entering game")

    run.events.removeAll()
    sentPackets.removeAll()
    let genshin = ExternalAppContext(bundleID: "com.miHoYo.GenshinImpact", localizedName: "Genshin Impact", isDetectedGame: true)
    run.pad.handleExternalAppActivated(genshin)
    expect(run.pad.isAutoYielded && !run.pad.isEffectiveInterceptEnabled,
           "Activating a detected game automatically yields Restpad desktop control")
    expect(run.types.contains(.leftMouseUp),
           "Auto-yielding for a game synchronously releases any held desktop mouse button")
    expect(sentPackets.last?.count == 48 && sentPackets.last?[2] == 0x08,
           "Auto-yielding for a game emits LED release report (0x08) so the game owns the lightbar")

    // While yielded inside the game, sticks, clicks, and even PS (.toggleIntercept) must NOT synthesize desktop events or flip master toggle.
    run.events.removeAll()
    var inGameHID = DualSenseHIDState()
    inGameHID.connected = true
    inGameHID.transport = "USB"
    inGameHID.leftX = 0.9
    inGameHID.buttons = [.ps]
    run.pad.processReport(inGameHID)
    run.pad.processTick(inGameHID)
    expect(run.events.isEmpty && run.pad.config.interceptEnabled && run.pad.isAutoYielded,
           "In-game inputs and PS button do not move desktop cursor or flip Restpad master switch while yielded")

    // Switching back to Safari immediately resumes desktop control and restores Restpad's base lightbar.
    sentPackets.removeAll()
    let safari = ExternalAppContext(bundleID: "com.apple.Safari", localizedName: "Safari", isDetectedGame: false)
    run.pad.handleExternalAppActivated(safari)
    expect(!run.pad.isAutoYielded && run.pad.isEffectiveInterceptEnabled,
           "Returning to Safari automatically resumes desktop control")
    expect(sentPackets.last?[2] == 0x04 && sentPackets.last?[45] == 20 && sentPackets.last?[46] == 56 && sentPackets.last?[47] == 98,
           "Returning from a game restores Restpad base lightbar color over HID")

    // 1-click per-app manual override: pause in Safari, then resume; allow inside a detected game, then reset.
    run.pad.toggleAppPauseOverride(for: safari)
    expect(run.pad.isAutoYielded && run.pad.config.pausedAppBundleIDs.contains("com.apple.Safari"),
           "Manual Pause Here yields Restpad in a non-game app")
    run.pad.toggleAppPauseOverride(for: safari)
    expect(!run.pad.isAutoYielded && !run.pad.config.pausedAppBundleIDs.contains("com.apple.Safari"),
           "Toggling manual pause off immediately resumes Restpad")

    run.pad.handleExternalAppActivated(genshin)
    expect(run.pad.isAutoYielded, "Re-entering detected game yields again")
    run.pad.toggleAppPauseOverride(for: genshin)
    expect(!run.pad.isAutoYielded && run.pad.config.allowedGameBundleIDs.contains("com.miHoYo.GenshinImpact"),
           "Clicking Allow Here inside a detected game overrides auto-yield for that bundle ID")

    // Config JSON persistence round-trip for autoYieldInGamesEnabled + per-app overrides.
    let yieldFile = FileManager.default.temporaryDirectory
        .appendingPathComponent("restpad-yield-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: yieldFile) }
    var yieldCfg = RestpadConfig()
    yieldCfg.autoYieldInGamesEnabled = false
    yieldCfg.pausedAppBundleIDs = ["tv.parsec.www"]
    yieldCfg.allowedGameBundleIDs = ["com.miHoYo.GenshinImpact"]
    do {
        try yieldCfg.save(to: yieldFile)
        let loaded = RestpadConfig.load(from: yieldFile)
        expect(!loaded.autoYieldInGamesEnabled &&
               loaded.pausedAppBundleIDs == ["tv.parsec.www"] &&
               loaded.allowedGameBundleIDs == ["com.miHoYo.GenshinImpact"],
               "RestpadConfig persists autoYieldInGamesEnabled and per-app overrides cleanly")
    } catch {
        expect(false, "Auto-yield config persistence failed: \(error)")
    }
}

// 12. Kimi audit regressions: repeat purge on release, pre-recording keyUp pass-through, and split-touchpad hold suppression.
do {
    // Releasing a held Gear-2 shortcut purges queued isRepeat strokes so typing stops immediately.
    let run = ControllerRun()
    var now: TimeInterval = 2000.0
    run.pad.uptime = { now }
    let held: Set<GamepadInputID> = [.l1, .dpadRight]
    run.tick(held)
    now = 2000.36
    run.tick(held)
    for step in 1...20 {
        now = 2000.36 + Double(step) * 0.025
        run.tick(held)
    }
    // Release immediately before queued repeats drain; pending repeat backlog must be purged.
    now += 0.005
    run.tick([.l1])
    RunLoop.main.run(until: Date().addingTimeInterval(0.12))
    let repeatedDowns = run.events.filter { $0.type == .keyDown && $0.getIntegerValueField(.keyboardEventAutorepeat) == 1 }.count
    expect(repeatedDowns <= 2,
           "Releasing held shortcut purges queued repeats instead of draining all 20 (got \(repeatedDowns) repeats)")

    // handleCGEvent must NOT swallow .keyUp for a physical key pressed before shortcut recording began.
    let win = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 120), styleMask: .borderless, backing: .buffered, defer: false)
    let kb = CockpitKeyboard(frame: .zero)
    win.contentView?.addSubview(kb)
    kb.setSystemCaptureHooksForTesting(
        isEligible: { true },
        push: { UnsafeMutableRawPointer(bitPattern: 0x2001) },
        pop: { _ in },
        installEventTap: false
    )
    kb.recordingInput = .cross
    let preHeldUp = CGEvent(keyboardEventSource: nil, virtualKey: 0x00, keyDown: false)!
    expect(!kb.handleCGEvent(type: .keyUp, cgEvent: preHeldUp),
           "handleCGEvent passes through .keyUp for keys that were pressed prior to recording")
    let recDown = CGEvent(keyboardEventSource: nil, virtualKey: 0x31, keyDown: true)!
    recDown.flags = .maskCommand
    let recUp = CGEvent(keyboardEventSource: nil, virtualKey: 0x31, keyDown: false)!
    recUp.flags = .maskCommand
    expect(kb.handleCGEvent(type: .keyDown, cgEvent: recDown) && kb.handleCGEvent(type: .keyUp, cgEvent: recUp),
           "handleCGEvent still swallows both .keyDown and matching .keyUp for recorded shortcuts")
    kb.removeFromSuperview()

    // Toggling touchpadSplitClickEnabled while physically holding touchpadPress must not synthesize a phantom click.
    let tpRun = ControllerRun()
    tpRun.tick([.touchpadPress], tpActive: true, tpX: -0.5)
    expect(tpRun.types == [.leftMouseDown], "Initial touchpad click presses left button")
    tpRun.events.removeAll()
    tpRun.pad.config.touchpadSplitClickEnabled = true
    expect(tpRun.types == [.leftMouseUp], "Toggling touchpad split releases held click cleanly")
    tpRun.events.removeAll()
    // Continued hold on next frame must stay suppressed until physical release.
    tpRun.tick([.touchpadPress], tpActive: true, tpX: -0.5)
    expect(tpRun.types.isEmpty, "Held touchpad press stays suppressed after split toggle until released")
    tpRun.tick([], tpActive: false)
    tpRun.tick([.touchpadPress], tpActive: true, tpX: 0.5)
    expect(tpRun.types == [.rightMouseDown], "Fresh touchpad click after release fires new split-right binding")
}

if failed > 0 {
    fputs("RestpadChecks FAILED: \(failed) failed, \(passed) passed\n", stderr)
    exit(1)
}
print("RestpadChecks OK: \(passed) checks passed.")
