import AppKit
import RestpadCore
import SwiftUI

struct CockpitWindowView: View {
    @ObservedObject var coordinator: DualSenseCoordinator
    @ObservedObject var bluetooth: BluetoothCoordinator
    @Bindable var presentation: CockpitPresentation
    private let demoRipples: [StageRipple]
    private let demoRippleTime: TimeInterval?
    private let demoParallaxOffset: CGPoint?

    @State private var dismissedInitialAXPrompt = false
    @State private var windowParallaxOffset: CGPoint = .zero
    @State private var probeBox = WindowProbeBox()
    @State private var availableThemes: [ResolvedStageTheme] = StageThemeCatalog.loadThemes()
    @State private var activeRipples: [StageRipple] = []
    @State private var lastRippleSpawnTime: TimeInterval = 0
    @State private var themeWatcher = StageThemeDirectoryWatcher()

    init(
        coordinator: DualSenseCoordinator,
        presentation: CockpitPresentation = .init(),
        demoRipples: [StageRipple] = [],
        demoRippleTime: TimeInterval? = nil,
        demoParallaxOffset: CGPoint? = nil
    ) {
        self.coordinator = coordinator
        self.bluetooth = coordinator.bluetooth
        self.presentation = presentation
        self.demoRipples = demoRipples
        self.demoRippleTime = demoRippleTime
        self.demoParallaxOffset = demoParallaxOffset
    }

    private var activeParallax: CGPoint { demoParallaxOffset ?? windowParallaxOffset }

    private var isZenCleared: Bool {
        coordinator.config.hudClearedZenMode
    }

    private var activeChordLayer: BindingLayer {
        coordinator.telemetry.activeModifierLayer ?? .primary
    }

    private var resolvedTheme: ResolvedStageTheme {
        StageThemeCatalog.resolve(id: coordinator.config.stageThemeID, in: availableThemes)
    }

    private var lang: ResolvedLanguage {
        coordinator.config.language.resolved()
    }

    private var displayedRipples: [StageRipple] {
        demoRippleTime != nil ? demoRipples : activeRipples
    }

    var body: some View {
        ZStack {
            // Pure-white serene spatial stage (blurs smoothly beneath centered modals)
            ZStack {
                // Dominant Central 3D-Parallax PS5 DualSense Sculptural Stage (comfortable breathing scale)
                GeometryReader { geo in
                    let stageW = min(geo.size.width * 0.46, 500)
                    let stageH = stageW / CGFloat(DualSenseLayoutMap.aspectRatio)
                    let stageOrigin = CGPoint(
                        x: (geo.size.width - stageW) * 0.5,
                        y: (geo.size.height - stageH) * 0.5 - 4
                    )
                    let stageRect = CGRect(origin: stageOrigin, size: CGSize(width: stageW, height: stageH))
                    let parallaxEnabled = demoParallaxOffset != nil || (
                        presentation.recordingInput == nil
                        && presentation.modal == nil
                        && !presentation.feelExpanded
                    )

                    ZStack {
                        CanvasBackgroundView { tapPoint in
                            dismissTransientPopovers()
                            if presentation.modal == nil {
                                let unit = UnitPoint(
                                    x: min(max(tapPoint.x / max(1, geo.size.width), 0), 1),
                                    y: min(max(tapPoint.y / max(1, geo.size.height), 0), 1)
                                )
                                spawnRipple(at: unit)
                            }
                        }
                        .ignoresSafeArea()

                        StageBackdropView(
                            theme: resolvedTheme,
                            telemetry: coordinator.telemetry,
                            parallaxOffset: activeParallax,
                            enableParallax: parallaxEnabled,
                            stageFrame: stageRect,
                            ripples: displayedRipples,
                            fixedRippleTime: demoRippleTime
                        )

                        DualSenseStageView(
                            telemetry: coordinator.telemetry,
                            config: coordinator.config,
                            selectedInput: presentation.recordingInput,
                            interactive: presentation.modal == nil,
                            enableParallax: parallaxEnabled,
                            showPrismaticRimLight: resolvedTheme.preset == .causticPrism,
                            externalParallaxOffset: activeParallax,
                            onStageProbeView: { probeBox.stageView = $0 },
                            onSelectInput: { input in
                                if let input {
                                    spawnRipple(for: input, stage: stageRect, in: geo.size)
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                                        let targetLayer: BindingLayer = coordinator.config.binding(for: input).speedModifierLayer == nil
                                            ? activeChordLayer : .primary
                                        presentation.select(input, layer: targetLayer)
                                    }
                                } else {
                                    dismissTransientPopovers()
                                }
                            }
                        )
                        .frame(width: stageW, height: stageH)
                        .position(x: geo.size.width * 0.5, y: geo.size.height * 0.5 - 4)

                        StageForegroundView(
                            theme: resolvedTheme,
                            telemetry: coordinator.telemetry,
                            parallaxOffset: activeParallax,
                            enableParallax: parallaxEnabled,
                            stageFrame: stageRect
                        )

                        // In-place Floating Shortcut Recorder Micro-Popover anchored beside clicked DualSense button
                        if let editingInput = presentation.recordingInput, presentation.modal == nil {
                            let pos = DualSenseLayoutMap.recorderCenter(for: editingInput, stage: stageRect, canvas: geo.size)
                            KeyRecorderPopover(
                                input: editingInput,
                                layer: $presentation.recordingLayer,
                                coordinator: coordinator,
                                onProbeView: { probeBox.popoverView = $0 },
                                onSelectSibling: { sibling in
                                    withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
                                        if coordinator.config.binding(for: sibling).speedModifierLayer != nil {
                                            presentation.recordingLayer = .primary
                                        }
                                        presentation.recordingInput = sibling
                                    }
                                },
                                onClose: {
                                    withAnimation(.easeOut(duration: 0.16)) {
                                        presentation.recordingInput = nil
                                        presentation.recordingLayer = .primary
                                    }
                                }
                            )
                            .id(editingInput)
                            .position(pos)
                            .transition(.scale(scale: 0.94).combined(with: .opacity))
                            .zIndex(12)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onChange(of: coordinator.telemetry.pressedInputs) { oldPressed, newPressed in
                        let newlyPressed = newPressed.subtracting(oldPressed)
                        if let first = newlyPressed.first {
                            spawnRipple(for: first, stage: stageRect, in: geo.size)
                        }
                    }
                    .onChange(of: coordinator.telemetry.activeModifierLayer) { oldLayer, newLayer in
                        if newLayer != oldLayer, (newLayer == .chord || newLayer == .fastChord) {
                            let trigger = coordinator.config.triggers(for: newLayer ?? .chord).first
                            if let trigger {
                                spawnRipple(for: trigger, stage: stageRect, in: geo.size, tint: newLayer)
                            } else {
                                spawnRipple(at: UnitPoint(x: 0.5, y: 0.49), tint: newLayer)
                            }
                        }
                    }
                    .onChange(of: coordinator.telemetry.connected) { wasConnected, isConnected in
                        if !wasConnected && isConnected {
                            spawnRipple(at: UnitPoint(x: 0.5, y: 0.49))
                        }
                    }
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let loc):
                            if parallaxEnabled {
                                if presentation.galleryExpanded && loc.y > geo.size.height - 124 {
                                    let panX = min(max((loc.x / max(1, geo.size.width) - 0.5) * 1.1, -0.75), 0.75)
                                    windowParallaxOffset = CGPoint(x: panX, y: -0.22)
                                } else {
                                    windowParallaxOffset = Self.wideFieldParallax(at: loc, in: geo.size)
                                }
                            } else if windowParallaxOffset != .zero {
                                windowParallaxOffset = .zero
                            }
                        case .ended:
                            windowParallaxOffset = .zero
                        }
                    }
                    .onChange(of: parallaxEnabled) { _, enabled in
                        if !enabled {
                            windowParallaxOffset = .zero
                        }
                    }
                }

                // Minimal Peripheral Floating Pills (only visit-#100 essentials; hidden completely on ⌘\)
                if !isZenCleared {
                    VStack {
                        HStack {
                            Spacer()
                            topRightWhisperBar
                                .padding(.top, 14)
                                .padding(.trailing, 18)
                        }

                        Spacer()

                        if presentation.galleryExpanded {
                            StageGalleryStripView(
                                coordinator: coordinator,
                                presentation: presentation,
                                availableThemes: availableThemes,
                                onReloadThemes: reloadThemes,
                                onSelectTheme: selectStageTheme,
                                onClose: {
                                    withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
                                        presentation.galleryExpanded = false
                                    }
                                }
                            )
                            .padding(.horizontal, 24)
                            .padding(.bottom, 16)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                        } else {
                            bottomSpeedCapsule
                                .padding(.bottom, 18)
                        }
                    }
                    .animation(.spring(response: 0.28, dampingFraction: 0.88), value: presentation.feelExpanded)
                    .animation(.spring(response: 0.28, dampingFraction: 0.88), value: presentation.galleryExpanded)
                    .animation(.easeOut(duration: 0.16), value: coordinator.telemetry.activeModifierLayer)
                    .transition(.opacity)
                } else {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            SpatialPillButton(
                                title: lang.pick("恢复", "Restore"),
                                icon: .eyeOn,
                                trailingShortcut: "⌘\\",
                                accent: SpatialTheme.inkSecondary
                            ) {
                                toggleZenClear()
                            }
                            .padding(.trailing, 20)
                            .padding(.bottom, 18)
                        }
                    }
                    .transition(.opacity)
                }
            }
            .blur(radius: presentation.modal != nil ? 8 : 0)
            .animation(.easeOut(duration: 0.2), value: presentation.modal != nil)

            // Second Layer: Centered Pure-White Modal over Full-Window Frosted-Glass Blur Backdrop
            if let modal = presentation.modal {
                FrostedModalBackdrop(onDismiss: closeModal) {
                    switch modal {
                    case .settings(let tab):
                        SettingsModalView(
                            coordinator: coordinator,
                            selectedTab: Binding(
                                get: { tab },
                                set: { presentation.setSettingsTab($0) }
                            ),
                            recordingInput: $presentation.recordingInput,
                            recordingLayer: $presentation.recordingLayer,
                            focusedSlider: $presentation.focusedSlider,
                            advancedExpanded: $presentation.advancedCalibrationExpanded,
                            onPopoverProbeView: { probeBox.popoverView = $0 },
                            onClose: closeModal
                        )
                    case .bluetooth:
                        BluetoothWizardModalView(coordinator: coordinator, bluetooth: bluetooth, onClose: closeModal)
                    case .accessibility:
                        AccessibilityPromptModalView(coordinator: coordinator) {
                            dismissedInitialAXPrompt = true
                            closeModal()
                        }
                    }
                }
                .zIndex(20)
            }
        }
        .frame(minWidth: 960, minHeight: 620)
        .preferredColorScheme(.light)
        .environment(\.restpadLanguage, lang)
        .background(
            WindowKeyboard(
                recordingInput: presentation.recordingInput,
                isModalOpen: presentation.modal != nil,
                splitTouchpad: coordinator.config.touchpadSplitClickEnabled,
                probeBox: probeBox,
                onAction: handleKeyboard
            )
        )
        .onAppear {
            coordinator.isRecordingShortcut = (presentation.recordingInput != nil)
            reloadThemes()
            if !coordinator.isDemoMode {
                themeWatcher.watch(directoryURL: StageThemeCatalog.resolveThemesDirectoryURL()) {
                    reloadThemes()
                }
            }
            if !coordinator.accessibilityTrusted && presentation.modal == nil && !dismissedInitialAXPrompt {
                presentation.modal = .accessibility
            }
        }
        .onDisappear {
            coordinator.isRecordingShortcut = false
            presentation.modal = nil
            themeWatcher.stop()
        }
        .task(id: resolvedTheme.id) {
            guard !coordinator.isDemoMode, demoRippleTime == nil, resolvedTheme.preset == .constructRipple else {
                activeRipples.removeAll()
                return
            }
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(14))
                } catch {
                    return
                }
                guard presentation.modal == nil else { continue }
                let now = Date.timeIntervalSinceReferenceDate
                if now - lastRippleSpawnTime >= 8.0 {
                    spawnRipple(at: UnitPoint(x: 0.5, y: 0.49))
                }
            }
        }
        .onChange(of: presentation.recordingInput) { _, editing in
            coordinator.isRecordingShortcut = (editing != nil)
        }
        .onChange(of: coordinator.accessibilityTrusted) { _, trusted in
            if trusted, case .accessibility = presentation.modal {
                closeModal()
            }
        }
    }

    // MARK: - Top-Right Whisper Floating Pill

    private var topRightWhisperBar: some View {
        FloatingHUDCard(cornerRadius: 20) {
            HStack(spacing: 6) {
                let isBT = coordinator.telemetry.connected && coordinator.telemetry.transport == "Bluetooth"
                let isUSB = coordinator.telemetry.connected && coordinator.telemetry.transport == "USB"
                let transportTip: String = isBT
                    ? lang.pick("蓝牙无线已连接 · 点击查看", "Bluetooth Connected · Wireless Setup")
                    : (isUSB
                        ? lang.pick("USB 已连接 · 点击配置蓝牙无线", "USB Connected · Setup Bluetooth")
                        : lang.pick("未连接手柄 · 点击打开蓝牙向导 (⌘B)", "Controller Idle · Bluetooth Setup (⌘B)"))

                // Connection transport status & Bluetooth modal launcher
                SpatialPillButton(
                    title: isBT ? lang.pick("蓝牙", "BT") : (isUSB ? "USB" : lang.pick("未连接", "Idle")),
                    icon: isBT ? .bluetooth : (isUSB ? .usb : .bluetooth),
                    accent: isBT ? SpatialTheme.emerald : (isUSB ? SpatialTheme.ink : SpatialTheme.amber),
                    emphasized: isBT || !coordinator.telemetry.connected
                ) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        presentation.modal = .bluetooth
                    }
                }
                .spatialTooltip(transportTip, edge: .bottom)

                // Abnormal-only guardrails rendered as compact icon badges with instant hover explanations.
                if !coordinator.config.interceptEnabled {
                    TopBarIconButton(
                        icon: .circlePause,
                        tint: SpatialTheme.amber,
                        activeFill: SpatialTheme.amberSoft,
                        isActive: true,
                        tooltip: lang.pick("控制已暂停 · 点击恢复 (⇧⌘P)", "Paused · Click to Resume (⇧⌘P)")
                    ) {
                        withAnimation(.easeOut(duration: 0.16)) {
                            coordinator.config.interceptEnabled = true
                        }
                    }
                }

                if !coordinator.accessibilityTrusted {
                    TopBarIconButton(
                        icon: .shieldCheck,
                        tint: SpatialTheme.cobalt,
                        activeFill: SpatialTheme.cobaltSoft,
                        isActive: true,
                        tooltip: lang.pick("待接入辅助功能权限 · 点击授权", "Accessibility Required · Click to Grant")
                    ) {
                        coordinator.requestAccessibilityPermission()
                    }
                }

                Rectangle().fill(SpatialTheme.hairline).frame(width: 1, height: 14)

                // Stage Appearance Gallery Toggle (toggles unobstructed bottom Stage Gallery Strip in-place)
                TopBarIconButton(
                    icon: .shirt,
                    isActive: presentation.galleryExpanded,
                    tooltip: lang.pick("舞台外观", "Stage Skins")
                ) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        if presentation.galleryExpanded {
                            presentation.galleryExpanded = false
                        } else {
                            presentation.openGallery()
                        }
                    }
                }

                Rectangle().fill(SpatialTheme.hairline).frame(width: 1, height: 14)

                // Centered White Settings Modal icon button (⌘,)
                TopBarIconButton(
                    icon: .sliders,
                    tooltip: lang.pick("设置与全键位  ⌘,", "Settings & Keymap  ⌘,"),
                    tooltipAnchor: .trailing
                ) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        presentation.modal = .settings(initialTab: .calibration)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
        }
    }

    // MARK: - Unified Bottom-Center Speed Tuning & Live Gear Capsule

    private var bottomSpeedCapsule: some View {
        let config = coordinator.config
        let activeLayer = coordinator.telemetry.activeModifierLayer

        return FloatingHUDCard(cornerRadius: presentation.feelExpanded ? 18 : 20) {
            if presentation.feelExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 20) {
                        SpatialHairlineSlider(
                            title: lang.pick("默认光标", "Base Cursor"),
                            value: $coordinator.config.cursorSpeed,
                            range: CalibrationSliderID.cursorSpeed.range,
                            readout: String(format: "%.2f×", config.cursorSpeed),
                            isFocused: presentation.focusedSlider == .cursorSpeed,
                            onFocus: { presentation.focusedSlider = .cursorSpeed }
                        )
                        .frame(width: 178)

                        SpatialHairlineSlider(
                            title: lang.pick("默认滚屏", "Base Scroll"),
                            value: $coordinator.config.scrollSpeed,
                            range: CalibrationSliderID.scrollSpeed.range,
                            readout: String(format: "%.2f×", config.scrollSpeed),
                            isFocused: presentation.focusedSlider == .scrollSpeed,
                            onFocus: { presentation.focusedSlider = .scrollSpeed }
                        )
                        .frame(width: 178)
                    }

                    HStack(spacing: 20) {
                        SpatialHairlineSlider(
                            title: config.gearSliderTitle(for: .chord, in: lang),
                            value: $coordinator.config.sniperScale,
                            range: CalibrationSliderID.sniperScale.range,
                            readout: String(format: "%.2f×", config.sniperScale),
                            accent: SpatialTheme.amber,
                            isFocused: presentation.focusedSlider == .sniperScale,
                            onFocus: { presentation.focusedSlider = .sniperScale }
                        )
                        .frame(width: 178)

                        SpatialHairlineSlider(
                            title: config.gearSliderTitle(for: .fastChord, in: lang),
                            value: $coordinator.config.turboScale,
                            range: CalibrationSliderID.turboScale.range,
                            readout: String(format: "%.2f×", config.turboScale),
                            accent: SpatialTheme.violet,
                            isFocused: presentation.focusedSlider == .turboScale,
                            onFocus: { presentation.focusedSlider = .turboScale }
                        )
                        .frame(width: 178)
                    }

                    HStack(spacing: 10) {
                        Text(lang.pick("↑↓ 切换 · ←→ ±0.01 · ⇧ ±0.05", "↑↓ Select · ←→ ±0.01 · ⇧ ±0.05"))
                            .font(.system(size: 10))
                            .foregroundStyle(SpatialTheme.inkMuted)
                        Spacer(minLength: 0)
                        Button {
                            withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
                                presentation.feelExpanded = false
                            }
                        } label: {
                            SpatialIcon(kind: .minus, size: 11, strokeWidth: 1.8)
                                .foregroundStyle(SpatialTheme.inkMuted)
                                .frame(width: 20, height: 20)
                                .background(Circle().fill(SpatialTheme.cardSubtleFill))
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .spatialTooltip(lang.pick("收起  Esc", "Collapse  Esc"), edge: .top, anchor: .trailing)
                    }
                    .frame(width: 376)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            } else {
                Button {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
                        presentation.feelExpanded = true
                    }
                } label: {
                    if let activeLayer, activeLayer == .chord || activeLayer == .fastChord {
                        let isGear1 = (activeLayer == .chord)
                        let accent = isGear1 ? SpatialTheme.amber : SpatialTheme.violet
                        let scale = isGear1 ? config.sniperScale : config.turboScale
                        let stickTitle = config.scrollStickMode(for: activeLayer).shortTitle(in: lang)
                        let gearName = isGear1 ? lang.pick("一档", "Gear 1") : lang.pick("二档", "Gear 2")

                        HStack(spacing: 7) {
                            Circle()
                                .fill(accent)
                                .frame(width: 6, height: 6)
                            Text(String(format: "%@ %.2f×", gearName, scale))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced).monospacedDigit())
                                .foregroundStyle(accent)
                            Circle()
                                .fill(SpatialTheme.hairlineStrong)
                                .frame(width: 3, height: 3)
                            Text(stickTitle)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(SpatialTheme.inkSecondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .contentShape(Capsule())
                    } else {
                        HStack(spacing: 8) {
                            SpatialIcon(kind: .gauge, size: 13, strokeWidth: 1.75)
                                .foregroundStyle(SpatialTheme.inkMuted)
                            Text(String(format: "%@ %.2f×", lang.pick("光标", "Cursor"), config.cursorSpeed))
                                .font(.system(size: 11, weight: .medium, design: .monospaced).monospacedDigit())
                                .foregroundStyle(SpatialTheme.inkSecondary)
                            Circle()
                                .fill(SpatialTheme.hairlineStrong)
                                .frame(width: 3, height: 3)
                            Text(String(format: "%@ %.2f×", lang.pick("滚屏", "Scroll"), config.scrollSpeed))
                                .font(.system(size: 11, weight: .medium, design: .monospaced).monospacedDigit())
                                .foregroundStyle(SpatialTheme.inkSecondary)

                            if config.hasTrigger(for: .chord) || config.hasTrigger(for: .fastChord) {
                                Rectangle().fill(SpatialTheme.hairline).frame(width: 1, height: 12)
                                Text(String(format: "%.1f×", config.sniperScale))
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced).monospacedDigit())
                                    .foregroundStyle(SpatialTheme.amber)
                                Text(String(format: "%.1f×", config.turboScale))
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced).monospacedDigit())
                                    .foregroundStyle(SpatialTheme.violet)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .contentShape(Capsule())
                    }
                }
                .buttonStyle(.plain)
                .spatialTooltip(lang.pick("点击展开就地调速", "Click to Tune Speeds"), edge: .top)
            }
        }
    }

    // MARK: - Smart Popover Placement & Keyboard Shortcuts

    private static func wideFieldParallax(at point: CGPoint, in size: CGSize) -> CGPoint {
        let cx = size.width * 0.5
        let cy = size.height * 0.5 - 4
        let rawX = Double((point.x - cx) / max(1, size.width * 0.5))
        let rawY = Double((point.y - cy) / max(1, size.height * 0.5))
        let r = hypot(rawX, rawY)
        guard r > 0.0001 else { return .zero }
        let mapped = tanh(r * 1.25)
        return CGPoint(x: rawX / r * mapped, y: rawY / r * mapped)
    }

    private func reloadThemes() {
        availableThemes = StageThemeCatalog.loadThemes()
    }

    private func selectStageTheme(_ theme: ResolvedStageTheme) {
        withAnimation(.easeOut(duration: 0.18)) {
            coordinator.config.stageThemeID = theme.id
        }
        if theme.preset == .constructRipple {
            spawnRipple(at: UnitPoint(x: 0.5, y: 0.49))
        }
    }

    private func stepGalleryTheme(by delta: Int) -> Bool {
        let items = presentation.filteredThemes(in: availableThemes)
        guard !items.isEmpty else { return false }
        let currentID = StageThemeCatalog.resolve(id: coordinator.config.stageThemeID, in: availableThemes).id
        let step = delta < 0 ? -1 : 1
        let nextIndex: Int
        if let idx = items.firstIndex(where: { $0.id == currentID }) {
            nextIndex = (idx + step + items.count) % items.count
        } else {
            nextIndex = step > 0 ? 0 : items.count - 1
        }
        selectStageTheme(items[nextIndex])
        return true
    }

    private func cycleGalleryFilter(by delta: Int) -> Bool {
        let filters: [StageGalleryFilter] = availableThemes.contains(where: { !$0.isBuiltIn })
            ? [.all, .spatialPhysics, .gameRealms, .custom]
            : [.all, .spatialPhysics, .gameRealms]
        guard let idx = filters.firstIndex(of: presentation.galleryFilter) else {
            presentation.galleryFilter = .all
            return true
        }
        let step = delta < 0 ? -1 : 1
        withAnimation(.easeOut(duration: 0.16)) {
            presentation.galleryFilter = filters[(idx + step + filters.count) % filters.count]
        }
        return true
    }

    private func spawnRipple(for input: GamepadInputID, stage: CGRect, in canvas: CGSize, tint: BindingLayer? = nil) {
        let anchor = DualSenseLayoutMap.anchor(for: input)
        let px = stage.minX + CGFloat(anchor.u) * stage.width
        let py = stage.minY + CGFloat(anchor.v) * stage.height
        let unit = UnitPoint(
            x: min(max(px / max(1, canvas.width), 0), 1),
            y: min(max(py / max(1, canvas.height), 0), 1)
        )
        spawnRipple(at: unit, tint: tint ?? coordinator.telemetry.activeModifierLayer)
    }

    private func spawnRipple(at origin: UnitPoint, tint: BindingLayer? = nil) {
        guard resolvedTheme.preset == .constructRipple, demoRippleTime == nil else { return }
        let now = Date.timeIntervalSinceReferenceDate
        lastRippleSpawnTime = now
        let duration: TimeInterval = 2.35
        let ripple = StageRipple(origin: origin, startTime: now, duration: duration, tintLayer: tint)
        activeRipples.removeAll { now - $0.startTime > $0.duration }
        if activeRipples.count >= 6 {
            activeRipples.removeFirst(activeRipples.count - 5)
        }
        activeRipples.append(ripple)

        let rippleID = ripple.id
        Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(duration + 0.12))
            } catch {
                return
            }
            activeRipples.removeAll { $0.id == rippleID }
        }
    }

    private func dismissTransientPopovers() {
        withAnimation(.easeOut(duration: 0.16)) {
            presentation.dismissPopovers()
        }
    }

    private func toggleZenClear() {
        withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
            presentation.dismissPopovers()
            coordinator.config.hudClearedZenMode.toggle()
        }
    }

    private func closeModal() {
        withAnimation(.easeOut(duration: 0.18)) {
            presentation.modal = nil
        }
    }

    private func handleKeyboard(_ action: CockpitKeyboard.Action) -> Bool {
        switch action {
        case .record(let input, let binding):
            let activeLayer: BindingLayer = coordinator.config.binding(for: input).speedModifierLayer != nil
                ? .primary
                : presentation.recordingLayer
            coordinator.setBinding(binding, for: input, layer: activeLayer)
        case .dismissRecorder:
            withAnimation(.easeOut(duration: 0.14)) {
                presentation.recordingInput = nil
                presentation.recordingLayer = .primary
            }
        case .stepSlider(let delta):
            if presentation.galleryExpanded {
                return stepGalleryTheme(by: delta)
            }
            guard let slider = presentation.focusedSlider else { return false }
            coordinator.config.stepSlider(slider, by: delta)
        case .cycleSlider(let delta):
            if presentation.galleryExpanded {
                return cycleGalleryFilter(by: delta)
            }
            guard presentation.visibleSliders.count >= 2 else { return false }
            presentation.cycleSlider(delta)
        case .toggleZen:
            toggleZenClear()
        case .settings:
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                if case .settings(.calibration) = presentation.modal {
                    presentation.modal = nil
                } else {
                    presentation.modal = .settings(initialTab: .calibration)
                }
            }
        case .keymap:
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                if case .settings(.keymap) = presentation.modal {
                    presentation.modal = nil
                } else {
                    presentation.modal = .settings(initialTab: .keymap)
                }
            }
        case .bluetooth:
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                if case .bluetooth = presentation.modal {
                    presentation.modal = nil
                } else {
                    presentation.modal = .bluetooth
                }
            }
        case .settingsTab(let tab):
            guard case .settings = presentation.modal else { return false }
            withAnimation(.easeOut(duration: 0.16)) {
                presentation.setSettingsTab(tab)
            }
        case .toggleIntercept:
            coordinator.config.interceptEnabled.toggle()
        case .escape:
            if presentation.modal != nil {
                closeModal()
            } else if presentation.galleryExpanded {
                withAnimation(.easeOut(duration: 0.16)) {
                    presentation.galleryExpanded = false
                }
            } else if presentation.feelExpanded {
                withAnimation(.easeOut(duration: 0.16)) {
                    presentation.feelExpanded = false
                }
            } else {
                return false
            }
        }
        return true
    }
}

private struct TopBarIconButton: View {
    let icon: SpatialGlyphKind
    var tint: Color = SpatialTheme.cobalt
    var activeFill: Color = SpatialTheme.cobaltSoft
    var isActive: Bool = false
    let tooltip: String
    var tooltipAnchor: HorizontalAlignment = .center
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            SpatialIcon(kind: icon, size: 15, strokeWidth: 1.75)
                .foregroundStyle(isActive ? tint : SpatialTheme.inkSecondary)
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(isActive ? activeFill : (isHovered ? SpatialTheme.cardSubtleFill : Color.clear))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .spatialTooltip(tooltip, edge: .bottom, anchor: tooltipAnchor)
    }
}

private struct WindowKeyboard: View {
    @Environment(\.restpadStaticSnapshot) private var staticSnapshot
    let recordingInput: GamepadInputID?
    let isModalOpen: Bool
    let splitTouchpad: Bool
    let probeBox: WindowProbeBox
    let onAction: (CockpitKeyboard.Action) -> Bool

    var body: some View {
        if staticSnapshot {
            EmptyView()
        } else {
            WindowKeyboardRepresentable(
                recordingInput: recordingInput,
                isModalOpen: isModalOpen,
                splitTouchpad: splitTouchpad,
                probeBox: probeBox,
                onAction: onAction
            )
        }
    }
}

private struct WindowKeyboardRepresentable: NSViewRepresentable {
    let recordingInput: GamepadInputID?
    let isModalOpen: Bool
    let splitTouchpad: Bool
    let probeBox: WindowProbeBox
    let onAction: (CockpitKeyboard.Action) -> Bool

    func makeNSView(context: Context) -> CockpitKeyboard {
        let view = CockpitKeyboard(frame: .zero)
        probeBox.keyboard = view
        return view
    }

    func updateNSView(_ view: CockpitKeyboard, context: Context) {
        view.recordingInput = recordingInput
        view.isModalOpen = isModalOpen
        view.splitTouchpad = splitTouchpad
        view.onAction = onAction
        probeBox.keyboard = view
    }
}
