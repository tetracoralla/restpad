import AppKit
import RestpadCore
import SwiftUI

/// Serene in-place floating shortcut recorder card anchored beside the clicked DualSense button.
/// Immediately listens for physical keyboard shortcuts (including system-hijacked hotkeys like ⌘Space),
/// offers a clean `默认 | 一档 | 二档` layer bar, a 3-in-1 quick mouse click row, and borderless action choices.
struct KeyRecorderPopover: View {
    private enum LeadingGlyph {
        case text(String)
        case icon(SpatialGlyphKind)
    }

    private struct ActionItem: Identifiable {
        let binding: ButtonBinding
        let title: String
        let glyph: LeadingGlyph
        var id: ButtonBinding { binding }
    }

    @Environment(\.restpadLanguage) private var lang

    private var mouseActions: [(binding: ButtonBinding, title: String, tip: String, icon: SpatialGlyphKind)] {
        [
            (.leftClick, lang.pick("左键", "Left"), lang.pick("鼠标左键点击", "Left Click"), .mousePointerClick),
            (.rightClick, lang.pick("右键", "Right"), lang.pick("鼠标右键点击", "Right Click"), .squareMenu),
            (.middleClick, lang.pick("中键", "Middle"), lang.pick("鼠标中键点击", "Middle Click"), .mouse),
        ]
    }

    private var listItems: [ActionItem] {
        var items: [ActionItem] = []
        if effectiveLayer == .primary {
            items.append(ActionItem(binding: .sniperHold, title: lang.pick("按住一档（橙）", "Hold Gear 1 (Orange)"), glyph: .icon(.gauge)))
            items.append(ActionItem(binding: .turboHold, title: lang.pick("按住二档（紫）", "Hold Gear 2 (Violet)"), glyph: .icon(.zap)))
        }
        items.append(contentsOf: [
            ActionItem(binding: .zoomIn, title: lang.pick("放大画面", "Zoom In"), glyph: .icon(.zoomIn)),
            ActionItem(binding: .zoomOut, title: lang.pick("缩小画面", "Zoom Out"), glyph: .icon(.zoomOut)),
            ActionItem(binding: .holdModifier(.command), title: lang.pick("按住 Command", "Hold Command"), glyph: .text("⌘")),
            ActionItem(binding: .holdModifier(.shift), title: lang.pick("按住 Shift", "Hold Shift"), glyph: .text("⇧")),
            ActionItem(binding: .holdModifier(.option), title: lang.pick("按住 Option", "Hold Option"), glyph: .text("⌥")),
            ActionItem(binding: .holdModifier(.control), title: lang.pick("按住 Control", "Hold Control"), glyph: .text("⌃")),
            ActionItem(binding: .doubleTapModifier(.fn), title: lang.pick("连按两下 fn", "Double-Tap fn"), glyph: .text("fn")),
            ActionItem(binding: .missionControl, title: lang.pick("调度中心", "Mission Control"), glyph: .icon(.layoutGrid)),
            ActionItem(binding: .centerCursor, title: lang.pick("光标回正中", "Center Cursor"), glyph: .icon(.crosshair)),
            ActionItem(binding: .toggleIntercept, title: lang.pick("暂停 / 恢复控制", "Pause / Resume"), glyph: .icon(.circlePause)),
            ActionItem(
                binding: .none,
                title: effectiveLayer == .primary
                    ? lang.pick("清空此键", "Unbind Button")
                    : lang.pick("清空此层组合", "Clear Layer Binding"),
                glyph: .icon(.ban)
            ),
        ])
        return items
    }

    let input: GamepadInputID
    @Binding var layer: BindingLayer
    @ObservedObject var coordinator: DualSenseCoordinator
    var onProbeView: ((NSView?) -> Void)? = nil
    var onSelectSibling: ((GamepadInputID) -> Void)? = nil
    let onClose: () -> Void

    @State private var justRecordedText: String?
    @State private var hoveredBinding: ButtonBinding?

    private var primaryBinding: ButtonBinding {
        coordinator.config.binding(for: input)
    }

    private var isSpeedModifierButton: Bool {
        primaryBinding.speedModifierLayer != nil
    }

    private var effectiveLayer: BindingLayer {
        isSpeedModifierButton ? .primary : layer
    }

    private var currentBinding: ButtonBinding {
        coordinator.config.binding(for: input, layer: effectiveLayer)
    }

    private var layerAccent: Color {
        switch effectiveLayer {
        case .primary: return SpatialTheme.cobalt
        case .chord: return SpatialTheme.amber
        case .fastChord: return SpatialTheme.violet
        }
    }

    private var capturePrompt: String {
        if let recorded = justRecordedText {
            return recorded
        }
        switch effectiveLayer {
        case .chord where !coordinator.config.hasTrigger(for: .chord):
            return lang.pick("需先设任意键为一档", "Assign Gear 1 first")
        case .fastChord where !coordinator.config.hasTrigger(for: .fastChord):
            return lang.pick("需先设任意键为二档", "Assign Gear 2 first")
        default:
            return lang.pick("直接按键录入", "Press keys…")
        }
    }

    private var headerPair: [GamepadInputID]? {
        switch input {
        case .l2Press, .l1: return [.l2Press, .l1]
        case .r2Press, .r1: return [.r2Press, .r1]
        case .touchpadLeft, .touchpadRight: return [.touchpadLeft, .touchpadRight]
        default: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // 1. Clean Header
            HStack(spacing: 6) {
                if let pair = headerPair, let onSelectSibling {
                    HStack(spacing: 0) {
                        ForEach(Array(pair.enumerated()), id: \.element) { index, candidate in
                            let active = candidate == input
                            Button {
                                onSelectSibling(candidate)
                            } label: {
                                Text(candidate.code(in: lang))
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(active ? SpatialTheme.cobalt : SpatialTheme.inkMuted)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(active ? Color.white : Color.clear))
                                    .shadow(color: active ? Color.black.opacity(0.06) : .clear, radius: 2, y: 1)
                                    .padding(.vertical, 2)
                                    .padding(.leading, CGFloat(index == 0 ? 2.0 : 1.0))
                                    .padding(.trailing, CGFloat(index == pair.count - 1 ? 2.0 : 1.0))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .background(Capsule().fill(SpatialTheme.cardSubtleFill))
                    .overlay(Capsule().strokeBorder(SpatialTheme.hairline, lineWidth: 1))
                } else {
                    GamepadKeyGlyphView(input: input, accent: layerAccent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(layerAccent.opacity(0.11)))
                }

                if !input.isTouchpadInput {
                    Text(input.label(in: lang))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SpatialTheme.ink)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if input.isTouchpadInput, let onSelectSibling {
                    let isSplit = coordinator.config.touchpadSplitClickEnabled
                    Button {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
                            let nextSplit = !coordinator.config.touchpadSplitClickEnabled
                            coordinator.config.touchpadSplitClickEnabled = nextSplit
                            onSelectSibling(nextSplit ? .touchpadLeft : .touchpadPress)
                        }
                    } label: {
                        SpatialIcon(kind: isSplit ? .rectangleHorizontal : .columns2, size: 13, strokeWidth: 1.85)
                            .foregroundStyle(SpatialTheme.cobalt)
                            .frame(width: 26, height: 24)
                            .background(Capsule().fill(SpatialTheme.cobaltSoft))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .spatialTooltip(
                        isSplit
                            ? lang.pick("合并为整块触控板", "Merge Whole Touchpad")
                            : lang.pick("拆分为左右独立按键", "Split Left & Right Clicks"),
                        edge: .top,
                        anchor: .trailing
                    )
                }

                Button(action: onClose) {
                    SpatialIcon(kind: .close, size: 12.5, strokeWidth: 1.8)
                        .foregroundStyle(SpatialTheme.inkMuted)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(SpatialTheme.cardSubtleFill))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }

            // 2. Role Banner or Pure 3-Segment Layer Switcher (默认 | 一档 | 二档)
            if primaryBinding == .sniperHold {
                roleBanner(
                    text: lang.pick(
                        String(format: "一档功能键 · %.2f× 激活橙色层", coordinator.config.sniperScale),
                        String(format: "Gear 1 Hold · %.2f× Orange Layer", coordinator.config.sniperScale)
                    ),
                    accent: SpatialTheme.amber,
                    fill: SpatialTheme.amberSoft
                )
            } else if primaryBinding == .turboHold {
                roleBanner(
                    text: lang.pick(
                        String(format: "二档功能键 · %.2f× 激活紫色层", coordinator.config.turboScale),
                        String(format: "Gear 2 Hold · %.2f× Violet Layer", coordinator.config.turboScale)
                    ),
                    accent: SpatialTheme.violet,
                    fill: SpatialTheme.violetSoft
                )
            } else {
                layerSwitcher
            }

            // 3. Single-Source Live Keycap Capture Well
            HStack(spacing: 8) {
                Circle()
                    .fill(justRecordedText != nil ? SpatialTheme.emerald : layerAccent)
                    .frame(width: 6.5, height: 6.5)

                Text(capturePrompt)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(justRecordedText != nil ? SpatialTheme.emerald : layerAccent)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(effectiveLayer != .primary && currentBinding.isUnbound
                    ? lang.pick("同默认", "Inherit")
                    : coordinator.config.displayTitle(for: currentBinding, in: lang))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(currentBinding.isUnbound ? SpatialTheme.inkMuted : SpatialTheme.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(SpatialTheme.hairline, lineWidth: 1))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill((justRecordedText != nil ? SpatialTheme.emerald : layerAccent).opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder((justRecordedText != nil ? SpatialTheme.emerald : layerAccent).opacity(0.28), lineWidth: 1)
            )

            // 4. Compact Horizontal Mouse Trio Row ([左键/Left] [右键/Right] [中键/Middle])
            HStack(spacing: 5) {
                ForEach(mouseActions, id: \.binding) { item in
                    let active = (currentBinding == item.binding)
                    let hovered = (hoveredBinding == item.binding)
                    Button {
                        coordinator.setBinding(item.binding, for: input, layer: effectiveLayer)
                    } label: {
                        HStack(spacing: 5) {
                            SpatialIcon(kind: item.icon, size: 12, strokeWidth: 1.85)
                                .foregroundStyle(active ? layerAccent : SpatialTheme.inkSecondary)
                            Text(item.title)
                                .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? layerAccent : SpatialTheme.ink)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(active ? layerAccent.opacity(0.11) : (hovered ? layerAccent.opacity(0.06) : SpatialTheme.cardSubtleFill))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(active ? layerAccent.opacity(0.38) : Color.clear, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .spatialTooltip(item.tip, edge: .top)
                    .onHover { isOver in
                        if isOver { hoveredBinding = item.binding }
                        else if hoveredBinding == item.binding { hoveredBinding = nil }
                    }
                }
            }

            Rectangle()
                .fill(SpatialTheme.hairline.opacity(0.75))
                .frame(height: 1)

            // 5. Borderless Whisper Action List (Zero Gray Boxes, Zero Redundant Subtitles)
            ScrollViewReader { proxy in
                SnapshotScrollView(.vertical) {
                    VStack(spacing: 2) {
                        ForEach(listItems) { item in
                            actionRow(item)
                                .id(item.binding)
                        }
                    }
                }
                .frame(height: 162)
                .onAppear {
                    scrollToCurrent(proxy)
                }
                .onChange(of: effectiveLayer) { _, _ in
                    justRecordedText = nil
                    scrollToCurrent(proxy)
                }
            }
        }
        .padding(12)
        .frame(width: 262)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white)
                .shadow(color: SpatialTheme.modalShadow, radius: 26, x: 0, y: 12)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(SpatialTheme.hairline, lineWidth: 1)
        )
        .background(LayoutProbeView { onProbeView?($0) })
        .onChange(of: currentBinding) { _, binding in
            withAnimation(.easeOut(duration: 0.16)) {
                justRecordedText = binding.isUnbound ? lang.pick("已清空", "Cleared") : lang.pick("已录入", "Recorded")
            }
        }
        .onChange(of: isSpeedModifierButton) { _, isModifier in
            if isModifier && layer != .primary {
                layer = .primary
            }
        }
    }

    private func roleBanner(text: String, accent: Color, fill: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(accent).frame(width: 5.5, height: 5.5)
            Text(text)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(accent)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 5.5)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(fill))
    }

    private var layerSwitcher: some View {
        let hasSlow = !coordinator.config.chordBinding(for: input).isUnbound
        let hasFast = !coordinator.config.fastChordBinding(for: input).isUnbound

        return HStack(spacing: 0) {
            layerTab(title: lang.pick("默认", "Base"), dot: nil, active: effectiveLayer == .primary, accent: SpatialTheme.cobalt, leadingPad: 2.5, trailingPad: 1) {
                withAnimation(.easeOut(duration: 0.14)) { layer = .primary }
            }
            layerTab(title: lang.pick("一档", "Gear 1"), dot: hasSlow ? SpatialTheme.amber : nil, active: effectiveLayer == .chord, accent: SpatialTheme.amber, leadingPad: 1, trailingPad: 1) {
                withAnimation(.easeOut(duration: 0.14)) { layer = .chord }
            }
            layerTab(title: lang.pick("二档", "Gear 2"), dot: hasFast ? SpatialTheme.violet : nil, active: effectiveLayer == .fastChord, accent: SpatialTheme.violet, leadingPad: 1, trailingPad: 2.5) {
                withAnimation(.easeOut(duration: 0.14)) { layer = .fastChord }
            }
        }
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(SpatialTheme.cardSubtleFill))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(SpatialTheme.hairline, lineWidth: 1))
    }

    private func layerTab(
        title: String,
        dot: Color?,
        active: Bool,
        accent: Color,
        leadingPad: CGFloat,
        trailingPad: CGFloat,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 11, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? accent : SpatialTheme.inkSecondary)
                    .lineLimit(1)
                if let dot {
                    Circle()
                        .fill(dot)
                        .frame(width: 5, height: 5)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(active ? Color.white : Color.clear)
                    .shadow(color: active ? Color.black.opacity(0.06) : .clear, radius: 2, y: 1)
            )
            .padding(.vertical, 2.5)
            .padding(.leading, leadingPad)
            .padding(.trailing, trailingPad)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func scrollToCurrent(_ proxy: ScrollViewProxy) {
        if listItems.contains(where: { $0.binding == currentBinding }) && !currentBinding.isUnbound {
            proxy.scrollTo(currentBinding, anchor: .center)
        } else if let first = listItems.first {
            proxy.scrollTo(first.binding, anchor: .top)
        }
    }

    private func actionRow(_ item: ActionItem) -> some View {
        let active = (currentBinding == item.binding)
        let hovered = (hoveredBinding == item.binding)
        let isClear = item.binding.isUnbound

        return Button {
            coordinator.setBinding(item.binding, for: input, layer: effectiveLayer)
        } label: {
            HStack(spacing: 8) {
                leadingGlyph(item.glyph, active: active)

                Text(item.title)
                    .font(.system(size: 12, weight: active ? .semibold : .medium))
                    .foregroundStyle(
                        active
                            ? layerAccent
                            : (isClear ? SpatialTheme.inkSecondary : SpatialTheme.ink)
                    )
                    .lineLimit(1)

                Spacer(minLength: 4)

                if active {
                    Text(lang.pick("当前", "Active"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(layerAccent)
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 29, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        active
                            ? layerAccent.opacity(0.11)
                            : (hovered ? layerAccent.opacity(0.06) : Color.clear)
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isOver in
            if isOver { hoveredBinding = item.binding }
            else if hoveredBinding == item.binding { hoveredBinding = nil }
        }
    }

    private func leadingGlyph(_ glyph: LeadingGlyph, active: Bool) -> some View {
        let fg: Color = active ? layerAccent : SpatialTheme.inkSecondary
        return Group {
            switch glyph {
            case .text(let symbol):
                Text(symbol)
                    .font(.system(size: symbol == "fn" ? 10 : 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(fg)
            case .icon(let kind):
                SpatialIcon(kind: kind, size: 13, strokeWidth: 1.85)
                    .foregroundStyle(fg)
            }
        }
        .frame(width: 20, height: 18)
    }
}
