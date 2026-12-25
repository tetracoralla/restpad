import AppKit
import RestpadCore
import SwiftUI

enum DualSenseArtworkLoader {
    static let image: NSImage? = {
        if let url = Bundle.main.url(forResource: "DualSenseLineArt", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        let fm = FileManager.default
        let candidates = [
            URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/DualSenseLineArt.png"),
            Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("Resources/DualSenseLineArt.png"),
        ]
        for url in candidates where fm.fileExists(atPath: url.path) {
            if let img = NSImage(contentsOf: url) {
                return img
            }
        }
        return nil
    }()
}

/// Sculptural PS5 DualSense hero canvas with 3D pointer-tracking parallax tilt,
/// soothing slate line-art, calibrated live hardware feedback, and single-layer
/// deterministic geometric hit-testing across all 18 physical controls.
struct DualSenseStageView: View {
    let telemetry: LiveTelemetrySnapshot
    let config: RestpadConfig
    var selectedInput: GamepadInputID? = nil
    var highlightedInputs: Set<GamepadInputID> = []
    var interactive: Bool = true
    var enableParallax: Bool = true
    var showPrismaticRimLight: Bool = false
    var externalParallaxOffset: CGPoint? = nil
    var onStageProbeView: ((NSView?) -> Void)? = nil
    var onSelectInput: ((GamepadInputID?) -> Void)? = nil

    private static let stageCoordinateSpace = "DualSenseStage"

    @State private var hoverOffset: CGPoint = .zero
    @State private var hoveredInput: GamepadInputID?
    @State private var lastHoverScreenPoint: CGPoint? = nil

    private var effectiveParallax: CGPoint {
        guard enableParallax else { return .zero }
        return externalParallaxOffset ?? hoverOffset
    }

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)
            let parallax = effectiveParallax

            ZStack {
                if let img = DualSenseArtworkLoader.image {
                    Image(nsImage: img)
                        .resizable()
                        .interpolation(.high)
                        .antialiased(true)
                        .frame(width: w, height: h)
                }

                if showPrismaticRimLight {
                    prismaticRimLightOverlay(width: w, height: h, parallax: parallax)
                }

                liveTelemetryOverlay(width: w, height: h)
            }
            .frame(width: w, height: h)
            .stageProjection(
                parallax: parallax,
                enabled: enableParallax,
                shadowColor: SpatialTheme.ink.opacity(0.055),
                shadowRadius: 24,
                shadowX: -parallax.x * 12.0,
                shadowY: 13.0 - parallax.y * 8.5
            )
            .allowsHitTesting(false)
            .overlay {
                if interactive, selectedInput == nil, let activeTip = hoveredInput ?? telemetry.lastPressedInput {
                    hoverTooltip(for: activeTip, width: w, height: h, parallax: parallax)
                        .allowsHitTesting(false)
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                }
            }
            .overlay {
                if interactive {
                    LayoutProbeView { onStageProbeView?($0) }
                        .frame(width: w, height: h)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if interactive {
                    interactionSurface(width: w, height: h)
                }
            }
            .coordinateSpace(name: Self.stageCoordinateSpace)
            .onChange(of: enableParallax) { _, enabled in
                if !enabled {
                    hoverOffset = .zero
                    hoveredInput = nil
                    lastHoverScreenPoint = nil
                }
            }
            .onChange(of: effectiveParallax) { _, updatedParallax in
                guard interactive, let pt = lastHoverScreenPoint else { return }
                let hit = DualSenseLayoutMap.hitTestProjected(
                    screenPoint: pt,
                    stageSize: CGSize(width: w, height: h),
                    parallax: updatedParallax,
                    parallaxEnabled: enableParallax,
                    prior: hoveredInput,
                    splitTouchpad: config.touchpadSplitClickEnabled
                )
                if hit != hoveredInput {
                    withAnimation(.easeOut(duration: 0.12)) { hoveredInput = hit }
                }
            }
        }
        .aspectRatio(CGFloat(DualSenseLayoutMap.aspectRatio), contentMode: .fit)
    }

    private func interactionSurface(width w: CGFloat, height h: CGFloat) -> some View {
        let hitBleed: CGFloat = 44
        return Color.clear
            .frame(width: w + hitBleed * 2, height: h + hitBleed * 2)
            .contentShape(Rectangle())
            .onContinuousHover(coordinateSpace: .named(Self.stageCoordinateSpace)) { phase in
                switch phase {
                case .active(let screenPt):
                    lastHoverScreenPoint = screenPt
                    if enableParallax && externalParallaxOffset == nil {
                        let nx = min(max((screenPt.x / w) * 2.0 - 1.0, -1.0), 1.0)
                        let ny = min(max((screenPt.y / h) * 2.0 - 1.0, -1.0), 1.0)
                        hoverOffset = CGPoint(x: nx, y: ny)
                    }
                    let hit = DualSenseLayoutMap.hitTestProjected(
                        screenPoint: screenPt,
                        stageSize: CGSize(width: w, height: h),
                        parallax: effectiveParallax,
                        parallaxEnabled: enableParallax,
                        prior: hoveredInput,
                        splitTouchpad: config.touchpadSplitClickEnabled
                    )
                    if hit != hoveredInput {
                        withAnimation(.easeOut(duration: 0.12)) { hoveredInput = hit }
                    }
                case .ended:
                    lastHoverScreenPoint = nil
                    if externalParallaxOffset == nil {
                        hoverOffset = .zero
                    }
                    if hoveredInput != nil {
                        withAnimation(.easeOut(duration: 0.14)) {
                            hoveredInput = nil
                        }
                    }
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.stageCoordinateSpace))
                    .onEnded { value in
                        guard hypot(value.translation.width, value.translation.height) <= 16 else { return }
                        let screenPt = value.location
                        let hit = DualSenseLayoutMap.hitTestProjected(
                            screenPoint: screenPt,
                            stageSize: CGSize(width: w, height: h),
                            parallax: effectiveParallax,
                            parallaxEnabled: enableParallax,
                            prior: hoveredInput,
                            splitTouchpad: config.touchpadSplitClickEnabled
                        )
                        onSelectInput?(hit)
                    }
            )
            .position(x: w * 0.5, y: h * 0.5)
    }

    private func prismaticRimLightOverlay(width: CGFloat, height: CGFloat, parallax: CGPoint) -> some View {
        Canvas { ctx, size in
            StageSkinPasses.drawLocalPrismControllerRimLight(ctx: &ctx, size: size, parallax: parallax)
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
    }

    // MARK: - Live Physical Telemetry Canvas Overlay

    private var layerAccent: Color? {
        switch telemetry.activeModifierLayer {
        case .chord: return SpatialTheme.amber
        case .fastChord: return SpatialTheme.violet
        case .primary, nil: return nil
        }
    }

    private func liveTelemetryOverlay(width: CGFloat, height: CGFloat) -> some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let stickAccent = layerAccent ?? SpatialTheme.cobalt

            drawStickOverlay(
                ctx: &ctx,
                center: CGPoint(x: DualSenseLayoutMap.leftStickCenter.x * w, y: DualSenseLayoutMap.leftStickCenter.y * h),
                radius: CGFloat(DualSenseLayoutMap.stickRadiusFraction) * w,
                stick: telemetry.leftStick,
                deadzone: config.deadzone,
                accent: stickAccent
            )
            drawStickOverlay(
                ctx: &ctx,
                center: CGPoint(x: DualSenseLayoutMap.rightStickCenter.x * w, y: DualSenseLayoutMap.rightStickCenter.y * h),
                radius: CGFloat(DualSenseLayoutMap.stickRadiusFraction) * w,
                stick: telemetry.rightStick,
                deadzone: max(config.deadzone, 0.10),
                accent: stickAccent
            )

            if config.touchpadSplitClickEnabled {
                var seam = Path()
                seam.move(to: CGPoint(x: 0.5 * w, y: (39.0 / 633.0) * h))
                seam.addLine(to: CGPoint(x: 0.5 * w, y: (219.0 / 633.0) * h))
                ctx.stroke(
                    seam,
                    with: .color(Color(red: 0.557, green: 0.616, blue: 0.690).opacity(0.46)),
                    style: StrokeStyle(lineWidth: 1.0, lineCap: .round, dash: [3.5, 3.5])
                )
            }

            if telemetry.touchpadActive {
                let tp = DualSenseLayoutMap.touchpadRect
                let tx = (tp.midX + telemetry.touchpadPoint.x * tp.width * 0.45) * w
                let ty = (tp.midY - telemetry.touchpadPoint.y * tp.height * 0.45) * h
                var cross = Path()
                cross.move(to: CGPoint(x: tx - 6, y: ty)); cross.addLine(to: CGPoint(x: tx + 6, y: ty))
                cross.move(to: CGPoint(x: tx, y: ty - 6)); cross.addLine(to: CGPoint(x: tx, y: ty + 6))
                ctx.stroke(cross, with: .color(SpatialTheme.cobalt), lineWidth: 1.1)
                ctx.stroke(Path(ellipseIn: CGRect(x: tx - 3.5, y: ty - 3.5, width: 7, height: 7)), with: .color(SpatialTheme.cobalt), lineWidth: 1.3)
            }

            let activeMod = telemetry.activeModifierLayer
            let revealAccent = layerAccent

            for input in GamepadInputID.activeCases(splitTouchpad: config.touchpadSplitClickEnabled) {
                let pressed = telemetry.pressedInputs.contains(input)
                let selected = (selectedInput == input)
                let guided = highlightedInputs.contains(input)
                let hovered = (hoveredInput == input)
                let layerBinding: ButtonBinding = switch activeMod {
                case .chord: config.chordBinding(for: input)
                case .fastChord: config.fastChordBinding(for: input)
                case .primary, nil: .none
                }
                let chordRevealed = !layerBinding.isUnbound
                guard pressed || selected || guided || hovered || chordRevealed else { continue }

                let strong = pressed || selected || guided
                let accent: Color
                if chordRevealed && !selected && !guided, let revealAccent {
                    accent = pressed ? revealAccent : revealAccent.opacity(0.85)
                } else {
                    accent = strong ? SpatialTheme.cobalt : SpatialTheme.cobalt.opacity(0.75)
                }

                if let contour = DualSenseLayoutMap.contourPath(for: input) {
                    let shape = Path(contour).applying(.init(scaleX: w, y: h))
                    ctx.fill(shape, with: .color(accent.opacity(guided ? 0.16 : (strong || chordRevealed ? 0.11 : 0.075))))
                    if strong {
                        ctx.stroke(
                            shape,
                            with: .color(accent.opacity(0.24)),
                            style: StrokeStyle(lineWidth: 4.0, lineCap: .round, lineJoin: .round)
                        )
                    }
                    ctx.stroke(
                        shape,
                        with: .color(accent),
                        style: StrokeStyle(lineWidth: strong ? 1.65 : (chordRevealed ? 1.45 : 1.25), lineCap: .round, lineJoin: .round)
                    )
                } else {
                    let a = DualSenseLayoutMap.anchor(for: input)
                    let center = CGPoint(x: CGFloat(a.u) * w, y: CGFloat(a.v) * h)
                    let rad = max(10, CGFloat(a.radiusFraction) * w)
                    if strong || chordRevealed {
                        let halo = CGRect(x: center.x - rad * 1.15, y: center.y - rad * 1.15, width: rad * 2.3, height: rad * 2.3)
                        ctx.fill(Path(ellipseIn: halo), with: .color(accent.opacity(guided ? 0.16 : 0.11)))
                    }
                    let ring = CGRect(x: center.x - rad * 0.88, y: center.y - rad * 0.88, width: rad * 1.76, height: rad * 1.76)
                    ctx.stroke(Path(ellipseIn: ring), with: .color(accent), lineWidth: strong ? 1.6 : (chordRevealed ? 1.4 : 1.15))
                }
            }
        }
        .frame(width: width, height: height)
    }

    private func drawStickOverlay(
        ctx: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        stick: CGPoint,
        deadzone: Double,
        accent: Color
    ) {
        let mag = hypot(stick.x, stick.y)
        guard mag > deadzone else { return }

        let ring = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        ctx.stroke(Path(ellipseIn: ring), with: .color(accent.opacity(0.55)), lineWidth: 1.3)

        let tip = CGPoint(
            x: center.x + stick.x * (radius * 0.80),
            y: center.y - stick.y * (radius * 0.80)
        )
        var line = Path()
        line.move(to: center)
        line.addLine(to: tip)
        ctx.stroke(line, with: .color(accent), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

        let dot = CGRect(x: tip.x - 3.2, y: tip.y - 3.2, width: 6.4, height: 6.4)
        ctx.fill(Path(ellipseIn: dot), with: .color(accent))
    }

    // MARK: - Minimal Whisper Tooltip on Hover / Press

    private func hoverTooltip(for input: GamepadInputID, width: CGFloat, height: CGFloat, parallax: CGPoint) -> some View {
        let lang = config.language.resolved()
        let primary = config.binding(for: input)
        let slowChord = config.chordBinding(for: input)
        let fastChord = config.fastChordBinding(for: input)
        let activeMod = telemetry.activeModifierLayer
        let position = DualSenseLayoutMap.tooltipCenter(
            for: input,
            size: CGSize(width: width, height: height),
            parallax: parallax,
            parallaxEnabled: enableParallax
        )

        let primaryColor: Color = primary == .sniperHold ? SpatialTheme.amber
            : primary == .turboHold ? SpatialTheme.violet
            : (primary.isUnbound ? SpatialTheme.inkMuted : SpatialTheme.ink)

        let showsSlowChord = activeMod == .chord && !slowChord.isUnbound
        let showsFastChord = !showsSlowChord && activeMod == .fastChord && !fastChord.isUnbound
        let borderColor: Color = showsSlowChord ? SpatialTheme.amber.opacity(0.45)
            : showsFastChord ? SpatialTheme.violet.opacity(0.45)
            : SpatialTheme.hairline

        return HStack(spacing: 5) {
            if showsSlowChord {
                GamepadKeyGlyphView(input: input, accent: SpatialTheme.amber)
                Text(slowChord.shortTitle(in: lang))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(SpatialTheme.amber)
            } else if showsFastChord {
                GamepadKeyGlyphView(input: input, accent: SpatialTheme.violet)
                Text(fastChord.shortTitle(in: lang))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(SpatialTheme.violet)
            } else {
                GamepadKeyGlyphView(input: input, accent: SpatialTheme.cobalt)
                Text(config.displayTitle(for: primary, in: lang))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(primaryColor)
                if !slowChord.isUnbound {
                    Text(slowChord.shortTitle(in: lang))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(SpatialTheme.amber)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(SpatialTheme.amberSoft))
                }
                if !fastChord.isUnbound {
                    Text(fastChord.shortTitle(in: lang))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(SpatialTheme.violet)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(SpatialTheme.violetSoft))
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Color.white.opacity(0.96))
                .shadow(color: SpatialTheme.cardShadow, radius: 10, y: 4)
        )
        .overlay(Capsule().strokeBorder(borderColor, lineWidth: 1))
        .lineLimit(1)
        .frame(maxWidth: 180)
        .position(position)
    }
}
