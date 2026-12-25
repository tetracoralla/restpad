import AppKit
import Foundation
import IOBluetooth

public enum BluetoothSetupPhase: Equatable, Sendable {
    case connectedWireless
    case usbPluggedKnownPaired
    case usbPluggedNeverPaired
    case waitingForPSWake
    case scanningNewPairing
    case pairingFound(String)
    case bluetoothOff
    case standbyUnplugged
    case scanRestricted
    case notFoundBlink
    case pairingNeedsSystemConfirm(String)
    case pairingIncomplete
    case message(String)
}

public struct BluetoothStatusSnapshot: Equatable, Sendable {
    public var bluetoothPoweredOn: Bool
    public var pairedControllerName: String?
    public var pairedControllerAddress: String?
    public var isBluetoothConnected: Bool
    public var isUSBConnected: Bool
    public var phase: BluetoothSetupPhase
    public var detailText: String

    public init(
        bluetoothPoweredOn: Bool = true,
        pairedControllerName: String? = nil,
        pairedControllerAddress: String? = nil,
        isBluetoothConnected: Bool = false,
        isUSBConnected: Bool = false,
        phase: BluetoothSetupPhase = .standbyUnplugged,
        detailText: String = "检测本机蓝牙状态中…"
    ) {
        self.bluetoothPoweredOn = bluetoothPoweredOn
        self.pairedControllerName = pairedControllerName
        self.pairedControllerAddress = pairedControllerAddress
        self.isBluetoothConnected = isBluetoothConnected
        self.isUSBConnected = isUSBConnected
        self.phase = phase
        self.detailText = detailText
    }

    public func localizedDetail(in lang: ResolvedLanguage) -> String {
        switch phase {
        case .bluetoothOff:
            return lang.pick(
                "Mac 蓝牙未开启，请先打开系统蓝牙开关",
                "Bluetooth is off on this Mac. Enable it in System Settings first."
            )
        case .connectedWireless:
            return lang.pick(
                "已通过蓝牙无线连接，可彻底收起 USB 数据线",
                "Connected over Bluetooth — you can unplug USB."
            )
        case .usbPluggedKnownPaired:
            let masked = BluetoothCoordinator.maskedAddress(pairedControllerAddress) ?? lang.pick("已配对", "Paired")
            return lang.pick(
                "本机已保存配对（\(masked)）· 拔掉数据线后按一下 PS 键即可自动连上",
                "Paired (\(masked)) · Unplug USB and press the PS button to reconnect."
            )
        case .usbPluggedNeverPaired:
            return lang.pick(
                "拔掉数据线后，同时按住 Create + PS 键 3 秒即可自动配对",
                "Unplug USB, then hold Create + PS for 3s to enter pairing mode."
            )
        case .waitingForPSWake:
            return lang.pick(
                "按一下手柄中间的 PS 徽标键，Restpad 正在自动握手连接…",
                "Press the PS button — Restpad is reconnecting over Bluetooth…"
            )
        case .scanningNewPairing:
            return lang.pick(
                "正在扫描处于蓝灯双闪的 PS5 手柄（拔线后同按 Create + PS 3 秒）…",
                "Scanning for a blinking DualSense (unplug USB, hold Create + PS for 3s)…"
            )
        case .pairingFound(let name):
            return lang.pick(
                "已发现 \(name)，正在自动发起配对…",
                "Found \(name), starting pairing…"
            )
        case .standbyUnplugged:
            return lang.pick(
                "同时按住左上角 Create + 中间 PS 键 3 秒进入蓝灯双闪配对",
                "Hold Create + PS for 3s until the light bar double-blinks blue."
            )
        case .scanRestricted:
            return lang.pick(
                "系统蓝牙窗口将直接显示 DualSense Wireless Controller",
                "Open macOS Bluetooth Settings to connect DualSense directly."
            )
        case .notFoundBlink:
            return lang.pick(
                "暂未扫到双闪蓝灯的手柄，请确认已拔线并同按 Create + PS 3 秒",
                "No blinking DualSense found. Unplug USB and hold Create + PS for 3s."
            )
        case .pairingNeedsSystemConfirm(let name):
            return lang.pick(
                "请在系统蓝牙列表中点击「\(name)」完成最后一步连接",
                "Click Connect next to \"\(name)\" in macOS Bluetooth Settings."
            )
        case .pairingIncomplete:
            return lang.pick(
                "配对未完成，请确认蓝灯仍在双闪或打开系统蓝牙连接",
                "Pairing incomplete — verify blue blink or connect via System Settings."
            )
        case .message(let text):
            return text
        }
    }
}

/// Zero-manual PS5 DualSense Bluetooth auto-reconnect & pairing coordinator.
@MainActor
public final class BluetoothCoordinator: NSObject, ObservableObject, IOBluetoothDeviceInquiryDelegate, IOBluetoothDevicePairDelegate {
    @Published public private(set) var status = BluetoothStatusSnapshot()

    private let isDemoMode: Bool
    private var inquiry: IOBluetoothDeviceInquiry?
    private var activePair: IOBluetoothDevicePair?
    private var connecting: IOBluetoothDevice?
    private var autoReconnectTask: Task<Void, Never>?

    public override init() {
        self.isDemoMode = false
        super.init()
        refreshPairedDevices(isUSBConnected: false, isBTConnected: false)
    }

    public init(demoStatus: BluetoothStatusSnapshot) {
        self.isDemoMode = true
        super.init()
        self.status = demoStatus
    }

    isolated deinit { stopScanningAndReconnect() }

    package static func isDualSense(_ name: String?) -> Bool {
        name?.localizedCaseInsensitiveContains("DualSense") == true
    }

    public nonisolated static func maskedAddress(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let hex = raw.filter { $0.isHexDigit }.uppercased()
        guard !hex.isEmpty else { return nil }
        if hex.count >= 4 {
            let tail = Array(hex.suffix(4))
            return "…\(tail[0])\(tail[1]):\(tail[2])\(tail[3])"
        }
        return "…\(hex)"
    }

    public func refreshPairedDevices(isUSBConnected: Bool, isBTConnected: Bool) {
        var next = status
        if !isDemoMode {
            next.bluetoothPoweredOn = IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON
            let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
            let controllers = paired.filter { Self.isDualSense($0.name) }
            let dualSense = controllers.first(where: { $0.isConnected() }) ?? controllers.first
            next.pairedControllerName = dualSense?.name
            next.pairedControllerAddress = dualSense?.addressString
        }
        next.isUSBConnected = isUSBConnected
        // A baseband link or successful pairing alone does not deliver gamepad reports.
        next.isBluetoothConnected = isBTConnected
        if !next.bluetoothPoweredOn || isUSBConnected || isBTConnected { stopScanningAndReconnect() }

        if !next.bluetoothPoweredOn {
            next.phase = .bluetoothOff
            next.detailText = "Mac 蓝牙未开启，请先打开系统蓝牙开关"
        } else if isBTConnected {
            next.phase = .connectedWireless
            next.detailText = "已通过蓝牙无线连接，可彻底收起 USB 数据线"
        } else if isUSBConnected {
            if let addr = next.pairedControllerAddress {
                let masked = Self.maskedAddress(addr) ?? "已配对"
                next.phase = .usbPluggedKnownPaired
                next.detailText = "本机已保存配对（\(masked)）· 拔掉数据线后按一下 PS 键即可自动连上"
            } else {
                next.phase = .usbPluggedNeverPaired
                next.detailText = "拔掉数据线后，同时按住 Create + PS 键 3 秒即可自动配对"
            }
        } else if inquiry != nil {
            // Preserve active scan state while unplugged.
            next.phase = .scanningNewPairing
        } else if activePair != nil {
            next.phase = status.phase
        } else if next.pairedControllerAddress != nil {
            next.phase = .waitingForPSWake
            next.detailText = "按一下手柄中间的 PS 徽标键，Restpad 正在自动握手连接…"
        } else {
            next.phase = .standbyUnplugged
            next.detailText = "同时按住左上角 Create + 中间 PS 键 3 秒进入蓝灯双闪配对"
        }

        status = next
    }

    /// Called automatically when USB cable is unplugged while a paired DualSense is known on this Mac.
    public func beginAutoReconnectKnownController() {
        guard !isDemoMode else { return }
        reconnect { [weak self] address in
            guard let self, self.connecting == nil, let device = IOBluetoothDevice(addressString: address),
                  !device.isConnected() else { return }
            // A non-nil target makes openConnection asynchronous on the main run loop.
            self.connecting = device
            if device.openConnection(self, withPageTimeout: 3000, authenticationRequired: false) != kIOReturnSuccess {
                self.connecting = nil
            }
        }
    }

    @objc nonisolated func connectionComplete(_ device: IOBluetoothDevice!, status: IOReturn) {
        guard let device else { return }
        let id = ObjectIdentifier(device)
        let address = device.addressString
        Task { @MainActor [weak self] in
            guard let self else { return }
            let matchedConnecting = self.connecting.map { ObjectIdentifier($0) == id } ?? false
            if self.status.isUSBConnected && status == kIOReturnSuccess {
                if matchedConnecting, let connecting = self.connecting {
                    connecting.closeConnection()
                } else if let address {
                    IOBluetoothDevice(addressString: address)?.closeConnection()
                }
            }
            if matchedConnecting {
                self.connecting = nil
            }
        }
    }

    package func reconnect(attempt: @escaping @MainActor (String) -> Void) {
        guard let addr = status.pairedControllerAddress, status.bluetoothPoweredOn,
              !status.isUSBConnected, !status.isBluetoothConnected, inquiry == nil, activePair == nil else { return }
        autoReconnectTask?.cancel()
        status.phase = .waitingForPSWake
        status.detailText = "检测到已拔线 · 按一下中间 PS 键，正在后台自动握手蓝牙…"
        autoReconnectTask = Task { @MainActor [weak self] in
            for _ in 0..<10 {
                let shouldContinue: Bool = {
                    guard !Task.isCancelled, let self,
                          self.status.pairedControllerAddress == addr,
                          !self.status.isUSBConnected,
                          !self.status.isBluetoothConnected else { return false }
                    if !self.isDemoMode && IOBluetoothHostController.default()?.powerState != kBluetoothHCIPowerStateON {
                        self.refreshPairedDevices(isUSBConnected: self.status.isUSBConnected, isBTConnected: self.status.isBluetoothConnected)
                        return false
                    }
                    return true
                }()
                guard shouldContinue else { return }
                attempt(addr)
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
            }
            guard !Task.isCancelled, let self else { return }
            self.autoReconnectTask = nil
            if self.status.phase == .waitingForPSWake && !self.status.isUSBConnected && !self.status.isBluetoothConnected {
                self.status.phase = .standbyUnplugged
                self.status.detailText = "手柄尚未唤醒 · 按一下 PS 键，或同按 Create + PS 3 秒重新配对"
            }
        }
    }

    /// Starts active zero-manual Bluetooth inquiry & pairing for DualSense in `Create + PS` blink mode.
    public func startZeroManualPairingScan() {
        guard !isDemoMode else { return }
        stopScanningAndReconnect()

        guard IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON else {
            status.phase = .bluetoothOff
            status.detailText = "Mac 蓝牙未开启，请先打开系统蓝牙"
            return
        }

        status.phase = .scanningNewPairing
        status.detailText = "正在扫描处于蓝灯双闪的 PS5 手柄（拔线后同按 Create + PS 3 秒）…"

        let inq = IOBluetoothDeviceInquiry(delegate: self)
        inq?.inquiryLength = 12
        inq?.updateNewDeviceNames = true
        self.inquiry = inq
        let res = inq?.start() ?? kIOReturnError
        if res != kIOReturnSuccess {
            inq?.delegate = nil
            inquiry = nil
            status.phase = .scanRestricted
            status.detailText = "系统蓝牙窗口将直接显示 DualSense Wireless Controller"
        }
    }

    public func stopScanningAndReconnect() {
        autoReconnectTask?.cancel()
        autoReconnectTask = nil
        connecting = nil
        inquiry?.delegate = nil
        inquiry?.stop()
        inquiry = nil
        activePair?.delegate = nil
        activePair?.stop()
        activePair = nil
    }

    public func openSystemBluetoothSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - IOBluetoothDeviceInquiryDelegate

    public nonisolated func deviceInquiryDeviceFound(_ sender: IOBluetoothDeviceInquiry!, device: IOBluetoothDevice!) {
        guard let sender else { return }
        let id = ObjectIdentifier(sender)
        Task { @MainActor [weak self] in
            self?.pairDiscoveredDevice(in: id)
        }
    }

    public nonisolated func deviceInquiryComplete(_ sender: IOBluetoothDeviceInquiry!, error: IOReturn, aborted: Bool) {
        guard let sender else { return }
        let id = ObjectIdentifier(sender)
        Task { @MainActor [weak self] in
            guard let self, let inquiry = self.inquiry, ObjectIdentifier(inquiry) == id else { return }
            if !aborted {
                // Unnamed devices can acquire their names after the initial discovery callback.
                self.pairDiscoveredDevice(in: id)
                guard self.inquiry === inquiry else { return }
            }
            inquiry.delegate = nil
            self.inquiry = nil
            if aborted {
                self.refreshPairedDevices(isUSBConnected: self.status.isUSBConnected, isBTConnected: self.status.isBluetoothConnected)
            } else {
                self.status.phase = .notFoundBlink
                self.status.detailText = "同时按住左上角 Create + 正中 PS 键 3 秒直到蓝灯双闪"
            }
        }
    }

    private func pairDiscoveredDevice(in id: ObjectIdentifier) {
        guard let inquiry, ObjectIdentifier(inquiry) == id,
              let devices = inquiry.foundDevices() as? [IOBluetoothDevice],
              let device = devices.first(where: { Self.isDualSense($0.name) }), let name = device.name else { return }
        inquiry.delegate = nil
        self.inquiry = nil
        inquiry.stop()
        status.phase = .pairingFound(name)
        status.detailText = "已发现 \(name)，正在自动发起配对…"
        let pair = IOBluetoothDevicePair(device: device)
        pair?.delegate = self
        activePair = pair
        if pair?.start() != kIOReturnSuccess {
            pair?.delegate = nil
            activePair = nil
            status.phase = .pairingNeedsSystemConfirm(name)
            status.detailText = "在系统蓝牙列表中点击「\(name)」旁的连接即可"
        }
    }

    // MARK: - IOBluetoothDevicePairDelegate

    public nonisolated func devicePairingFinished(_ sender: Any!, error: IOReturn) {
        guard let sender = sender as AnyObject? else { return }
        let id = ObjectIdentifier(sender)
        Task { @MainActor [weak self] in
            guard let self, let pair = self.activePair, ObjectIdentifier(pair) == id else { return }
            pair.delegate = nil
            self.activePair = nil
            if error == kIOReturnSuccess {
                self.refreshPairedDevices(isUSBConnected: self.status.isUSBConnected, isBTConnected: self.status.isBluetoothConnected)
                self.beginAutoReconnectKnownController()
            } else {
                self.status.phase = .pairingIncomplete
                self.status.detailText = "拔线状态长按 Create + PS 3 秒即可重新进入配对"
            }
        }
    }
}
