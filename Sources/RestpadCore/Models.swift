import CoreGraphics
import Foundation

// MARK: - App Language & System Locale Resolution

public enum ResolvedLanguage: String, Equatable, Sendable {
    case zh
    case en

    public func pick(_ zh: String, _ en: String) -> String {
        self == .zh ? zh : en
    }
}

public enum AppLanguage: String, Codable, CaseIterable, Equatable, Sendable {
    case system
    case zhHans
    case en

    /// Matches Simplified Chinese (`zh-Hans`), Traditional Chinese (`zh-Hant`, `zh-TW`, `zh-HK`, `zh-MO`),
    /// plain `zh`, and Cantonese (`yue`) to `.zh`; every other primary language resolves to `.en`.
    public static func resolveSystem(preferredLanguages: [String] = Locale.preferredLanguages) -> ResolvedLanguage {
        guard let primary = preferredLanguages.first?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !primary.isEmpty else {
            return .en
        }
        if primary == "zh" || primary.hasPrefix("zh-") || primary.hasPrefix("zh_")
            || primary == "yue" || primary.hasPrefix("yue-") || primary.hasPrefix("yue_") {
            return .zh
        }
        return .en
    }

    public func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> ResolvedLanguage {
        switch self {
        case .system: return Self.resolveSystem(preferredLanguages: preferredLanguages)
        case .zhHans: return .zh
        case .en: return .en
        }
    }

    public func optionTitle(in lang: ResolvedLanguage) -> String {
        switch self {
        case .system: return lang.pick("跟随系统", "System")
        case .zhHans: return "中文"
        case .en: return "English"
        }
    }
}

// MARK: - Gamepad Inputs

public enum GamepadInputID: String, Codable, CaseIterable, Identifiable, Sendable {
    case cross
    case circle
    case square
    case triangle
    case l1
    case r1
    case l2Press
    case r2Press
    case dpadUp
    case dpadDown
    case dpadLeft
    case dpadRight
    case touchpadPress
    case touchpadLeft
    case touchpadRight
    case l3
    case r3
    case create
    case options
    case ps

    public var id: String { rawValue }

    public var code: String {
        code(in: .zh)
    }

    public func code(in lang: ResolvedLanguage) -> String {
        switch self {
        case .cross: return "✕"
        case .circle: return "○"
        case .square: return "□"
        case .triangle: return "△"
        case .l1: return "L1"
        case .r1: return "R1"
        case .l2Press: return "L2"
        case .r2Press: return "R2"
        case .dpadUp: return "↑"
        case .dpadDown: return "↓"
        case .dpadLeft: return "←"
        case .dpadRight: return "→"
        case .touchpadPress: return lang.pick("触控板", "Pad")
        case .touchpadLeft: return lang.pick("触控左", "Pad L")
        case .touchpadRight: return lang.pick("触控右", "Pad R")
        case .l3: return "L3"
        case .r3: return "R3"
        case .create: return "Create"
        case .options: return "Options"
        case .ps: return "PS"
        }
    }

    public var label: String {
        label(in: .zh)
    }

    public func label(in lang: ResolvedLanguage) -> String {
        switch self {
        case .cross: return lang.pick("叉键 ✕", "Cross ✕")
        case .circle: return lang.pick("圆圈 ○", "Circle ○")
        case .square: return lang.pick("方块 □", "Square □")
        case .triangle: return lang.pick("三角 △", "Triangle △")
        case .l1: return lang.pick("左肩键 L1", "L1 Bumper")
        case .r1: return lang.pick("右肩键 R1", "R1 Bumper")
        case .l2Press: return lang.pick("左扳机 L2", "L2 Trigger")
        case .r2Press: return lang.pick("右扳机 R2", "R2 Trigger")
        case .dpadUp: return lang.pick("方向上 ↑", "D-Pad Up ↑")
        case .dpadDown: return lang.pick("方向下 ↓", "D-Pad Down ↓")
        case .dpadLeft: return lang.pick("方向左 ←", "D-Pad Left ←")
        case .dpadRight: return lang.pick("方向右 →", "D-Pad Right →")
        case .touchpadPress: return lang.pick("触控板按下", "Touchpad Click")
        case .touchpadLeft: return lang.pick("触控板左半按下", "Touchpad Left")
        case .touchpadRight: return lang.pick("触控板右半按下", "Touchpad Right")
        case .l3: return lang.pick("左摇杆按下 L3", "Left Stick L3")
        case .r3: return lang.pick("右摇杆按下 R3", "Right Stick R3")
        case .create: return lang.pick("Create 键", "Create")
        case .options: return lang.pick("Options 键", "Options")
        case .ps: return lang.pick("PS 徽标键", "PS Button")
        }
    }

    public static func activeCases(splitTouchpad: Bool) -> [GamepadInputID] {
        allCases.filter { input in
            splitTouchpad ? (input != .touchpadPress) : (input != .touchpadLeft && input != .touchpadRight)
        }
    }

    public var isTouchpadInput: Bool {
        self == .touchpadPress || self == .touchpadLeft || self == .touchpadRight
    }
}

// MARK: - Universal Keyboard Shortcuts & Modifier Double-Tap

public enum ModifierTapTarget: String, Codable, CaseIterable, Identifiable, Sendable {
    case fn
    case option
    case command
    case control
    case shift

    public var id: String { rawValue }

    public var display: String {
        switch self {
        case .fn: return "fn × 2"
        case .option: return "⌥ × 2"
        case .command: return "⌘ × 2"
        case .control: return "⌃ × 2"
        case .shift: return "⇧ × 2"
        }
    }

    public var holdDisplay: String {
        holdDisplay(in: .zh)
    }

    public func holdDisplay(in lang: ResolvedLanguage) -> String {
        switch self {
        case .fn: return lang.pick("按住 fn", "Hold fn")
        case .option: return lang.pick("按住 ⌥", "Hold ⌥")
        case .command: return lang.pick("按住 ⌘", "Hold ⌘")
        case .control: return lang.pick("按住 ⌃", "Hold ⌃")
        case .shift: return lang.pick("按住 Shift", "Hold Shift")
        }
    }

    public var virtualKeyCode: CGKeyCode {
        switch self {
        case .fn: return 0x3F
        case .option: return 0x3A
        case .command: return 0x37
        case .control: return 0x3B
        case .shift: return 0x38
        }
    }

    public var cgFlag: CGEventFlags {
        switch self {
        case .fn: return .maskSecondaryFn
        case .option: return .maskAlternate
        case .command: return .maskCommand
        case .control: return .maskControl
        case .shift: return .maskShift
        }
    }
}

public struct KeyShortcut: Codable, Equatable, Hashable, Sendable {
    public let keyCode: UInt16
    public let modifiersRaw: UInt64
    public let display: String

    static let modifierMask: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift, .maskSecondaryFn]

    public init(keyCode: UInt16, modifiersRaw: UInt64 = 0, display: String? = nil) {
        let masked = modifiersRaw & Self.modifierMask.rawValue
        self.keyCode = keyCode
        self.modifiersRaw = masked
        self.display = display ?? KeyShortcutFormatter.format(keyCode: keyCode, modifiersRaw: masked)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(keyCode: try c.decode(UInt16.self, forKey: .keyCode),
                  modifiersRaw: try c.decode(UInt64.self, forKey: .modifiersRaw),
                  display: try c.decodeIfPresent(String.self, forKey: .display))
    }

    public var cgFlags: CGEventFlags {
        CGEventFlags(rawValue: modifiersRaw)
    }
}

public enum KeyShortcutFormatter {
    public static func format(keyCode: UInt16, modifiersRaw: UInt64, characters: String? = nil) -> String {
        let flags = CGEventFlags(rawValue: modifiersRaw)
        var prefix = flags.contains(.maskSecondaryFn) ? "fn " : ""
        if flags.contains(.maskControl) { prefix += "⌃" }
        if flags.contains(.maskAlternate) { prefix += "⌥" }
        if flags.contains(.maskShift) { prefix += "⇧" }
        if flags.contains(.maskCommand) { prefix += "⌘" }
        let keyName = keySymbol(for: keyCode, fallbackCharacters: characters)
        return prefix + keyName
    }

    public static func keySymbol(for keyCode: UInt16, fallbackCharacters: String? = nil) -> String {
        switch keyCode {
        case 0x24: return "↩"
        case 0x4C: return "⌤"
        case 0x30: return "Tab"
        case 0x31: return "Space"
        case 0x33: return "⌫"
        case 0x75: return "⌦"
        case 0x35: return "Esc"
        case 0x7B: return "←"
        case 0x7C: return "→"
        case 0x7D: return "↓"
        case 0x7E: return "↑"
        case 0x73: return "Home"
        case 0x77: return "End"
        case 0x74: return "PgUp"
        case 0x79: return "PgDn"
        case 0x7A: return "F1"
        case 0x78: return "F2"
        case 0x63: return "F3"
        case 0x76: return "F4"
        case 0x60: return "F5"
        case 0x61: return "F6"
        case 0x62: return "F7"
        case 0x64: return "F8"
        case 0x65: return "F9"
        case 0x6D: return "F10"
        case 0x67: return "F11"
        case 0x6F: return "F12"
        case 0x00: return "A"
        case 0x0B: return "B"
        case 0x08: return "C"
        case 0x02: return "D"
        case 0x0E: return "E"
        case 0x03: return "F"
        case 0x05: return "G"
        case 0x04: return "H"
        case 0x22: return "I"
        case 0x26: return "J"
        case 0x28: return "K"
        case 0x25: return "L"
        case 0x2E: return "M"
        case 0x2D: return "N"
        case 0x1F: return "O"
        case 0x23: return "P"
        case 0x0C: return "Q"
        case 0x0F: return "R"
        case 0x01: return "S"
        case 0x11: return "T"
        case 0x20: return "U"
        case 0x09: return "V"
        case 0x0D: return "W"
        case 0x07: return "X"
        case 0x10: return "Y"
        case 0x06: return "Z"
        case 0x1D: return "0"
        case 0x12: return "1"
        case 0x13: return "2"
        case 0x14: return "3"
        case 0x15: return "4"
        case 0x17: return "5"
        case 0x16: return "6"
        case 0x1A: return "7"
        case 0x1C: return "8"
        case 0x19: return "9"
        case 0x1B: return "-"
        case 0x18: return "="
        case 0x21: return "["
        case 0x1E: return "]"
        case 0x2A: return "\\"
        case 0x29: return ";"
        case 0x27: return "'"
        case 0x2B: return ","
        case 0x2F: return "."
        case 0x2C: return "/"
        case 0x32: return "`"
        default:
            if let ch = fallbackCharacters?.trimmingCharacters(in: .whitespacesAndNewlines), !ch.isEmpty {
                return ch.uppercased()
            }
            return "Key(\(keyCode))"
        }
    }
}

// MARK: - Universal Button Binding (Zero Hardcoded App Coupling)

public enum ButtonBinding: Codable, Equatable, Hashable, Sendable {
    case leftClick
    case rightClick
    case middleClick
    case zoomIn
    case zoomOut
    case sniperHold
    case turboHold
    case toggleIntercept
    case missionControl
    case centerCursor
    case keyShortcut(KeyShortcut)
    case doubleTapModifier(ModifierTapTarget)
    case holdModifier(ModifierTapTarget)
    case none

    public var shortTitle: String {
        shortTitle(in: .zh)
    }

    public func shortTitle(in lang: ResolvedLanguage) -> String {
        switch self {
        case .leftClick: return lang.pick("左键", "Left Click")
        case .rightClick: return lang.pick("右键", "Right Click")
        case .middleClick: return lang.pick("中键", "Middle Click")
        case .zoomIn: return lang.pick("放大", "Zoom In")
        case .zoomOut: return lang.pick("缩小", "Zoom Out")
        case .sniperHold: return lang.pick("按住一档", "Gear 1 Hold")
        case .turboHold: return lang.pick("按住二档", "Gear 2 Hold")
        case .toggleIntercept: return lang.pick("暂停开关", "Pause Toggle")
        case .missionControl: return lang.pick("调度中心", "Mission Ctrl")
        case .centerCursor: return lang.pick("光标回中", "Center Cursor")
        case .keyShortcut(let s): return s.display
        case .doubleTapModifier(let m): return m.display
        case .holdModifier(let m): return m.holdDisplay(in: lang)
        case .none: return lang.pick("未绑定", "None")
        }
    }

    public var isUnbound: Bool {
        if case .none = self { return true }
        return false
    }

    public var speedModifierLayer: BindingLayer? {
        switch self {
        case .sniperHold: return .chord
        case .turboHold: return .fastChord
        default: return nil
        }
    }

    public var isKeyboardBinding: Bool {
        switch self {
        case .keyShortcut, .doubleTapModifier, .holdModifier: return true
        default: return false
        }
    }
}

public enum BindingLayer: String, CaseIterable, Equatable, Sendable {
    case primary
    case chord
    case fastChord
}

public enum ScrollStickGearMode: String, Codable, CaseIterable, Sendable {
    case pinchZoom
    case variableScroll
    case commandWheel

    public var shortTitle: String {
        shortTitle(in: .zh)
    }

    public func shortTitle(in lang: ResolvedLanguage) -> String {
        switch self {
        case .pinchZoom: return lang.pick("无极缩放", "Pinch Zoom")
        case .variableScroll: return lang.pick("变速滚屏", "Scaled Scroll")
        case .commandWheel: return lang.pick("⌘滚轮", "⌘ + Wheel")
        }
    }

    public var compactPillTitle: String {
        switch self {
        case .pinchZoom: return "缩放"
        case .variableScroll: return "滚屏"
        case .commandWheel: return "⌘滚轮"
        }
    }

    public func tooltipTitle(in lang: ResolvedLanguage) -> String {
        switch self {
        case .pinchZoom: return lang.pick("无极双指缩放", "Trackpad Pinch Zoom")
        case .variableScroll: return lang.pick("按倍率变速滚屏", "Scaled Page Scroll")
        case .commandWheel: return lang.pick("⌘ + 滚轮缩放", "⌘ + Scroll Wheel")
        }
    }
}

// MARK: - Calibration Slider Ranges & 0.01 Precision Quantization

public enum CalibrationSliderID: String, CaseIterable, Sendable {
    case cursorSpeed
    case scrollSpeed
    case sniperScale
    case turboScale
    case deadzone
    case touchpadSensitivity

    public var range: ClosedRange<Double> {
        switch self {
        case .cursorSpeed, .scrollSpeed: return 0.15...1.50
        case .sniperScale, .turboScale: return 0.15...4.50
        case .deadzone: return 0.03...0.25
        case .touchpadSensitivity: return 0.30...1.80
        }
    }

    public var step: Double { 0.01 }
}

public enum SpeedProfilePreset: String, CaseIterable, Equatable, Sendable {
    case precisionBaseTwoStageBoost
    case balancedSplit
    case fastBaseTwoStageSlow

    public var title: String {
        title(in: .zh)
    }

    public func title(in lang: ResolvedLanguage) -> String {
        switch self {
        case .precisionBaseTwoStageBoost: return lang.pick("默认精瞄 · 逐级提速", "Precision · Boost")
        case .balancedSplit: return lang.pick("默认常速 · 一慢一快", "Balanced · Split")
        case .fastBaseTwoStageSlow: return lang.pick("默认高速 · 逐级减速", "Fast · Precision")
        }
    }

    public func tooltip(in lang: ResolvedLanguage) -> String {
        switch self {
        case .precisionBaseTwoStageBoost:
            return lang.pick("默认 0.35× · 一档 2.20× · 二档 3.80×", "Base 0.35× · Gear 1 2.20× · Gear 2 3.80×")
        case .balancedSplit:
            return lang.pick("默认 0.80× · 一档 0.32× · 二档 1.85×", "Base 0.80× · Gear 1 0.32× · Gear 2 1.85×")
        case .fastBaseTwoStageSlow:
            return lang.pick("默认 1.25× · 一档 0.55× · 二档 0.25×", "Base 1.25× · Gear 1 0.55× · Gear 2 0.25×")
        }
    }
}

// MARK: - Config Persistence

public struct RestpadConfig: Codable, Equatable, Sendable {
    public var interceptEnabled: Bool
    public var cursorSpeed: Double
    public var scrollSpeed: Double
    public var deadzone: Double
    public var sniperScale: Double
    public var turboScale: Double
    public var touchpadCursorEnabled: Bool
    public var touchpadSensitivity: Double
    public var touchpadSplitClickEnabled: Bool
    public var clickStabilizationEnabled: Bool
    public var invertScroll: Bool
    public var swapSticks: Bool
    public var hudClearedZenMode: Bool
    public var language: AppLanguage
    public var stageThemeID: String
    public var chordScrollStickMode: ScrollStickGearMode
    public var fastChordScrollStickMode: ScrollStickGearMode
    public var autoYieldInGamesEnabled: Bool
    public var pausedAppBundleIDs: Set<String>
    public var allowedGameBundleIDs: Set<String>
    public var bindings: [GamepadInputID: ButtonBinding]
    public var chordBindings: [GamepadInputID: ButtonBinding]
    public var fastChordBindings: [GamepadInputID: ButtonBinding]

    private enum CodingKeys: String, CodingKey {
        case interceptEnabled, cursorSpeed, scrollSpeed, deadzone, sniperScale, turboScale
        case touchpadCursorEnabled, touchpadSensitivity, touchpadSplitClickEnabled
        case clickStabilizationEnabled, invertScroll, swapSticks, hudClearedZenMode, language, stageThemeID
        case chordScrollStickMode, fastChordScrollStickMode
        case autoYieldInGamesEnabled, pausedAppBundleIDs, allowedGameBundleIDs
        case bindings, chordBindings, fastChordBindings
    }

    public static let defaultBindings: [GamepadInputID: ButtonBinding] = [
        .cross: .keyShortcut(KeyShortcut(keyCode: 0x35)),   // Esc
        .circle: .doubleTapModifier(.fn),                   // fn × 2
        .square: .keyShortcut(KeyShortcut(keyCode: 0x33)),  // ⌫ Delete
        .triangle: .keyShortcut(KeyShortcut(keyCode: 0x24)), // ↩ Return
        .l1: .turboHold,                                    // 按住二档 · 紫
        .r1: .rightClick,                                   // 右键
        .l2Press: .sniperHold,                              // 按住一档 · 橙
        .r2Press: .leftClick,                               // 左键
        .dpadUp: .keyShortcut(KeyShortcut(keyCode: 0x7E)),  // ↑
        .dpadDown: .keyShortcut(KeyShortcut(keyCode: 0x7D)), // ↓
        .dpadLeft: .keyShortcut(KeyShortcut(keyCode: 0x7B)), // ←
        .dpadRight: .keyShortcut(KeyShortcut(keyCode: 0x7C)), // →
        .touchpadPress: .leftClick,                         // 左键
        .touchpadLeft: .leftClick,                          // 触控板左半按下 -> 左键
        .touchpadRight: .rightClick,                        // 触控板右半按下 -> 右键
        .l3: .zoomOut,                                      // 缩小
        .r3: .zoomIn,                                       // 放大
        .create: .keyShortcut(KeyShortcut(keyCode: 0x06, modifiersRaw: CGEventFlags.maskCommand.rawValue)), // ⌘Z
        .options: .keyShortcut(KeyShortcut(keyCode: 0x06, modifiersRaw: CGEventFlags([.maskShift, .maskCommand]).rawValue)), // ⇧⌘Z
        .ps: .missionControl,                               // 调度中心
    ]

    public static let defaultChordBindings: [GamepadInputID: ButtonBinding] = [
        .square: .keyShortcut(KeyShortcut(keyCode: 0x08, modifiersRaw: CGEventFlags.maskCommand.rawValue)),   // L2 + □ -> ⌘C 复制
        .triangle: .keyShortcut(KeyShortcut(keyCode: 0x09, modifiersRaw: CGEventFlags.maskCommand.rawValue)), // L2 + △ -> ⌘V 粘贴
        .touchpadPress: .keyShortcut(KeyShortcut(keyCode: 0x31, modifiersRaw: CGEventFlags.maskCommand.rawValue)), // L2 + 触控板 -> ⌘Space 搜索
    ]

    public init(
        interceptEnabled: Bool = true,
        cursorSpeed: Double = 0.35,
        scrollSpeed: Double = 0.32,
        deadzone: Double = 0.08,
        sniperScale: Double = 2.20,
        turboScale: Double = 3.80,
        touchpadCursorEnabled: Bool = true,
        touchpadSensitivity: Double = 1.30,
        touchpadSplitClickEnabled: Bool = false,
        clickStabilizationEnabled: Bool = true,
        invertScroll: Bool = false,
        swapSticks: Bool = false,
        hudClearedZenMode: Bool = false,
        language: AppLanguage = .system,
        stageThemeID: String = StageThemePreset.constructRipple.rawValue,
        chordScrollStickMode: ScrollStickGearMode = .pinchZoom,
        fastChordScrollStickMode: ScrollStickGearMode = .variableScroll,
        autoYieldInGamesEnabled: Bool = true,
        pausedAppBundleIDs: Set<String> = [],
        allowedGameBundleIDs: Set<String> = [],
        bindings: [GamepadInputID: ButtonBinding] = RestpadConfig.defaultBindings,
        chordBindings: [GamepadInputID: ButtonBinding] = RestpadConfig.defaultChordBindings,
        fastChordBindings: [GamepadInputID: ButtonBinding] = [:]
    ) {
        self.interceptEnabled = interceptEnabled
        self.cursorSpeed = cursorSpeed
        self.scrollSpeed = scrollSpeed
        self.deadzone = deadzone
        self.sniperScale = sniperScale
        self.turboScale = turboScale
        self.touchpadCursorEnabled = touchpadCursorEnabled
        self.touchpadSensitivity = touchpadSensitivity
        self.touchpadSplitClickEnabled = touchpadSplitClickEnabled
        self.clickStabilizationEnabled = clickStabilizationEnabled
        self.invertScroll = invertScroll
        self.swapSticks = swapSticks
        self.hudClearedZenMode = hudClearedZenMode
        self.language = language
        self.stageThemeID = stageThemeID
        self.chordScrollStickMode = chordScrollStickMode
        self.fastChordScrollStickMode = fastChordScrollStickMode
        self.autoYieldInGamesEnabled = autoYieldInGamesEnabled
        self.pausedAppBundleIDs = pausedAppBundleIDs
        self.allowedGameBundleIDs = allowedGameBundleIDs
        self.bindings = bindings
        self.chordBindings = chordBindings
        self.fastChordBindings = fastChordBindings
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            do { return try c.decodeIfPresent(T.self, forKey: key) ?? fallback }
            catch {
                NSLog("Restpad: invalid setting \(key.stringValue), using its default")
                return fallback
            }
        }
        func gain(_ key: CodingKeys, _ fallback: Double, _ range: ClosedRange<Double>) -> Double {
            min(max(read(key, fallback), range.lowerBound), range.upperBound)
        }
        if c.contains(.interceptEnabled) { interceptEnabled = read(.interceptEnabled, false) }
        cursorSpeed = gain(.cursorSpeed, cursorSpeed, CalibrationSliderID.cursorSpeed.range)
        scrollSpeed = gain(.scrollSpeed, scrollSpeed, CalibrationSliderID.scrollSpeed.range)
        deadzone = gain(.deadzone, deadzone, CalibrationSliderID.deadzone.range)
        sniperScale = gain(.sniperScale, sniperScale, CalibrationSliderID.sniperScale.range)
        turboScale = gain(.turboScale, turboScale, CalibrationSliderID.turboScale.range)
        touchpadCursorEnabled = read(.touchpadCursorEnabled, touchpadCursorEnabled)
        touchpadSensitivity = gain(.touchpadSensitivity, touchpadSensitivity, CalibrationSliderID.touchpadSensitivity.range)
        touchpadSplitClickEnabled = read(.touchpadSplitClickEnabled, touchpadSplitClickEnabled)
        clickStabilizationEnabled = read(.clickStabilizationEnabled, clickStabilizationEnabled)
        invertScroll = read(.invertScroll, invertScroll)
        swapSticks = read(.swapSticks, swapSticks)
        hudClearedZenMode = read(.hudClearedZenMode, hudClearedZenMode)
        language = read(.language, .system)
        stageThemeID = read(.stageThemeID, StageThemePreset.constructRipple.rawValue)
        chordScrollStickMode = read(.chordScrollStickMode, .pinchZoom)
        fastChordScrollStickMode = read(.fastChordScrollStickMode, .variableScroll)
        autoYieldInGamesEnabled = read(.autoYieldInGamesEnabled, autoYieldInGamesEnabled)
        pausedAppBundleIDs = read(.pausedAppBundleIDs, pausedAppBundleIDs)
        allowedGameBundleIDs = read(.allowedGameBundleIDs, allowedGameBundleIDs)

        // Codable stores enum-keyed dictionaries as alternating keys and values.
        if c.contains(.bindings) {
            if var entries = try? c.nestedUnkeyedContainer(forKey: .bindings) {
                bindings.removeAll()
                var decodedKeys: Set<GamepadInputID> = []
                while !entries.isAtEnd {
                    let key = try entries.superDecoder()
                    guard !entries.isAtEnd else {
                        NSLog("Restpad: missing final binding")
                        break
                    }
                    let value = try entries.superDecoder()
                    guard let input = try? GamepadInputID(from: key) else { continue }
                    decodedKeys.insert(input)
                    if (try? RetiredDragLatch(from: value)) != nil {
                        bindings[input] = ButtonBinding.none
                    } else if let legacy = try? String(from: value) {
                        bindings[input] = Self.migrate(legacy) ?? Self.defaultBindings[input]
                    } else {
                        do { bindings[input] = try ButtonBinding(from: value) }
                        catch {
                            NSLog("Restpad: invalid binding for \(input.rawValue), using its default")
                            bindings[input] = Self.defaultBindings[input]
                        }
                    }
                }
                for splitKey in [GamepadInputID.touchpadLeft, .touchpadRight] where !decodedKeys.contains(splitKey) {
                    bindings[splitKey] = Self.defaultBindings[splitKey]
                }
            } else {
                NSLog("Restpad: invalid bindings list, using defaults")
            }
        }

        if c.contains(.chordBindings) {
            if var entries = try? c.nestedUnkeyedContainer(forKey: .chordBindings) {
                chordBindings.removeAll()
                while !entries.isAtEnd {
                    let key = try entries.superDecoder()
                    guard !entries.isAtEnd else {
                        NSLog("Restpad: missing final chord binding")
                        break
                    }
                    let value = try entries.superDecoder()
                    guard let input = try? GamepadInputID(from: key) else { continue }
                    if let decoded = try? ButtonBinding(from: value), !decoded.isUnbound {
                        chordBindings[input] = decoded
                    }
                }
            } else {
                NSLog("Restpad: invalid chordBindings list, using defaults")
            }
        }

        if c.contains(.fastChordBindings) {
            if var entries = try? c.nestedUnkeyedContainer(forKey: .fastChordBindings) {
                fastChordBindings.removeAll()
                while !entries.isAtEnd {
                    let key = try entries.superDecoder()
                    guard !entries.isAtEnd else {
                        NSLog("Restpad: missing final fast chord binding")
                        break
                    }
                    let value = try entries.superDecoder()
                    guard let input = try? GamepadInputID(from: key) else { continue }
                    if let decoded = try? ButtonBinding(from: value), !decoded.isUnbound {
                        fastChordBindings[input] = decoded
                    }
                }
            } else {
                NSLog("Restpad: invalid fastChordBindings list, using defaults")
            }
        }
    }

    private struct RetiredDragLatch: Decodable {
        let dragLatch: Empty
        struct Empty: Decodable {}
    }

    private static func migrate(_ action: String) -> ButtonBinding? {
        switch action {
        case "leftClick": .leftClick
        case "rightClick": .rightClick
        case "zoomIn": .zoomIn
        case "zoomOut": .zoomOut
        case "dragLatch": ButtonBinding.none
        case "sniperHold": .sniperHold
        case "turboHold": .turboHold
        case "toggleIntercept": .toggleIntercept
        case "missionControl": .missionControl
        case "centerCursor": .centerCursor
        case "none": ButtonBinding.none
        case "enterSend": .keyShortcut(KeyShortcut(keyCode: 0x24))
        case "backspace": .keyShortcut(KeyShortcut(keyCode: 0x33))
        case "cmdEnterSend": .keyShortcut(KeyShortcut(keyCode: 0x24, modifiersRaw: CGEventFlags.maskCommand.rawValue))
        case "copy": .keyShortcut(KeyShortcut(keyCode: 0x08, modifiersRaw: CGEventFlags.maskCommand.rawValue))
        case "paste": .keyShortcut(KeyShortcut(keyCode: 0x09, modifiersRaw: CGEventFlags.maskCommand.rawValue))
        case "undo": .keyShortcut(KeyShortcut(keyCode: 0x06, modifiersRaw: CGEventFlags.maskCommand.rawValue))
        case "switchApp": .keyShortcut(KeyShortcut(keyCode: 0x30, modifiersRaw: CGEventFlags.maskCommand.rawValue))
        default: nil
        }
    }

    public static func quantize(_ value: Double, step: Double = 0.01, range: ClosedRange<Double>) -> Double {
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        let quantized = (clamped / step).rounded() * step
        return min(max((quantized * 1000).rounded() / 1000, range.lowerBound), range.upperBound)
    }

    public mutating func stepSlider(_ id: CalibrationSliderID, by steps: Int) {
        let delta = Double(steps) * id.step
        switch id {
        case .cursorSpeed:
            cursorSpeed = Self.quantize(cursorSpeed + delta, step: id.step, range: id.range)
        case .scrollSpeed:
            scrollSpeed = Self.quantize(scrollSpeed + delta, step: id.step, range: id.range)
        case .sniperScale:
            sniperScale = Self.quantize(sniperScale + delta, step: id.step, range: id.range)
        case .turboScale:
            turboScale = Self.quantize(turboScale + delta, step: id.step, range: id.range)
        case .deadzone:
            deadzone = Self.quantize(deadzone + delta, step: id.step, range: id.range)
        case .touchpadSensitivity:
            touchpadSensitivity = Self.quantize(touchpadSensitivity + delta, step: id.step, range: id.range)
        }
    }

    public func binding(for input: GamepadInputID) -> ButtonBinding {
        bindings[input] ?? .none
    }

    public func triggers(for layer: BindingLayer) -> [GamepadInputID] {
        let target: ButtonBinding
        switch layer {
        case .primary: return []
        case .chord: target = .sniperHold
        case .fastChord: target = .turboHold
        }
        return GamepadInputID.activeCases(splitTouchpad: touchpadSplitClickEnabled).filter { binding(for: $0) == target }
    }

    public func hasTrigger(for layer: BindingLayer) -> Bool {
        !triggers(for: layer).isEmpty
    }

    public mutating func applySpeedPreset(_ preset: SpeedProfilePreset) {
        switch preset {
        case .precisionBaseTwoStageBoost:
            cursorSpeed = 0.35
            scrollSpeed = 0.32
            sniperScale = 2.20
            turboScale = 3.80
        case .balancedSplit:
            cursorSpeed = 0.80
            scrollSpeed = 0.70
            sniperScale = 0.32
            turboScale = 1.85
        case .fastBaseTwoStageSlow:
            cursorSpeed = 1.25
            scrollSpeed = 1.05
            sniperScale = 0.55
            turboScale = 0.25
        }
    }

    public var matchingSpeedPreset: SpeedProfilePreset? {
        if sniperScale > 1.005 && turboScale > 1.005 { return .precisionBaseTwoStageBoost }
        if sniperScale < 0.995 && turboScale < 0.995 { return .fastBaseTwoStageSlow }
        if (sniperScale < 0.995 && turboScale > 1.005) || (sniperScale > 1.005 && turboScale < 0.995) {
            return .balancedSplit
        }
        return nil
    }

    public func displayTitle(for binding: ButtonBinding, in lang: ResolvedLanguage = .zh) -> String {
        switch binding {
        case .sniperHold:
            if sniperScale > 1.005 { return lang.pick("一档提速", "Gear 1 Boost") }
            if sniperScale < 0.995 { return lang.pick("一档减速", "Gear 1 Slow") }
            return lang.pick("一档组合", "Gear 1 Layer")
        case .turboHold:
            if turboScale > 1.005 { return lang.pick("二档提速", "Gear 2 Boost") }
            if turboScale < 0.995 { return lang.pick("二档减速", "Gear 2 Slow") }
            return lang.pick("二档组合", "Gear 2 Layer")
        default:
            return binding.shortTitle(in: lang)
        }
    }

    public func gearSliderTitle(for layer: BindingLayer, in lang: ResolvedLanguage = .zh) -> String {
        switch layer {
        case .chord:
            if sniperScale > 1.005 { return lang.pick("一档倍率 · 提速", "Gear 1 · Boost") }
            if sniperScale < 0.995 { return lang.pick("一档倍率 · 减速", "Gear 1 · Slow") }
            return lang.pick("一档倍率 · 原速", "Gear 1 · 1.0×")
        case .fastChord:
            if turboScale > 1.005 { return lang.pick("二档倍率 · 提速", "Gear 2 · Boost") }
            if turboScale < 0.995 { return lang.pick("二档倍率 · 减速", "Gear 2 · Slow") }
            return lang.pick("二档倍率 · 原速", "Gear 2 · 1.0×")
        case .primary:
            return lang.pick("默认速度", "Base Speed")
        }
    }

    public func chordBinding(for input: GamepadInputID) -> ButtonBinding {
        guard binding(for: input).speedModifierLayer == nil else { return .none }
        return chordBindings[input] ?? .none
    }

    public func fastChordBinding(for input: GamepadInputID) -> ButtonBinding {
        guard binding(for: input).speedModifierLayer == nil else { return .none }
        return fastChordBindings[input] ?? .none
    }

    public func binding(for input: GamepadInputID, layer: BindingLayer) -> ButtonBinding {
        switch layer {
        case .primary: return binding(for: input)
        case .chord: return chordBinding(for: input)
        case .fastChord: return fastChordBinding(for: input)
        }
    }

    public func scrollStickMode(for layer: BindingLayer?) -> ScrollStickGearMode {
        switch layer {
        case .chord: return chordScrollStickMode
        case .fastChord: return fastChordScrollStickMode
        case .primary, nil: return .variableScroll
        }
    }

    public func shouldYield(for app: ExternalAppContext?) -> Bool {
        guard let app, !app.bundleID.isEmpty else { return false }
        if pausedAppBundleIDs.contains(app.bundleID) {
            return true
        }
        if autoYieldInGamesEnabled && app.isDetectedGame && !allowedGameBundleIDs.contains(app.bundleID) {
            return true
        }
        return false
    }

    public static func resolveConfigURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        bundleIdentifier: String? = Bundle.main.bundleIdentifier,
        supportDirectory: URL? = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
    ) -> URL {
        if let custom = environment["RESTPAD_CONFIG_PATH"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !custom.isEmpty {
            return URL(fileURLWithPath: custom)
        }
        let base = supportDirectory
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        let folder = (bundleIdentifier == "dev.openadam.restpad") ? "Restpad" : "Restpad-Dev"
        return base
            .appendingPathComponent(folder, isDirectory: true)
            .appendingPathComponent("config.json")
    }

    public static var defaultConfigURL: URL {
        resolveConfigURL()
    }

    public static func load(from url: URL = defaultConfigURL) -> RestpadConfig {
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(RestpadConfig.self, from: data)
        } catch CocoaError.fileReadNoSuchFile {
            return RestpadConfig()
        } catch is DecodingError {
            // Leave the source in place and keep a recoverable copy before any autosave.
            let backup = url.appendingPathExtension("invalid")
            let files = FileManager.default
            do {
                if !files.contentsEqual(atPath: url.path, andPath: backup.path) {
                    if files.fileExists(atPath: backup.path) {
                        try files.moveItem(at: backup, to: backup.appendingPathExtension(UUID().uuidString))
                    }
                    try files.copyItem(at: url, to: backup)
                }
                NSLog("Restpad: malformed settings preserved as \(backup.lastPathComponent), starting paused")
            } catch {
                NSLog("Restpad: could not back up malformed settings: \(error.localizedDescription)")
            }
        } catch {
            NSLog("Restpad: could not read settings: \(error.localizedDescription)")
        }
        return RestpadConfig(interceptEnabled: false)
    }

    public func save(to url: URL = defaultConfigURL) throws {
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(self)
        try data.write(to: url, options: .atomic)
    }
}

// MARK: - Frontmost Application & Game Auto-Yield Classifier

public struct ExternalAppContext: Equatable, Sendable {
    public var bundleID: String
    public var localizedName: String
    public var isDetectedGame: Bool

    public init(bundleID: String, localizedName: String, isDetectedGame: Bool) {
        self.bundleID = bundleID
        self.localizedName = localizedName
        self.isDetectedGame = isDetectedGame
    }

    private static let nonGameBundleIDs: Set<String> = [
        "com.apple.finder",
        "com.apple.safari",
        "com.apple.systempreferences",
        "com.apple.terminal",
        "com.apple.dt.xcode",
        "com.valvesoftware.steam",
    ]

    private static let knownGameBundlePrefixes: [String] = [
        "com.mihoyo.",
        "com.hoyoverse.",
        "io.playcover.",
        "com.valvesoftware.steam.app.",
        "org.openemu.",
        "org.ryujinx.",
        "org.dolphin-emu.",
        "org.ppsspp.",
        "com.retroarch.",
        "net.rpcs3.",
    ]

    public static func detectIsGame(
        bundleID: String,
        bundleURL: URL? = nil,
        infoDictionary: [String: Any]? = nil
    ) -> Bool {
        let id = bundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !id.isEmpty, !id.hasPrefix("dev.openadam.restpad"), !nonGameBundleIDs.contains(id) else {
            return false
        }
        if let cat = (infoDictionary?["LSApplicationCategoryType"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            if cat == "public.app-category.games" || (cat.hasPrefix("public.app-category.") && cat.hasSuffix("-games")) {
                return true
            }
        }
        if infoDictionary?["GCSupportedGameControllers"] != nil {
            return true
        }
        if let path = bundleURL?.path.lowercased() {
            if path.contains("/steam/steamapps/common/") || path.contains("/epic games/") || path.contains("/heroic/") {
                return true
            }
        }
        return knownGameBundlePrefixes.contains(where: { id.hasPrefix($0) })
    }
}

// MARK: - Live Hardware Telemetry

public struct LiveTelemetrySnapshot: Sendable, Equatable {
    public var connected: Bool
    public var controllerName: String
    public var transport: String
    public var leftStick: CGPoint
    public var rightStick: CGPoint
    public var l2Value: Double
    public var r2Value: Double
    public var touchpadActive: Bool
    public var touchpadPoint: CGPoint
    public var pressedInputs: Set<GamepadInputID>
    public var lastPressedInput: GamepadInputID?
    public var sniperMultiplier: Double
    public var activeModifierLayer: BindingLayer?

    public init(
        connected: Bool = false,
        controllerName: String = "DualSense Wireless Controller",
        transport: String = "STANDBY",
        leftStick: CGPoint = .zero,
        rightStick: CGPoint = .zero,
        l2Value: Double = 0,
        r2Value: Double = 0,
        touchpadActive: Bool = false,
        touchpadPoint: CGPoint = .zero,
        pressedInputs: Set<GamepadInputID> = [],
        lastPressedInput: GamepadInputID? = nil,
        sniperMultiplier: Double = 1.0,
        activeModifierLayer: BindingLayer? = nil
    ) {
        self.connected = connected
        self.controllerName = controllerName
        self.transport = transport
        self.leftStick = leftStick
        self.rightStick = rightStick
        self.l2Value = l2Value
        self.r2Value = r2Value
        self.touchpadActive = touchpadActive
        self.touchpadPoint = touchpadPoint
        self.pressedInputs = pressedInputs
        self.lastPressedInput = lastPressedInput ?? GamepadInputID.allCases.first(where: { pressedInputs.contains($0) })
        self.sniperMultiplier = sniperMultiplier
        self.activeModifierLayer = activeModifierLayer
    }
}
