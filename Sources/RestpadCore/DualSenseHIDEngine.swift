import CoreGraphics
import Foundation
import IOKit.hid

public struct DualSenseHIDState: Sendable, Equatable {
    public var connected: Bool = false
    public var deviceName: String = "DualSense Wireless Controller"
    public var transport: String = "STANDBY" // "USB", "Bluetooth", or "STANDBY"
    public var leftX: Double = 0
    public var leftY: Double = 0
    public var rightX: Double = 0
    public var rightY: Double = 0
    public var l2: Double = 0
    public var r2: Double = 0
    public var touchpadActive: Bool = false
    package var touchpadContactID: UInt8?
    public var touchpadX: Double = 0
    public var touchpadY: Double = 0
    public var buttons: Set<GamepadInputID> = []
    public var dpadButtons: Set<GamepadInputID> = []

    public var allPressedButtons: Set<GamepadInputID> {
        buttons.union(dpadButtons)
    }

    public init() {}
}

/// Direct macOS kernel `IOHIDManager` reader for Sony PS5 DualSense / DualSense Edge.
/// Unlike `GameController.framework`, direct HID Gamepad (`0x01/0x05`) reading delivers
/// sticks, triggers, buttons, D-pad, and raw touchpad coordinates 100% in the background
/// regardless of which application window currently has focus, across both USB & Bluetooth.
@MainActor
public final class DualSenseHIDEngine {
    public private(set) var state = DualSenseHIDState()
    package var onInputReport: ((DualSenseHIDState) -> Void)?
    public var onConnectionChange: ((Bool, String, String) -> Void)?

    private var manager: IOHIDManager?
    private var activeID: ObjectIdentifier?

    public init() {}

    isolated deinit { stop() }

    public func start() {
        guard manager == nil else { return }

        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let criteria = [0x0CE6, 0x0DF2].map { product in
            [kIOHIDVendorIDKey: 0x054C, kIOHIDProductIDKey: product,
             kIOHIDDeviceUsagePageKey: 1, kIOHIDDeviceUsageKey: 5]
        }
        IOHIDManagerSetDeviceMatchingMultiple(mgr, criteria as CFArray)

        let ctx = Unmanaged.passUnretained(self).toOpaque()

        let matchCallback: IOHIDDeviceCallback = { context, _, _, device in
            guard let context else { return }
            let engine = Unmanaged<DualSenseHIDEngine>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated {
                engine.handleDeviceAttached(device)
            }
        }
        let removeCallback: IOHIDDeviceCallback = { context, _, _, device in
            guard let context else { return }
            let engine = Unmanaged<DualSenseHIDEngine>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated {
                engine.handleDeviceRemoved(device)
            }
        }
        // The manager owns each device's report storage. Copy only for this callback.
        let reportCallback: IOHIDReportCallback = { context, result, sender, _, _, ptr, length in
            guard let context, let sender, result == kIOReturnSuccess, length > 0 else { return }
            let engine = Unmanaged<DualSenseHIDEngine>.fromOpaque(context).takeUnretainedValue()
            let device = Unmanaged<IOHIDDevice>.fromOpaque(sender).takeUnretainedValue()
            MainActor.assumeIsolated {
                engine.handleRawReport(Array(UnsafeBufferPointer(start: ptr, count: length)), from: ObjectIdentifier(device))
            }
        }

        IOHIDManagerRegisterDeviceMatchingCallback(mgr, matchCallback, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(mgr, removeCallback, ctx)
        IOHIDManagerRegisterInputReportCallback(mgr, reportCallback, ctx)
        IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        manager = mgr
        let result = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            NSLog("Restpad: HID manager open failed (%d)", result)
            stop()
            return
        }

        // Attach immediately if controller is already plugged in at launch.
        if let devices = IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>, let first = devices.first {
            handleDeviceAttached(first)
        }
    }

    public func stop() {
        if let mgr = manager {
            IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerRegisterInputReportCallback(mgr, nil, nil)
            IOHIDManagerRegisterDeviceMatchingCallback(mgr, nil, nil)
            IOHIDManagerRegisterDeviceRemovalCallback(mgr, nil, nil)
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            manager = nil
        }
        activeID = nil
        state = DualSenseHIDState()
    }

    // MARK: - Device Lifecycle

    private func handleDeviceAttached(_ device: IOHIDDevice) {
        let product = (IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String)
            ?? "DualSense Wireless Controller"
        let rawTransport = (IOHIDDeviceGetProperty(device, kIOHIDTransportKey as CFString) as? String)
            ?? "USB"
        let normalizedTransport = rawTransport.lowercased().contains("bluetooth") ? "Bluetooth" : "USB"

        activate(ObjectIdentifier(device), name: product, transport: normalizedTransport)
    }

    package func activate(_ id: ObjectIdentifier, name: String, transport: String) {
        guard activeID != id else { return }
        activeID = id
        state = DualSenseHIDState()
        state.connected = true
        state.deviceName = name
        state.transport = transport
        onConnectionChange?(true, name, transport)
    }

    private func handleDeviceRemoved(_ device: IOHIDDevice) {
        guard activeID == ObjectIdentifier(device) else { return }
        activeID = nil

        // Check if another transport/DualSense is already present (e.g., switched USB <-> BT).
        if let mgr = manager,
           let remaining = (IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>)?.first(where: { $0 !== device }) {
            handleDeviceAttached(remaining)
            return
        }

        let previousTransport = state.transport
        state = DualSenseHIDState()
        onConnectionChange?(false, "DualSense Wireless Controller", previousTransport)
    }

    // MARK: - Raw Report Parsing

    private static let buttonBits: [GamepadInputID] = [
        .square, .cross, .circle, .triangle, .l1, .r1, .l2Press, .r2Press,
        .create, .options, .l3, .r3, .ps, .touchpadPress,
    ]

    package func handleRawReport(_ bytes: [UInt8], from id: ObjectIdentifier) {
        guard activeID == id else { return }
        let start: Int, triggers: Int, buttons: Int
        switch (bytes.first, bytes.count) {
        case (0x01, 64): (start, triggers, buttons) = (1, 5, 8)   // USB
        case (0x31, 78): (start, triggers, buttons) = (2, 6, 9)   // Extended Bluetooth
        case (0x01, 10), (0x01, 78): (start, triggers, buttons) = (1, 8, 5) // Basic Bluetooth
        default: return
        }
        func axis(_ value: UInt8) -> Double {
            max(-1, (Double(value) - 128) / 127)
        }
        state.leftX = axis(bytes[start])
        state.leftY = -axis(bytes[start + 1])
        state.rightX = axis(bytes[start + 2])
        state.rightY = -axis(bytes[start + 3])
        state.l2 = Double(bytes[triggers]) / 255
        state.r2 = Double(bytes[triggers + 1]) / 255
        state.dpadButtons = Self.decodeHatSwitch(Int(bytes[buttons] & 0x0F))
        let bits = Int(bytes[buttons] >> 4) | Int(bytes[buttons + 1]) << 4 | Int(bytes[buttons + 2]) << 12
        state.buttons.removeAll(keepingCapacity: true)
        for (bit, input) in Self.buttonBits.enumerated() where bits & (1 << bit) != 0 {
            state.buttons.insert(input)
        }
        let touch = Self.parseTouchpadFromHIDReport(bytes)
        state.touchpadActive = touch?.active ?? false
        state.touchpadContactID = state.touchpadActive ? bytes[start + 32] & 0x7F : nil
        state.touchpadX = touch?.x ?? 0
        state.touchpadY = touch?.y ?? 0
        onInputReport?(state)
    }

    /// Decodes standard 8-way HID Hat Switch (`0..7` clockwise starting at North/Up; `>= 8` neutral).
    public nonisolated static func decodeHatSwitch(_ value: Int) -> Set<GamepadInputID> {
        switch value {
        case 0: return [.dpadUp]
        case 1: return [.dpadUp, .dpadRight]
        case 2: return [.dpadRight]
        case 3: return [.dpadDown, .dpadRight]
        case 4: return [.dpadDown]
        case 5: return [.dpadDown, .dpadLeft]
        case 6: return [.dpadLeft]
        case 7: return [.dpadUp, .dpadLeft]
        default: return []
        }
    }

    /// Extracts primary touchpad finger contact and normalized `[-1...1]` coordinates from a
    /// DualSense USB (`0x01`, 64-byte) or Bluetooth extended (`0x31`, 78-byte) HID input report.
    public nonisolated static func parseTouchpadFromHIDReport(_ bytes: [UInt8]) -> (active: Bool, x: Double, y: Double)? {
        guard let reportID = bytes.first else { return nil }

        let offset: Int
        if reportID == 0x01 && bytes.count == 64 {
            offset = 33
        } else if reportID == 0x31 && bytes.count == 78 {
            offset = 34
        } else {
            return nil
        }

        let active = (bytes[offset] & 0x80) == 0
        guard active else {
            return (false, 0, 0)
        }
        let b1 = Int(bytes[offset + 1])
        let b2 = Int(bytes[offset + 2])
        let b3 = Int(bytes[offset + 3])
        let rawX = b1 | ((b2 & 0x0F) << 8)   // 0 .. 1919
        let rawY = (b2 >> 4) | (b3 << 4)     // 0 .. 1079

        let normX = min(max((Double(rawX) / 960.0) - 1.0, -1.0), 1.0)
        let normY = min(max(1.0 - (Double(rawY) / 540.0), -1.0), 1.0)
        return (true, normX, normY)
    }
}
