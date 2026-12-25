import AppKit
import RestpadCore
import SwiftUI

// MARK: - Static Snapshot Environment Flag (Skips Zero-Paint NSViewRepresentable Bridges in ImageRenderer)

private struct RestpadStaticSnapshotKey: EnvironmentKey {
    static let defaultValue = false
}

private struct RestpadLanguageKey: EnvironmentKey {
    static let defaultValue: ResolvedLanguage = AppLanguage.resolveSystem()
}

extension EnvironmentValues {
    var restpadStaticSnapshot: Bool {
        get { self[RestpadStaticSnapshotKey.self] }
        set { self[RestpadStaticSnapshotKey.self] = newValue }
    }

    var restpadLanguage: ResolvedLanguage {
        get { self[RestpadLanguageKey.self] }
        set { self[RestpadLanguageKey.self] = newValue }
    }
}

// MARK: - Instant Pure-White Hover Whisper Tooltip (Zero Hit-Testing Interference)

private struct SpatialWhisperTooltipModifier: ViewModifier {
    let text: String?
    let edge: VerticalEdge
    let anchor: HorizontalAlignment

    @Environment(\.restpadStaticSnapshot) private var staticSnapshot
    @State private var isHovered = false
    @State private var showTip = false
    @State private var hoverTask: Task<Void, Never>?

    private var overlayAlignment: Alignment {
        switch (edge, anchor) {
        case (.bottom, .leading): return .bottomLeading
        case (.bottom, .trailing): return .bottomTrailing
        case (.bottom, _): return .bottom
        case (.top, .leading): return .topLeading
        case (.top, .trailing): return .topTrailing
        case (.top, _): return .top
        }
    }

    func body(content: Content) -> some View {
        content
            .onHover { over in
                isHovered = over
                hoverTask?.cancel()
                hoverTask = nil
                if over, !staticSnapshot, let text, !text.isEmpty {
                    hoverTask = Task { @MainActor in
                        do {
                            try await Task.sleep(for: .milliseconds(140))
                        } catch {
                            return
                        }
                        withAnimation(.easeOut(duration: 0.12)) {
                            showTip = true
                        }
                    }
                } else {
                    withAnimation(.easeOut(duration: 0.10)) {
                        showTip = false
                    }
                }
            }
            .onDisappear {
                hoverTask?.cancel()
                hoverTask = nil
                showTip = false
            }
            .overlay(alignment: overlayAlignment) {
                if showTip, !staticSnapshot, let text, !text.isEmpty {
                    Text(text)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(SpatialTheme.ink)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule()
                                .fill(Color.white.opacity(0.98))
                                .shadow(color: SpatialTheme.cardShadow, radius: 10, x: 0, y: 4)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(SpatialTheme.hairline, lineWidth: 1)
                        )
                        .alignmentGuide(.bottom) { d in
                            edge == .bottom ? d[.top] - 6 : d[.bottom]
                        }
                        .alignmentGuide(.top) { d in
                            edge == .top ? d[.bottom] + 6 : d[.top]
                        }
                        .allowsHitTesting(false)
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                }
            }
            .zIndex(isHovered || showTip ? 120 : 0)
    }
}

extension View {
    func spatialTooltip(
        _ text: String?,
        edge: VerticalEdge = .bottom,
        anchor: HorizontalAlignment = .center
    ) -> some View {
        modifier(SpatialWhisperTooltipModifier(text: text, edge: edge, anchor: anchor))
    }
}

struct SnapshotScrollView<Content: View>: View {
    @Environment(\.restpadStaticSnapshot) private var staticSnapshot
    let axes: Axis.Set
    let snapshotOffsetX: CGFloat
    let content: Content

    init(_ axes: Axis.Set = .vertical, snapshotOffsetX: CGFloat = 0, @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.snapshotOffsetX = snapshotOffsetX
        self.content = content()
    }

    var body: some View {
        if staticSnapshot {
            if axes == .horizontal {
                GeometryReader { geo in
                    content
                        .offset(x: -snapshotOffsetX)
                        .frame(height: geo.size.height, alignment: .leading)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .clipped()
            } else {
                GeometryReader { geo in
                    content
                        .frame(width: geo.size.width, alignment: .topLeading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .clipped()
            }
        } else {
            ScrollView(axes, showsIndicators: false) {
                content
            }
        }
    }
}

// MARK: - Drag-to-Move Pure-White Canvas Background (Tap Dismisses Popovers, Drag Moves Window)

struct CanvasBackgroundView: View {
    @Environment(\.restpadStaticSnapshot) private var staticSnapshot
    let onTapBackground: (CGPoint) -> Void

    var body: some View {
        if staticSnapshot {
            Color.clear
        } else {
            CanvasBackgroundRepresentable(onTapBackground: onTapBackground)
        }
    }
}

private struct CanvasBackgroundRepresentable: NSViewRepresentable {
    let onTapBackground: (CGPoint) -> Void

    func makeNSView(context: Context) -> CanvasBackgroundNSView {
        let v = CanvasBackgroundNSView()
        v.onTapBackground = onTapBackground
        return v
    }

    func updateNSView(_ nsView: CanvasBackgroundNSView, context: Context) {
        nsView.onTapBackground = onTapBackground
    }
}

final class CanvasBackgroundNSView: NSView {
    var onTapBackground: ((CGPoint) -> Void)?
    private var downEvent: NSEvent?
    private var didDragWindow = false

    override var isOpaque: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        downEvent = event
        didDragWindow = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didDragWindow, let down = downEvent else { return }
        let dx = event.locationInWindow.x - down.locationInWindow.x
        let dy = event.locationInWindow.y - down.locationInWindow.y
        guard hypot(dx, dy) >= 3.0 else { return }
        didDragWindow = true
        window?.performDrag(with: down)
    }

    override func mouseUp(with event: NSEvent) {
        if !didDragWindow {
            let local = convert(event.locationInWindow, from: nil)
            let flipped = CGPoint(x: local.x, y: bounds.height - local.y)
            onTapBackground?(flipped)
        }
        downEvent = nil
        didDragWindow = false
    }
}

// MARK: - Zero-Hit Flipped Layout Anchor Probe (Exact Window-Space Hit-Rect Tracking)

@MainActor
final class WindowProbeBox {
    weak var keyboard: CockpitKeyboard? { didSet { sync() } }
    weak var stageView: NSView? { didSet { sync() } }
    weak var popoverView: NSView? { didSet { sync() } }

    func sync() {
        keyboard?.stageView = stageView
        keyboard?.popoverView = popoverView
    }
}

struct LayoutProbeView: View {
    @Environment(\.restpadStaticSnapshot) private var staticSnapshot
    let onResolve: (NSView?) -> Void

    var body: some View {
        if staticSnapshot {
            Color.clear
        } else {
            LayoutProbeRepresentable(onResolve: onResolve)
        }
    }
}

private struct LayoutProbeRepresentable: NSViewRepresentable {
    let onResolve: (NSView?) -> Void

    func makeNSView(context: Context) -> LayoutProbeNSView {
        let v = LayoutProbeNSView()
        v.onResolve = onResolve
        return v
    }

    func updateNSView(_ nsView: LayoutProbeNSView, context: Context) {
        nsView.onResolve = onResolve
        if nsView.window != nil {
            onResolve(nsView)
        }
    }
}

final class LayoutProbeNSView: NSView {
    var onResolve: ((NSView?) -> Void)?

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onResolve?(window != nil ? self : nil)
    }
}

// MARK: - Crisp Geometric Line-Art Gamepad Key Badge

struct GamepadKeyGlyphView: View {
    @Environment(\.restpadLanguage) private var lang
    let input: GamepadInputID
    var accent: Color = SpatialTheme.ink

    var body: some View {
        switch input {
        case .triangle, .circle, .cross, .square:
            Canvas { ctx, size in
                let w = size.width, h = size.height
                let cx = w * 0.5, cy = h * 0.5
                let style = StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                switch input {
                case .triangle:
                    var p = Path()
                    p.move(to: CGPoint(x: cx, y: 1.8))
                    p.addLine(to: CGPoint(x: w - 1.6, y: h - 2.0))
                    p.addLine(to: CGPoint(x: 1.6, y: h - 2.0))
                    p.closeSubpath()
                    ctx.stroke(p, with: .color(accent), style: style)
                case .circle:
                    let r = min(w, h) * 0.36
                    ctx.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                               with: .color(accent), style: style)
                case .cross:
                    let d = min(w, h) * 0.30
                    var p = Path()
                    p.move(to: CGPoint(x: cx - d, y: cy - d)); p.addLine(to: CGPoint(x: cx + d, y: cy + d))
                    p.move(to: CGPoint(x: cx + d, y: cy - d)); p.addLine(to: CGPoint(x: cx - d, y: cy + d))
                    ctx.stroke(p, with: .color(accent), style: style)
                case .square:
                    let s = min(w, h) * 0.66
                    ctx.stroke(
                        Path(roundedRect: CGRect(x: cx - s * 0.5, y: cy - s * 0.5, width: s, height: s), cornerRadius: 1.6),
                        with: .color(accent),
                        style: style
                    )
                default:
                    break
                }
            }
            .frame(width: 13, height: 13)
            .accessibilityLabel(input.label(in: lang))

        case .dpadUp, .dpadDown, .dpadLeft, .dpadRight:
            Text(input.code(in: lang))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(accent)

        default:
            Text(input.code(in: lang))
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(accent)
        }
    }
}

// MARK: - Full-Window Frosted-Glass Backdrop (Native SwiftUI Ultra-Thin Material + Bright Luminous Frost)

struct FrostedModalBackdrop<ModalContent: View>: View {
    let onDismiss: () -> Void
    @ViewBuilder var modalContent: () -> ModalContent

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.white.opacity(0.46))
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    onDismiss()
                }

            modalContent()
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.white)
                        .shadow(color: SpatialTheme.modalShadow, radius: 40, x: 0, y: 18)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(SpatialTheme.hairline, lineWidth: 1)
                )
                .transition(.scale(scale: 0.96).combined(with: .opacity))
        }
        .transition(.opacity)
    }
}

// MARK: - Floating Pure-White HUD Card Surface

struct FloatingHUDCard<Content: View>: View {
    var cornerRadius: CGFloat = 15
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(SpatialTheme.cardFill)
                    .shadow(color: SpatialTheme.cardShadow, radius: 20, x: 0, y: 8)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(SpatialTheme.hairline, lineWidth: 1)
            )
    }
}

// MARK: - Minimal Custom Switch (Zero Stock SwiftUI Toggle)

struct SpatialSwitch: View {
    @Binding var isOn: Bool
    var accent: Color = SpatialTheme.cobalt

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                isOn.toggle()
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? accent : SpatialTheme.hairline)
                    .frame(width: 34, height: 18)

                Circle()
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.14), radius: 2, y: 1)
                    .frame(width: 14, height: 14)
                    .padding(2)
            }
            .frame(width: 42, height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Minimal Precision Hairline Slider (Zero Stock SwiftUI Slider, 0.01 Stepper + Keyboard Focus)

struct SpatialHairlineSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let readout: String
    var step: Double = 0.01
    var accent: Color = SpatialTheme.cobalt
    var isFocused: Bool = false
    var onFocus: (() -> Void)? = nil

    @State private var isHovered = false

    private var fraction: Double {
        let span = max(0.0001, range.upperBound - range.lowerBound)
        return min(max((value - range.lowerBound) / span, 0), 1)
    }

    private var showSteppers: Bool {
        isHovered || isFocused
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                if isFocused {
                    Circle()
                        .fill(accent)
                        .frame(width: 5, height: 5)
                }
                Text(title)
                    .font(.system(size: 11.5, weight: isFocused ? .semibold : .medium))
                    .foregroundStyle(isFocused ? accent : SpatialTheme.inkSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                HStack(spacing: 1) {
                    microStepButton(kind: .minus, delta: -step)
                        .opacity(showSteppers ? 1 : 0)
                        .allowsHitTesting(showSteppers)
                    Text(readout)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced).monospacedDigit())
                        .foregroundStyle(SpatialTheme.ink)
                        .frame(minWidth: 38, alignment: showSteppers ? .center : .trailing)
                    if showSteppers {
                        microStepButton(kind: .plus, delta: step)
                    }
                }
                .animation(.easeOut(duration: 0.14), value: showSteppers)
            }
            .frame(height: 18)

            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let thumbX = CGFloat(fraction) * w

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(SpatialTheme.hairlineStrong.opacity(0.8))
                        .frame(height: 1.5)

                    Capsule()
                        .fill(accent)
                        .frame(width: max(0, thumbX), height: 2)

                    ZStack {
                        if isFocused {
                            Circle()
                                .fill(accent.opacity(0.15))
                                .frame(width: 17, height: 17)
                        }
                        Circle()
                            .fill(Color.white)
                            .overlay(Circle().stroke(accent, lineWidth: isFocused ? 2.0 : 1.7))
                            .shadow(color: Color.black.opacity(0.08), radius: 2, y: 1)
                            .frame(width: 11, height: 11)
                    }
                    .frame(width: 17, height: 17)
                    .offset(x: min(max(thumbX - 8.5, -3), w - 14))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            onFocus?()
                            let ratio = min(max(Double(drag.location.x / w), 0), 1)
                            let raw = range.lowerBound + ratio * (range.upperBound - range.lowerBound)
                            value = RestpadConfig.quantize(raw, step: step, range: range)
                        }
                )
            }
            .frame(height: 18)
        }
        .onHover { isHovered = $0 }
    }

    private func microStepButton(kind: SpatialGlyphKind, delta: Double) -> some View {
        Button {
            onFocus?()
            value = RestpadConfig.quantize(value + delta, step: step, range: range)
        } label: {
            SpatialIcon(kind: kind, size: 9.5, strokeWidth: 2.1)
                .foregroundStyle(isFocused ? accent : SpatialTheme.inkMuted)
                .frame(width: 17, height: 17)
                .background(Circle().fill(isFocused ? accent.opacity(0.09) : SpatialTheme.cardSubtleFill))
                .overlay(Circle().strokeBorder(isFocused ? accent.opacity(0.28) : SpatialTheme.hairline, lineWidth: 0.8))
                .padding(2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Minimal Pill Button

struct SpatialPillButton: View {
    let title: String
    var icon: SpatialGlyphKind? = nil
    var trailingShortcut: String? = nil
    var accent: Color = SpatialTheme.ink
    var emphasized: Bool = false
    var solid: Bool = false
    let action: () -> Void

    var body: some View {
        let iconTint = solid ? Color.white : ((emphasized || accent != SpatialTheme.ink) ? accent : SpatialTheme.inkSecondary)
        let textTint = solid ? Color.white : accent

        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    SpatialIcon(kind: icon, size: 14, strokeWidth: 1.75)
                        .foregroundStyle(iconTint)
                }
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(textTint)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if let trailingShortcut {
                    Text(trailingShortcut)
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(solid ? Color.white.opacity(0.82) : SpatialTheme.inkMuted)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(solid ? accent : (emphasized ? accent.opacity(0.09) : SpatialTheme.cardSubtleFill))
            )
            .overlay(
                Capsule()
                    .strokeBorder(solid ? Color.clear : (emphasized ? accent.opacity(0.35) : SpatialTheme.hairline), lineWidth: 1)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
