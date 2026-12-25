import RestpadCore
import SwiftUI

// MARK: - Modal 1: Centered Pure-White Settings & Keymap Overview

struct SettingsModalView: View {
    @Environment(\.restpadLanguage) private var lang
    @ObservedObject var coordinator: DualSenseCoordinator
    @Binding var selectedTab: SettingsModalTab
    @Binding var recordingInput: GamepadInputID?
    @Binding var recordingLayer: BindingLayer
    @Binding var focusedSlider: CalibrationSliderID?
    @Binding var advancedExpanded: Bool
    var onPopoverProbeView: ((NSView?) -> Void)? = nil
    let onClose: () -> Void

    @State private var confirmResetArmed = false
    @State private var hoveredKeymapInput: GamepadInputID?
    @State private var undoBindingsSnapshot: (
        primary: [GamepadInputID: ButtonBinding],
        chord: [GamepadInputID: ButtonBinding],
        fastChord: [GamepadInputID: ButtonBinding]
    )?

    private var activeOpenLayer: BindingLayer {
        switch coordinator.telemetry.activeModifierLayer {
        case .chord: return .chord
        case .fastChord: return .fastChord
        case .primary, nil: return .primary
        }
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text(lang.pick("设置", "Settings"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(SpatialTheme.ink)

                    Spacer()

                    HStack(spacing: 0) {
                        tabButton(lang.pick("手感", "Feel"), tab: .calibration)
                        tabButton(lang.pick("键位", "Keymap"), tab: .keymap)
                    }
                    .background(Capsule().fill(SpatialTheme.cardSubtleFill))
                    .overlay(Capsule().strokeBorder(SpatialTheme.hairline, lineWidth: 1))

                    Button(action: onClose) {
                        SpatialIcon(kind: .close, size: 14, strokeWidth: 1.8)
                            .foregroundStyle(SpatialTheme.inkSecondary)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(SpatialTheme.cardSubtleFill))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .spatialTooltip(lang.pick("关闭  Esc", "Close  Esc"), edge: .bottom, anchor: .trailing)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(SpatialTheme.hairline).frame(height: 1)
                }

                if selectedTab == .calibration {
                    calibrationContent
                } else {
                    keymapContent
                }
            }

            // Single-layer in-modal recorder card (eliminates double-bordered native NSPopover frame)
            if selectedTab == .keymap, let editing = recordingInput {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(0.66))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.easeOut(duration: 0.16)) {
                            recordingInput = nil
                        }
                    }

                KeyRecorderPopover(
                    input: editing,
                    layer: $recordingLayer,
                    coordinator: coordinator,
                    onProbeView: onPopoverProbeView,
                    onSelectSibling: (DualSenseLayoutMap.shoulderSibling(for: editing) != nil || editing.isTouchpadInput) ? { sibling in
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
                            if coordinator.config.binding(for: sibling).speedModifierLayer != nil {
                                recordingLayer = .primary
                            }
                            recordingInput = sibling
                        }
                    } : nil,
                    onClose: {
                        withAnimation(.easeOut(duration: 0.16)) {
                            recordingInput = nil
                            recordingLayer = .primary
                        }
                    }
                )
                .id(editing)
                .transition(.scale(scale: 0.94).combined(with: .opacity))
                .zIndex(4)
            }
        }
        .frame(width: 540, height: 496)
    }

    private func tabButton(_ title: String, tab: SettingsModalTab) -> some View {
        let active = selectedTab == tab
        return Button {
            withAnimation(.easeOut(duration: 0.16)) {
                recordingInput = nil
                confirmResetArmed = false
                selectedTab = tab
            }
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? SpatialTheme.ink : SpatialTheme.inkSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(active ? Color.white : Color.clear)
                        .shadow(color: active ? Color.black.opacity(0.06) : .clear, radius: 3, y: 1)
                )
                .padding(.vertical, 3)
                .padding(.leading, CGFloat(tab == .calibration ? 3.0 : 1.5))
                .padding(.trailing, CGFloat(tab == .keymap ? 3.0 : 1.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var calibrationContent: some View {
        SnapshotScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 15) {
                // 1. Full-width Speed Profile Presets
                HStack(spacing: 0) {
                    let presets = SpeedProfilePreset.allCases
                    ForEach(Array(presets.enumerated()), id: \.element) { index, preset in
                        let active = coordinator.config.matchingSpeedPreset == preset
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) {
                                coordinator.config.applySpeedPreset(preset)
                            }
                        } label: {
                            Text(preset.title(in: lang))
                                .font(.system(size: 11, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? SpatialTheme.cobalt : SpatialTheme.inkSecondary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(active ? Color.white : Color.clear)
                                        .shadow(color: active ? Color.black.opacity(0.06) : .clear, radius: 2, y: 1)
                                )
                                .padding(.vertical, 3)
                                .padding(.leading, CGFloat(index == 0 ? 3.0 : 1.0))
                                .padding(.trailing, CGFloat(index == presets.count - 1 ? 3.0 : 1.0))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .spatialTooltip(
                            preset.tooltip(in: lang),
                            edge: .bottom,
                            anchor: index == 0 ? .leading : (index == presets.count - 1 ? .trailing : .center)
                        )
                    }
                }
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(SpatialTheme.cardSubtleFill))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(SpatialTheme.hairline, lineWidth: 1))

                // 2. Core 2x2 Speed Sliders (hover/focus-only +/- micro-steppers)
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 24) {
                        SpatialHairlineSlider(
                            title: lang.pick("默认光标", "Base Cursor"),
                            value: $coordinator.config.cursorSpeed,
                            range: CalibrationSliderID.cursorSpeed.range,
                            readout: String(format: "%.2f×", coordinator.config.cursorSpeed),
                            isFocused: focusedSlider == .cursorSpeed,
                            onFocus: { focusedSlider = .cursorSpeed }
                        )
                        SpatialHairlineSlider(
                            title: lang.pick("默认滚屏", "Base Scroll"),
                            value: $coordinator.config.scrollSpeed,
                            range: CalibrationSliderID.scrollSpeed.range,
                            readout: String(format: "%.2f×", coordinator.config.scrollSpeed),
                            isFocused: focusedSlider == .scrollSpeed,
                            onFocus: { focusedSlider = .scrollSpeed }
                        )
                    }

                    HStack(spacing: 24) {
                        SpatialHairlineSlider(
                            title: coordinator.config.gearSliderTitle(for: .chord, in: lang),
                            value: $coordinator.config.sniperScale,
                            range: CalibrationSliderID.sniperScale.range,
                            readout: String(format: "%.2f×", coordinator.config.sniperScale),
                            accent: SpatialTheme.amber,
                            isFocused: focusedSlider == .sniperScale,
                            onFocus: { focusedSlider = .sniperScale }
                        )
                        SpatialHairlineSlider(
                            title: coordinator.config.gearSliderTitle(for: .fastChord, in: lang),
                            value: $coordinator.config.turboScale,
                            range: CalibrationSliderID.turboScale.range,
                            readout: String(format: "%.2f×", coordinator.config.turboScale),
                            accent: SpatialTheme.violet,
                            isFocused: focusedSlider == .turboScale,
                            onFocus: { focusedSlider = .turboScale }
                        )
                    }

                    // 3. Inline Icon-First Gear Scroll-Stick Mode Pills aligned beneath Gear 1 & Gear 2
                    HStack(spacing: 24) {
                        gearStickModeRow(
                            label: lang.pick("一档滚屏杆", "Gear 1 Stick"),
                            selection: $coordinator.config.chordScrollStickMode,
                            accent: SpatialTheme.amber
                        )
                        gearStickModeRow(
                            label: lang.pick("二档滚屏杆", "Gear 2 Stick"),
                            selection: $coordinator.config.fastChordScrollStickMode,
                            accent: SpatialTheme.violet
                        )
                    }
                    .padding(.top, 2)
                }

                Rectangle().fill(SpatialTheme.hairline).frame(height: 1)

                // 4. Direct Zero-Subtitle Spatial Segmented Choices + Language
                VStack(spacing: 11) {
                    binarySegmentedRow(
                        title: lang.pick("摇杆分工", "Stick Layout"),
                        leftTitle: lang.pick("左光标 · 右滚屏", "L Cursor · R Scroll"),
                        rightTitle: lang.pick("右光标 · 左滚屏", "R Cursor · L Scroll"),
                        isRightSelected: $coordinator.config.swapSticks
                    )
                    binarySegmentedRow(
                        title: lang.pick("滚屏方向", "Scroll Direction"),
                        leftTitle: lang.pick("自然推页", "Natural"),
                        rightTitle: lang.pick("传统滚轮", "Standard"),
                        isRightSelected: $coordinator.config.invertScroll
                    )
                    languageSegmentedRow
                }

                Rectangle().fill(SpatialTheme.hairline).frame(height: 1)

                // 5. Collapsible Low-Frequency Hardware Calibration
                VStack(alignment: .leading, spacing: 12) {
                    Button {
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
                            advancedExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(lang.pick("高级微调", "Fine Tuning"))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(SpatialTheme.inkSecondary)
                            Text(lang.pick("死区 · 触控板 · 防抖", "Deadzone · Touchpad · Stabilize"))
                                .font(.system(size: 11))
                                .foregroundStyle(SpatialTheme.inkMuted)
                            Spacer()
                            SpatialIcon(kind: .chevronLeft, size: 12, strokeWidth: 1.85)
                                .foregroundStyle(SpatialTheme.inkMuted)
                                .rotationEffect(.degrees(advancedExpanded ? -90 : 180))
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if advancedExpanded {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 24) {
                                SpatialHairlineSlider(
                                    title: lang.pick("摇杆死区", "Stick Deadzone"),
                                    value: $coordinator.config.deadzone,
                                    range: CalibrationSliderID.deadzone.range,
                                    readout: String(format: "%.0f%%", coordinator.config.deadzone * 100),
                                    isFocused: focusedSlider == .deadzone,
                                    onFocus: { focusedSlider = .deadzone }
                                )
                                SpatialHairlineSlider(
                                    title: lang.pick("触控板灵敏度", "Touchpad Speed"),
                                    value: $coordinator.config.touchpadSensitivity,
                                    range: CalibrationSliderID.touchpadSensitivity.range,
                                    readout: String(format: "%.2f×", coordinator.config.touchpadSensitivity),
                                    isFocused: focusedSlider == .touchpadSensitivity,
                                    onFocus: { focusedSlider = .touchpadSensitivity }
                                )
                            }

                            VStack(spacing: 7) {
                                compactToggleRow(
                                    title: lang.pick("中间触控板轻划微调光标", "Touchpad swipe nudges cursor"),
                                    isOn: $coordinator.config.touchpadCursorEnabled
                                )
                                compactToggleRow(
                                    title: lang.pick("触控板左右分区按下", "Split touchpad left & right click"),
                                    isOn: $coordinator.config.touchpadSplitClickEnabled
                                )
                                compactToggleRow(
                                    title: lang.pick("点击瞬间防抖锁稳", "Stabilize cursor on click"),
                                    isOn: $coordinator.config.clickStabilizationEnabled
                                )
                                compactToggleRow(
                                    title: lang.pick("进入游戏自动让出手柄", "Auto-yield controller in games"),
                                    isOn: $coordinator.config.autoYieldInGamesEnabled
                                )
                                let overrideCount = coordinator.config.pausedAppBundleIDs.count
                                    + coordinator.config.allowedGameBundleIDs.count
                                if overrideCount > 0 {
                                    HStack(spacing: 8) {
                                        Text(lang.pick("已记住 \(overrideCount) 个应用暂停例外", "\(overrideCount) per-app pause override(s)"))
                                            .font(.system(size: 11, weight: .regular))
                                            .foregroundStyle(SpatialTheme.inkMuted)
                                        Spacer()
                                        Button {
                                            coordinator.clearAppPauseOverrides()
                                        } label: {
                                            Text(lang.pick("清空", "Reset"))
                                                .font(.system(size: 10.5, weight: .medium))
                                                .foregroundStyle(SpatialTheme.inkSecondary)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(Capsule().fill(SpatialTheme.cardSubtleFill))
                                                .overlay(Capsule().strokeBorder(SpatialTheme.hairline, lineWidth: 0.9))
                                                .contentShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.top, 2)
                                }
                            }
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
        }
    }

    private func gearStickModeIcon(_ mode: ScrollStickGearMode) -> SpatialGlyphKind {
        switch mode {
        case .pinchZoom: return .zoomIn
        case .variableScroll: return .moveVertical
        case .commandWheel: return .command
        }
    }

    private func gearStickModeRow(
        label: String,
        selection: Binding<ScrollStickGearMode>,
        accent: Color
    ) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(SpatialTheme.inkMuted)
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 2)
            HStack(spacing: 0) {
                let modes = ScrollStickGearMode.allCases
                ForEach(Array(modes.enumerated()), id: \.element) { index, mode in
                    let active = (selection.wrappedValue == mode)
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            selection.wrappedValue = mode
                        }
                    } label: {
                        SpatialIcon(kind: gearStickModeIcon(mode), size: 12.5, strokeWidth: active ? 2.0 : 1.75)
                            .foregroundStyle(active ? accent : SpatialTheme.inkSecondary)
                            .frame(width: 28, height: 20)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(active ? Color.white : Color.clear)
                                    .shadow(color: active ? Color.black.opacity(0.06) : .clear, radius: 1.5, y: 0.5)
                            )
                            .padding(.vertical, 2)
                            .padding(.leading, CGFloat(index == 0 ? 2.0 : 1.0))
                            .padding(.trailing, CGFloat(index == modes.count - 1 ? 2.0 : 1.0))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .spatialTooltip(
                        mode.tooltipTitle(in: lang),
                        edge: .top,
                        anchor: index == modes.count - 1 ? .trailing : .center
                    )
                }
            }
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(SpatialTheme.cardSubtleFill))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(SpatialTheme.hairline, lineWidth: 1))
        }
        .frame(maxWidth: .infinity)
    }

    private var languageSegmentedRow: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                SpatialIcon(kind: .globe, size: 13, strokeWidth: 1.75)
                    .foregroundStyle(SpatialTheme.inkMuted)
                Text(lang.pick("界面语言", "Language"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(SpatialTheme.ink)
            }
            Spacer()
            HStack(spacing: 0) {
                let options = AppLanguage.allCases
                ForEach(Array(options.enumerated()), id: \.element) { index, option in
                    let active = coordinator.config.language == option
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            coordinator.config.language = option
                        }
                    } label: {
                        Text(option.optionTitle(in: lang))
                            .font(.system(size: 11, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? SpatialTheme.ink : SpatialTheme.inkSecondary)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(active ? Color.white : Color.clear)
                                    .shadow(color: active ? Color.black.opacity(0.06) : .clear, radius: 2, y: 1)
                            )
                            .padding(.vertical, 2.5)
                            .padding(.leading, CGFloat(index == 0 ? 2.5 : 1.0))
                            .padding(.trailing, CGFloat(index == options.count - 1 ? 2.5 : 1.0))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(SpatialTheme.cardSubtleFill))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(SpatialTheme.hairline, lineWidth: 1))
        }
    }

    private func binarySegmentedRow(
        title: String,
        leftTitle: String,
        rightTitle: String,
        isRightSelected: Binding<Bool>
    ) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(SpatialTheme.ink)
            Spacer()
            HStack(spacing: 0) {
                segmentPill(title: leftTitle, active: !isRightSelected.wrappedValue, isLeading: true) {
                    withAnimation(.easeOut(duration: 0.15)) { isRightSelected.wrappedValue = false }
                }
                segmentPill(title: rightTitle, active: isRightSelected.wrappedValue, isLeading: false) {
                    withAnimation(.easeOut(duration: 0.15)) { isRightSelected.wrappedValue = true }
                }
            }
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(SpatialTheme.cardSubtleFill))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(SpatialTheme.hairline, lineWidth: 1))
        }
    }

    private func segmentPill(title: String, active: Bool, isLeading: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? SpatialTheme.ink : SpatialTheme.inkSecondary)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 11)
                .padding(.vertical, 4.5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(active ? Color.white : Color.clear)
                        .shadow(color: active ? Color.black.opacity(0.06) : .clear, radius: 2, y: 1)
                )
                .padding(.vertical, 2.5)
                .padding(.leading, CGFloat(isLeading ? 2.5 : 1.0))
                .padding(.trailing, CGFloat(isLeading ? 1.0 : 2.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func compactToggleRow(title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(SpatialTheme.ink)
            Spacer()
            SpatialSwitch(isOn: isOn, accent: SpatialTheme.cobalt)
        }
    }

    private var keymapSections: [(title: String, inputs: [GamepadInputID])] {
        let touchInputs: [GamepadInputID] = coordinator.config.touchpadSplitClickEnabled
            ? [.touchpadLeft, .touchpadRight]
            : [.touchpadPress]
        return [
            (lang.pick("肩键与触控", "Shoulders & Touchpad"), [.l2Press, .r2Press, .l1, .r1] + touchInputs),
            (lang.pick("右侧动作与系统", "Face & System"), [.triangle, .circle, .cross, .square, .create, .options, .ps]),
            (lang.pick("左侧方向与摇杆", "D-Pad & Sticks"), [.dpadUp, .dpadDown, .dpadLeft, .dpadRight, .l3, .r3]),
        ]
    }

    private var keymapContent: some View {
        let isDefault = coordinator.config.bindings == RestpadConfig.defaultBindings
            && coordinator.config.chordBindings == RestpadConfig.defaultChordBindings
            && coordinator.config.fastChordBindings.isEmpty
        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(lang.pick("点任意键录入；橙色为一档，紫色为二档", "Click any key to bind · Orange = Gear 1, Violet = Gear 2"))
                    .font(.system(size: 11))
                    .foregroundStyle(SpatialTheme.inkMuted)
                    .lineLimit(1)
                Spacer()
                if confirmResetArmed {
                    SpatialPillButton(title: lang.pick("确认", "Confirm"), icon: .check, accent: SpatialTheme.coral, emphasized: true) {
                        withAnimation(.easeOut(duration: 0.16)) {
                            undoBindingsSnapshot = (
                                coordinator.config.bindings,
                                coordinator.config.chordBindings,
                                coordinator.config.fastChordBindings
                            )
                            coordinator.resetDefaultBindings()
                            confirmResetArmed = false
                        }
                    }
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            confirmResetArmed = false
                        }
                    } label: {
                        SpatialIcon(kind: .close, size: 12.5, strokeWidth: 1.85)
                            .foregroundStyle(SpatialTheme.inkSecondary)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(SpatialTheme.cardSubtleFill))
                            .overlay(Circle().strokeBorder(SpatialTheme.hairline, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .spatialTooltip(lang.pick("取消", "Cancel"), edge: .bottom, anchor: .trailing)
                } else if let snapshot = undoBindingsSnapshot {
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            var next = coordinator.config
                            next.bindings = snapshot.primary
                            next.chordBindings = snapshot.chord
                            next.fastChordBindings = snapshot.fastChord
                            coordinator.config = next
                            undoBindingsSnapshot = nil
                        }
                    } label: {
                        SpatialIcon(kind: .undo2, size: 13, strokeWidth: 1.85)
                            .foregroundStyle(SpatialTheme.cobalt)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(SpatialTheme.cobaltSoft))
                            .overlay(Circle().strokeBorder(SpatialTheme.cobalt.opacity(0.32), lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .spatialTooltip(lang.pick("撤回刚才的重置", "Undo Reset"), edge: .bottom, anchor: .trailing)
                } else {
                    Button {
                        guard !isDefault else { return }
                        withAnimation(.easeOut(duration: 0.14)) {
                            confirmResetArmed = true
                        }
                    } label: {
                        SpatialIcon(kind: .reset, size: 13, strokeWidth: 1.85)
                            .foregroundStyle(isDefault ? SpatialTheme.inkMuted : SpatialTheme.inkSecondary)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(SpatialTheme.cardSubtleFill))
                            .overlay(Circle().strokeBorder(SpatialTheme.hairline, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .opacity(isDefault ? 0.50 : 1.0)
                    .disabled(isDefault)
                    .spatialTooltip(
                        isDefault ? lang.pick("当前为默认键位", "Already Using Defaults") : lang.pick("恢复默认键位", "Reset Default Bindings"),
                        edge: .bottom,
                        anchor: .trailing
                    )
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 11)
            .padding(.bottom, 8)

            SnapshotScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(keymapSections, id: \.title) { section in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(section.title)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(SpatialTheme.inkMuted)
                                .padding(.horizontal, 6)

                            LazyVGrid(
                                columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)],
                                spacing: 1
                            ) {
                                ForEach(section.inputs) { input in
                                    keymapRow(for: input)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
        }
    }

    private func keymapRow(for input: GamepadInputID) -> some View {
        let binding = coordinator.config.binding(for: input)
        let slowChord = coordinator.config.chordBinding(for: input)
        let fastChord = coordinator.config.fastChordBinding(for: input)
        let isPressed = coordinator.telemetry.pressedInputs.contains(input)
        let isEditing = (recordingInput == input)
        let isHovered = (hoveredKeymapInput == input)
        let highlight = isPressed || isEditing

        let primaryColor: Color = binding == .sniperHold ? SpatialTheme.amber
            : binding == .turboHold ? SpatialTheme.violet
            : (binding.isUnbound ? SpatialTheme.inkMuted : SpatialTheme.ink)
        let hasChordPills = !slowChord.isUnbound || !fastChord.isUnbound

        return HStack(spacing: 4) {
            Button {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                    confirmResetArmed = false
                    recordingLayer = binding.speedModifierLayer == nil ? activeOpenLayer : .primary
                    recordingInput = input
                }
            } label: {
                HStack(spacing: 8) {
                    GamepadKeyGlyphView(input: input, accent: highlight ? SpatialTheme.cobalt : SpatialTheme.inkSecondary)
                        .lineLimit(1)
                        .frame(width: 50, alignment: .leading)

                    Text(coordinator.config.displayTitle(for: binding, in: lang))
                        .font(.system(size: 11.5, weight: highlight ? .semibold : .medium, design: binding.isKeyboardBinding ? .rounded : .default))
                        .foregroundStyle(primaryColor)
                        .lineLimit(1)

                    Spacer(minLength: 0)
                }
                .padding(.leading, 8)
                .padding(.trailing, hasChordPills ? 4 : 8)
                .padding(.vertical, 5.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !slowChord.isUnbound {
                layerCapsule(slowChord.shortTitle(in: lang), accent: SpatialTheme.amber, fill: SpatialTheme.amberSoft) {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                        confirmResetArmed = false
                        recordingLayer = .chord
                        recordingInput = input
                    }
                }
            }
            if !fastChord.isUnbound {
                layerCapsule(fastChord.shortTitle(in: lang), accent: SpatialTheme.violet, fill: SpatialTheme.violetSoft) {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                        confirmResetArmed = false
                        recordingLayer = .fastChord
                        recordingInput = input
                    }
                }
            }
        }
        .padding(.trailing, hasChordPills ? 6 : 0)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(highlight ? SpatialTheme.cobaltSoft : (isHovered ? SpatialTheme.cardSubtleFill : Color.clear))
        )
        .overlay(alignment: .bottom) {
            if !highlight && !isHovered {
                Rectangle()
                    .fill(SpatialTheme.hairline.opacity(0.6))
                    .frame(height: 0.75)
                    .padding(.horizontal, 6)
            }
        }
        .onHover { isOver in
            if isOver { hoveredKeymapInput = input }
            else if hoveredKeymapInput == input { hoveredKeymapInput = nil }
        }
    }

    private func layerCapsule(_ text: String, accent: Color, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(accent)
                .lineLimit(1)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(fill))
                .padding(.vertical, 3)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Modal 2: Zero-Manual Bluetooth Wireless Wizard

struct BluetoothWizardModalView: View {
    @Environment(\.restpadLanguage) private var lang
    @ObservedObject var coordinator: DualSenseCoordinator
    @ObservedObject var bluetooth: BluetoothCoordinator
    @State private var forceFreshPairMode = false
    let onClose: () -> Void

    private var hasKnownPair: Bool {
        bluetooth.status.pairedControllerAddress != nil && !forceFreshPairMode
    }

    private var highlightedKeys: Set<GamepadInputID> {
        if bluetooth.status.isBluetoothConnected {
            return []
        }
        return hasKnownPair ? [.ps] : [.create, .ps]
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 7) {
                    SpatialIcon(kind: .bluetooth, size: 15, strokeWidth: 1.8)
                        .foregroundStyle(SpatialTheme.cobalt)
                    Text(lang.pick("蓝牙无线连接", "Bluetooth Wireless"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(SpatialTheme.ink)
                }
                Spacer()
                Button(action: onClose) {
                    SpatialIcon(kind: .close, size: 14, strokeWidth: 1.8)
                        .foregroundStyle(SpatialTheme.inkSecondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(SpatialTheme.cardSubtleFill))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .spatialTooltip(lang.pick("关闭  Esc", "Close  Esc"), edge: .bottom, anchor: .trailing)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .overlay(alignment: .bottom) {
                Rectangle().fill(SpatialTheme.hairline).frame(height: 1)
            }

            VStack(spacing: 16) {
                DualSenseStageView(
                    telemetry: LiveTelemetrySnapshot(connected: true, transport: bluetooth.status.isBluetoothConnected ? "Bluetooth" : "USB"),
                    config: coordinator.config,
                    highlightedInputs: highlightedKeys,
                    interactive: false,
                    enableParallax: false
                )
                .frame(height: 176)

                if bluetooth.status.isBluetoothConnected {
                    VStack(spacing: 6) {
                        HStack(spacing: 8) {
                            SpatialIcon(kind: .shieldCheck, size: 16, strokeWidth: 1.85)
                                .foregroundStyle(SpatialTheme.emerald)
                            Text(lang.pick("已通过蓝牙无线连接", "Connected Over Bluetooth"))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(SpatialTheme.emerald)
                        }
                        Text(lang.pick(
                            "提示：索尼手柄固件仅在插 USB 数据线时开放内置麦克风；纯蓝牙模式下语音输入请配合 AirPods 或外置麦使用。",
                            "Note: DualSense exposes its built-in microphone over USB only; over Bluetooth, use AirPods or an external mic."
                        ))
                            .font(.system(size: 11))
                            .foregroundStyle(SpatialTheme.inkSecondary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(2)
                    }

                    SpatialPillButton(title: lang.pick("完成", "Done"), accent: SpatialTheme.emerald, solid: true) {
                        onClose()
                    }
                } else if hasKnownPair {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Circle().fill(SpatialTheme.emerald).frame(width: 6, height: 6)
                            let macTail = BluetoothCoordinator.maskedAddress(bluetooth.status.pairedControllerAddress) ?? "DualSense"
                            Text(lang.pick("已检测到本机配对记录（\(macTail)）", "Known Pairing Detected (\(macTail))"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(SpatialTheme.emerald)
                        }
                        stepRow("1", lang.pick(
                            "拔掉手柄上的 USB 数据线（插线时手柄会自动关闭蓝牙；如需使用手柄内置麦克风则保持插线）",
                            "Unplug USB from your DualSense (USB disables Bluetooth; keep USB plugged in if you need the controller mic)."
                        ))
                        stepRow("2", lang.pick(
                            "按一下图中蓝色高亮的「PS 徽标键」，Restpad 会在后台自动连上",
                            "Press the highlighted PS button — Restpad reconnects automatically in the background."
                        ))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(SpatialTheme.cardSubtleFill))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(SpatialTheme.hairline, lineWidth: 1))

                    HStack(spacing: 10) {
                        SpatialPillButton(title: lang.pick("发起后台蓝牙握手", "Reconnect Now"), icon: .bluetooth, accent: SpatialTheme.cobalt, solid: true) {
                            bluetooth.beginAutoReconnectKnownController()
                        }
                        SpatialPillButton(title: lang.pick("进入 3 秒重新配对", "Pair Fresh (3s)"), accent: SpatialTheme.inkSecondary) {
                            forceFreshPairMode = true
                            bluetooth.startZeroManualPairingScan()
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        stepRow("1", lang.pick("拔掉手柄上的 USB 数据线", "Unplug the USB cable from your DualSense."))
                        stepRow("2", lang.pick(
                            "同时按住图中发光的「左上角 Create 键 + 正中 PS 键」3 秒直到蓝灯双闪",
                            "Hold the highlighted Create + PS buttons for 3s until the light bar double-blinks blue."
                        ))
                        if bluetooth.status.phase != .standbyUnplugged && bluetooth.status.phase != .usbPluggedNeverPaired {
                            Text(bluetooth.status.localizedDetail(in: lang))
                                .font(.system(size: 11))
                                .foregroundStyle(SpatialTheme.cobalt)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(SpatialTheme.cardSubtleFill))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(SpatialTheme.hairline, lineWidth: 1))

                    HStack(spacing: 10) {
                        SpatialPillButton(title: lang.pick("自动扫描并配对", "Scan & Pair"), icon: .bluetooth, accent: SpatialTheme.cobalt, solid: true) {
                            bluetooth.startZeroManualPairingScan()
                        }
                        SpatialPillButton(title: lang.pick("打开系统蓝牙列表", "System Bluetooth"), accent: SpatialTheme.inkSecondary) {
                            bluetooth.openSystemBluetoothSettings()
                        }
                    }
                }
            }
            .padding(20)
        }
        .frame(width: 500)
        .onAppear {
            bluetooth.refreshPairedDevices(
                isUSBConnected: coordinator.telemetry.connected && coordinator.telemetry.transport == "USB",
                isBTConnected: coordinator.telemetry.connected && coordinator.telemetry.transport == "Bluetooth"
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            bluetooth.refreshPairedDevices(
                isUSBConnected: coordinator.telemetry.connected && coordinator.telemetry.transport == "USB",
                isBTConnected: coordinator.telemetry.connected && coordinator.telemetry.transport == "Bluetooth"
            )
        }
    }

    private func stepRow(_ num: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(num)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white)
                .frame(width: 17, height: 17)
                .background(Circle().fill(SpatialTheme.cobalt))
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(SpatialTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Modal 3: Serene Spatial Magnetic Authorization Bridge

struct AccessibilityPromptModalView: View {
    @Environment(\.restpadLanguage) private var lang
    @ObservedObject var coordinator: DualSenseCoordinator
    var animateMotion: Bool = true
    let onDismiss: () -> Void

    @State private var isDraggingTile = false

    var body: some View {
        Group {
            if animateMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    cardBody(phase: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                cardBody(phase: 0.55)
            }
        }
    }

    private func cardBody(phase: TimeInterval) -> some View {
        let pulse = 0.5 + 0.5 * sin(phase * 2.2)

        return ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                // Hero Visual Anchor: Kinetic Magnetic Bridge (Restpad Tile -> System Control Slot)
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [
                                    SpatialTheme.cobalt.opacity(0.065),
                                    Color(red: 0.968, green: 0.980, blue: 0.996),
                                ],
                                center: UnitPoint(x: 0.68, y: 0.5),
                                startRadius: 12,
                                endRadius: 168
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(SpatialTheme.hairline.opacity(0.9), lineWidth: 1)
                        )

                    HStack(spacing: 22) {
                        // Left Target: Calm Frosted System Accessibility Slot
                        VStack(spacing: 7) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.white)
                                    .frame(width: 56, height: 56)
                                    .shadow(color: SpatialTheme.cardShadow, radius: 12, y: 5)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .strokeBorder(SpatialTheme.cobalt.opacity(0.18 + 0.14 * pulse), style: StrokeStyle(lineWidth: 1.1, dash: [4, 3]))
                                    )

                                // Minimalist illuminated system toggle glyph
                                ZStack(alignment: .trailing) {
                                    Capsule()
                                        .fill(SpatialTheme.cobalt.opacity(0.88))
                                        .frame(width: 28, height: 15)
                                    Circle()
                                        .fill(Color.white)
                                        .frame(width: 11, height: 11)
                                        .padding(2)
                                }
                            }
                            Text(lang.pick("系统设置列表", "Accessibility List"))
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(SpatialTheme.inkMuted)
                        }

                        // Center Flowing Light Dots guiding right -> left
                        HStack(spacing: 7) {
                            ForEach(0..<4, id: \.self) { index in
                                let wave = dotWave(phase: phase, reverseIndex: 3 - index)
                                Circle()
                                    .fill(SpatialTheme.cobalt.opacity(0.18 + 0.72 * wave))
                                    .frame(width: 4.5 + 1.5 * wave, height: 4.5 + 1.5 * wave)
                            }
                        }
                        .offset(y: -9)

                        // Right Anchor: Live Draggable Sapphire Restpad Token
                        VStack(spacing: 7) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(SpatialTheme.cobalt.opacity(0.08 + 0.06 * pulse))
                                    .frame(width: 64, height: 64)

                                Image(nsImage: RestpadBrandIcon.image)
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: 52, height: 52)
                                    .shadow(color: SpatialTheme.cobalt.opacity(0.24), radius: 12, y: 5)
                                    .scaleEffect(isDraggingTile ? 0.93 : 1.0)

                                AppBundleDragView { dragging in
                                    withAnimation(.easeOut(duration: 0.14)) {
                                        isDraggingTile = dragging
                                    }
                                }
                                .frame(width: 64, height: 64)
                            }
                            Text("Restpad")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(SpatialTheme.inkSecondary)
                        }
                    }
                    .padding(.horizontal, 24)
                }
                .frame(height: 124)

                // Centered Calm Typography
                VStack(spacing: 7) {
                    Text(lang.pick("连接全局桌面控制", "Enable Desktop Control"))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(SpatialTheme.ink)

                    Text(lang.pick(
                        "打开系统设置并唤出顶层悬浮窗，将 Restpad 拖入列表即可接通",
                        "Open System Settings with a floating helper, then drop Restpad into the Accessibility list."
                    ))
                        .font(.system(size: 12))
                        .foregroundStyle(SpatialTheme.inkSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                }
                .padding(.top, 22)
                .padding(.horizontal, 12)

                // Centered Primary Pill + Subtle Dismiss Whisper
                VStack(spacing: 11) {
                    Button {
                        coordinator.requestAccessibilityPermission()
                        onDismiss()
                    } label: {
                        HStack(spacing: 7) {
                            SpatialIcon(kind: .shieldCheck, size: 15, strokeWidth: 1.85)
                                .foregroundStyle(Color.white)
                            Text(lang.pick("打开设置并唤出拖拽浮窗", "Open Settings & Floating Guide"))
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Color.white)
                        }
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .fill(SpatialTheme.cobalt)
                                .shadow(color: SpatialTheme.cobalt.opacity(0.26), radius: 14, y: 6)
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button(action: onDismiss) {
                        Text(lang.pick("先看手柄界面", "Explore Stage First"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(SpatialTheme.inkMuted)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 22)
            }
            .padding(.horizontal, 28)
            .padding(.top, 46)
            .padding(.bottom, 26)

            Button(action: onDismiss) {
                SpatialIcon(kind: .close, size: 14, strokeWidth: 1.8)
                    .foregroundStyle(SpatialTheme.inkMuted)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(SpatialTheme.cardSubtleFill))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .padding(.top, 12)
            .padding(.trailing, 14)
        }
        .frame(width: 444)
    }

    private func dotWave(phase: TimeInterval, reverseIndex: Int) -> Double {
        let t = (phase * 1.35 - Double(reverseIndex) * 0.16).truncatingRemainder(dividingBy: 1.0)
        let norm = t < 0 ? t + 1.0 : t
        return max(0, sin(norm * .pi))
    }
}
