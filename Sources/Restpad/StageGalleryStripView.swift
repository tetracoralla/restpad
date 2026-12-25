import AppKit
import RestpadCore
import SwiftUI

// MARK: - Bespoke Minimalist Vector Micro-Preview Glyph for Each Stage Skin

struct StageThemeMicroPreview: View {
    let theme: ResolvedStageTheme
    var active: Bool = false

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let cx = w * 0.5
            let cy = h * 0.5
            let primary = active ? SpatialTheme.cobalt : SpatialTheme.inkSecondary.opacity(0.86)
            let secondary = active ? SpatialTheme.cobalt.opacity(0.42) : SpatialTheme.inkMuted.opacity(0.50)
            let line = StrokeStyle(lineWidth: 1.05, lineCap: .round, lineJoin: .round)
            let fine = StrokeStyle(lineWidth: 0.85, lineCap: .round, lineJoin: .round)

            switch theme.preset {
            case .constructRipple:
                for (r, alpha) in [(h * 0.42, 0.36), (h * 0.28, 0.65), (h * 0.14, 0.95)] {
                    ctx.stroke(
                        Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                        with: .color(primary.opacity(alpha)),
                        style: fine
                    )
                }
                var cross = Path()
                cross.move(to: CGPoint(x: cx - w * 0.34, y: cy)); cross.addLine(to: CGPoint(x: cx - h * 0.46, y: cy))
                cross.move(to: CGPoint(x: cx + h * 0.46, y: cy)); cross.addLine(to: CGPoint(x: cx + w * 0.34, y: cy))
                ctx.stroke(cross, with: .color(secondary), style: fine)

            case .floatingSketch:
                var segs = Path()
                segs.move(to: CGPoint(x: cx - 15, y: cy - 5)); segs.addLine(to: CGPoint(x: cx - 8, y: cy - 9))
                segs.move(to: CGPoint(x: cx + 9, y: cy + 8)); segs.addLine(to: CGPoint(x: cx + 16, y: cy + 3))
                segs.move(to: CGPoint(x: cx - 12, y: cy + 6)); segs.addLine(to: CGPoint(x: cx - 4, y: cy + 6))
                ctx.stroke(segs, with: .color(secondary), style: line)
                ctx.stroke(Path(ellipseIn: CGRect(x: cx + 7, y: cy - 8, width: 5.5, height: 5.5)), with: .color(primary), style: line)
                var tri = Path()
                tri.move(to: CGPoint(x: cx - 2, y: cy - 4))
                tri.addLine(to: CGPoint(x: cx + 2, y: cy + 2))
                tri.addLine(to: CGPoint(x: cx - 6, y: cy + 2))
                tri.closeSubpath()
                ctx.stroke(tri, with: .color(primary.opacity(0.75)), style: fine)

            case .vernier:
                var corners = Path()
                let dx = w * 0.32, dy = h * 0.34, arm: CGFloat = 4.5
                for sx: CGFloat in [-1, 1] {
                    for sy: CGFloat in [-1, 1] {
                        let x = cx + sx * dx, y = cy + sy * dy
                        corners.move(to: CGPoint(x: x - sx * arm, y: y))
                        corners.addLine(to: CGPoint(x: x, y: y))
                        corners.addLine(to: CGPoint(x: x, y: y - sy * arm))
                    }
                }
                ctx.stroke(corners, with: .color(secondary), style: fine)
                var arcs = Path()
                arcs.addArc(center: CGPoint(x: cx, y: cy), radius: h * 0.42, startAngle: .degrees(-28), endAngle: .degrees(28), clockwise: false)
                arcs.move(to: CGPoint(x: cx - h * 0.42 * cos(0.49), y: cy - h * 0.42 * sin(0.49)))
                arcs.addArc(center: CGPoint(x: cx, y: cy), radius: h * 0.42, startAngle: .degrees(152), endAngle: .degrees(208), clockwise: false)
                ctx.stroke(arcs, with: .color(primary), style: line)

            case .causticPrism:
                var tri = Path()
                tri.move(to: CGPoint(x: cx - 4, y: cy - 8))
                tri.addLine(to: CGPoint(x: cx + 4, y: cy + 7))
                tri.addLine(to: CGPoint(x: cx - 12, y: cy + 7))
                tri.closeSubpath()
                ctx.stroke(tri, with: .color(primary), style: line)
                var rays = Path()
                rays.move(to: CGPoint(x: cx - 20, y: cy + 3)); rays.addLine(to: CGPoint(x: cx - 8, y: cy))
                rays.move(to: CGPoint(x: cx, y: cy - 1)); rays.addLine(to: CGPoint(x: cx + 19, y: cy - 5))
                rays.move(to: CGPoint(x: cx + 1, y: cy + 1)); rays.addLine(to: CGPoint(x: cx + 19, y: cy + 1))
                rays.move(to: CGPoint(x: cx + 2, y: cy + 3)); rays.addLine(to: CGPoint(x: cx + 18, y: cy + 7))
                ctx.stroke(rays, with: .color(secondary), style: fine)

            case .magneticField:
                let rx = w * 0.16, ry = h * 0.34
                ctx.stroke(Path(ellipseIn: CGRect(x: cx - rx * 1.9, y: cy - ry, width: rx * 1.85, height: ry * 2)), with: .color(secondary), style: fine)
                ctx.stroke(Path(ellipseIn: CGRect(x: cx + rx * 0.05, y: cy - ry, width: rx * 1.85, height: ry * 2)), with: .color(secondary), style: fine)
                var needle = Path()
                needle.move(to: CGPoint(x: cx - 2, y: cy - 5)); needle.addLine(to: CGPoint(x: cx + 2, y: cy + 5))
                ctx.stroke(needle, with: .color(primary), style: line)

            case .celestialAstrolabe:
                var orbit = Path(ellipseIn: CGRect(x: cx - 18, y: cy - 7, width: 36, height: 14))
                orbit = orbit.applying(CGAffineTransform(translationX: cx, y: cy).rotated(by: -0.34).translatedBy(x: -cx, y: -cy))
                ctx.stroke(orbit, with: .color(primary), style: line)
                var orbit2 = Path(ellipseIn: CGRect(x: cx - 15, y: cy - 6, width: 30, height: 12))
                orbit2 = orbit2.applying(CGAffineTransform(translationX: cx, y: cy).rotated(by: 0.42).translatedBy(x: -cx, y: -cy))
                ctx.stroke(orbit2, with: .color(secondary), style: fine)
                ctx.fill(Path(ellipseIn: CGRect(x: cx + 11, y: cy - 6.5, width: 3.4, height: 3.4)), with: .color(primary))

            case .aeroContours:
                for side: CGFloat in [-1, 1] {
                    for dx: CGFloat in [7, 13] {
                        var stream = Path()
                        stream.move(to: CGPoint(x: cx + side * (dx - 2), y: cy - 10))
                        stream.addCurve(
                            to: CGPoint(x: cx + side * (dx - 2), y: cy + 10),
                            control1: CGPoint(x: cx + side * (dx + 6), y: cy - 4),
                            control2: CGPoint(x: cx + side * (dx + 6), y: cy + 4)
                        )
                        ctx.stroke(stream, with: .color(dx == 7 ? primary : secondary), style: fine)
                    }
                }

            case .lissajousHarmonic:
                var base = Path()
                base.move(to: CGPoint(x: cx - 19, y: cy)); base.addLine(to: CGPoint(x: cx + 19, y: cy))
                ctx.stroke(base, with: .color(secondary), style: fine)
                for sgn: CGFloat in [-1, 1] {
                    var wave = Path()
                    let steps = 32
                    for i in 0...steps {
                        let u = Double(i) / Double(steps)
                        let px = cx - 18 + CGFloat(u) * 36
                        let py = cy + sgn * CGFloat(sin(2.0 * Double.pi * u)) * 6.5
                        if i == 0 { wave.move(to: CGPoint(x: px, y: py)) } else { wave.addLine(to: CGPoint(x: px, y: py)) }
                    }
                    ctx.stroke(wave, with: .color(primary), style: line)
                }
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 1.25, y: cy - 1.25, width: 2.5, height: 2.5)), with: .color(primary))

            case .sunsetHorizon:
                let r = h * 0.34
                var dome = Path()
                dome.addArc(center: CGPoint(x: cx, y: cy + 1), radius: r, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                ctx.stroke(dome, with: .color(primary), style: line)
                var bars = Path()
                bars.move(to: CGPoint(x: cx - r * 1.15, y: cy + 3)); bars.addLine(to: CGPoint(x: cx + r * 1.15, y: cy + 3))
                bars.move(to: CGPoint(x: cx - r * 0.85, y: cy + 6.5)); bars.addLine(to: CGPoint(x: cx + r * 0.85, y: cy + 6.5))
                bars.move(to: CGPoint(x: cx - r * 0.50, y: cy + 9.5)); bars.addLine(to: CGPoint(x: cx + r * 0.50, y: cy + 9.5))
                ctx.stroke(bars, with: .color(secondary), style: fine)

            case .ballisticReticle:
                var cross = Path()
                cross.move(to: CGPoint(x: cx - 19, y: cy)); cross.addLine(to: CGPoint(x: cx - 6, y: cy))
                cross.move(to: CGPoint(x: cx + 6, y: cy)); cross.addLine(to: CGPoint(x: cx + 19, y: cy))
                cross.move(to: CGPoint(x: cx, y: cy - 10)); cross.addLine(to: CGPoint(x: cx, y: cy - 4))
                ctx.stroke(cross, with: .color(primary), style: line)
                var drop = Path()
                drop.move(to: CGPoint(x: cx - 3, y: cy + 3)); drop.addLine(to: CGPoint(x: cx + 3, y: cy + 3))
                drop.move(to: CGPoint(x: cx - 5, y: cy + 7)); drop.addLine(to: CGPoint(x: cx + 5, y: cy + 7))
                ctx.stroke(drop, with: .color(secondary), style: fine)
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 1.4, y: cy - 1.4, width: 2.8, height: 2.8)), with: .color(primary))

            case .spiritHorizon:
                var wings = Path()
                wings.move(to: CGPoint(x: cx - 19, y: cy)); wings.addLine(to: CGPoint(x: cx - 6, y: cy)); wings.addLine(to: CGPoint(x: cx - 6, y: cy + 3))
                wings.move(to: CGPoint(x: cx + 19, y: cy)); wings.addLine(to: CGPoint(x: cx + 6, y: cy)); wings.addLine(to: CGPoint(x: cx + 6, y: cy + 3))
                ctx.stroke(wings, with: .color(primary), style: line)
                var rungs = Path()
                rungs.move(to: CGPoint(x: cx - 12, y: cy - 5)); rungs.addLine(to: CGPoint(x: cx - 7, y: cy - 5))
                rungs.move(to: CGPoint(x: cx + 7, y: cy - 5)); rungs.addLine(to: CGPoint(x: cx + 12, y: cy - 5))
                rungs.move(to: CGPoint(x: cx - 12, y: cy + 5)); rungs.addLine(to: CGPoint(x: cx - 7, y: cy + 5))
                rungs.move(to: CGPoint(x: cx + 7, y: cy + 5)); rungs.addLine(to: CGPoint(x: cx + 12, y: cy + 5))
                ctx.stroke(rungs, with: .color(secondary), style: fine)

            case .arcaneAstrolabe:
                let gold = Color(red: 0.835, green: 0.596, blue: 0.196)
                let amethyst = Color(red: 0.494, green: 0.416, blue: 0.898)
                let ringGrad = Gradient(colors: [
                    active ? amethyst.opacity(0.95) : amethyst.opacity(0.65),
                    active ? gold.opacity(0.95) : gold.opacity(0.68),
                ])
                ctx.stroke(
                    Path(ellipseIn: CGRect(x: cx - 16.5, y: cy - 9.2, width: 33, height: 18.4)),
                    with: .linearGradient(ringGrad, startPoint: CGPoint(x: cx - 16.5, y: cy), endPoint: CGPoint(x: cx + 16.5, y: cy)),
                    style: fine
                )
                ctx.stroke(
                    Path(ellipseIn: CGRect(x: cx - 13.5, y: cy - 7.4, width: 27, height: 14.8)),
                    with: .color(secondary),
                    style: StrokeStyle(lineWidth: 0.65, lineCap: .round)
                )
                var star = Path()
                let rx: CGFloat = 13.2, ry: CGFloat = 7.2
                for i in 0..<8 {
                    let a0 = (Double(i) * 45.0) * .pi / 180.0
                    let a1 = (Double((i + 3) % 8) * 45.0) * .pi / 180.0
                    star.move(to: CGPoint(x: cx + rx * CGFloat(cos(a0)), y: cy + ry * CGFloat(sin(a0))))
                    star.addLine(to: CGPoint(x: cx + rx * CGFloat(cos(a1)), y: cy + ry * CGFloat(sin(a1))))
                }
                ctx.stroke(star, with: .color(primary.opacity(0.75)), style: StrokeStyle(lineWidth: 0.72, lineCap: .round))
                for (dx, dy, col) in [
                    (CGFloat(-15.0), CGFloat(1.8), amethyst),
                    (CGFloat(0.0), CGFloat(8.3), gold),
                    (CGFloat(15.0), CGFloat(1.8), gold),
                ] {
                    let dot = Path(ellipseIn: CGRect(x: cx + dx - 2.3, y: cy + dy - 2.3, width: 4.6, height: 4.6))
                    ctx.fill(dot, with: .color(.white))
                    ctx.stroke(dot, with: .color(col.opacity(active ? 0.95 : 0.75)), style: StrokeStyle(lineWidth: 0.85))
                }

            case .trilaneManifold:
                let board = Path(roundedRect: CGRect(x: cx - 14, y: cy - 9, width: 28, height: 18), cornerRadius: 3)
                ctx.stroke(board, with: .color(secondary), style: fine)
                var lanes = Path()
                lanes.move(to: CGPoint(x: cx - 13, y: cy + 8)); lanes.addLine(to: CGPoint(x: cx + 13, y: cy - 8))
                ctx.stroke(lanes, with: .color(primary), style: fine)
                var river = Path()
                river.move(to: CGPoint(x: cx - 11, y: cy - 7))
                river.addCurve(to: CGPoint(x: cx + 11, y: cy + 7), control1: CGPoint(x: cx - 2, y: cy - 5), control2: CGPoint(x: cx + 2, y: cy + 5))
                ctx.stroke(river, with: .color(secondary), style: StrokeStyle(lineWidth: 0.85, lineCap: .round, dash: [2, 2]))
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 13.5, y: cy + 5.5, width: 3.0, height: 3.0)), with: .color(primary))
                ctx.fill(Path(ellipseIn: CGRect(x: cx + 10.5, y: cy - 8.5, width: 3.0, height: 3.0)), with: .color(primary))

            case .hexFrontier:
                func drawHex(center: CGPoint, r: CGFloat, color: Color) {
                    var hex = Path()
                    for i in 0..<6 {
                        let a = Double(i) * Double.pi / 3.0
                        let p = CGPoint(x: center.x + r * CGFloat(cos(a)), y: center.y + r * 0.78 * CGFloat(sin(a)))
                        if i == 0 { hex.move(to: p) } else { hex.addLine(to: p) }
                    }
                    hex.closeSubpath()
                    ctx.stroke(hex, with: .color(color), style: fine)
                }
                drawHex(center: CGPoint(x: cx - 8, y: cy + 2), r: 6.2, color: secondary)
                drawHex(center: CGPoint(x: cx + 1.5, y: cy - 2.5), r: 6.2, color: primary)
                drawHex(center: CGPoint(x: cx + 11, y: cy + 2), r: 6.2, color: secondary)
                var path = Path()
                path.move(to: CGPoint(x: cx - 8, y: cy + 2))
                path.addLine(to: CGPoint(x: cx + 1.5, y: cy - 2.5))
                ctx.stroke(path, with: .color(primary), style: line)

            case .wildernessIsolines:
                let ochre = Color(red: 0.812, green: 0.584, blue: 0.243)
                let sheikahCyan = Color(red: 0.196, green: 0.686, blue: 0.910)
                // Asymmetric 3D contour ridges (west plateau + east peak)
                var westRidge = Path()
                westRidge.move(to: CGPoint(x: cx - 18, y: cy + 6))
                westRidge.addCurve(
                    to: CGPoint(x: cx - 4, y: cy - 3),
                    control1: CGPoint(x: cx - 15, y: cy - 5),
                    control2: CGPoint(x: cx - 9, y: cy - 7)
                )
                westRidge.addCurve(
                    to: CGPoint(x: cx - 12, y: cy + 8),
                    control1: CGPoint(x: cx - 2, y: cy + 2),
                    control2: CGPoint(x: cx - 6, y: cy + 7)
                )
                ctx.stroke(westRidge, with: .color(secondary), style: fine)

                for (scale, col) in [(1.0, secondary), (0.62, active ? ochre.opacity(0.95) : ochre.opacity(0.68))] {
                    var ridge = Path(ellipseIn: CGRect(
                        x: cx + 7.5 - 10.5 * scale,
                        y: cy - 0.5 - 6.0 * scale,
                        width: 21.0 * scale,
                        height: 12.0 * scale
                    ))
                    ridge = ridge.applying(
                        CGAffineTransform(translationX: cx + 7.5, y: cy - 0.5)
                            .rotated(by: -0.34)
                            .translatedBy(x: -(cx + 7.5), y: -(cy - 0.5))
                    )
                    ctx.stroke(ridge, with: .color(col), style: fine)
                }

                // Winding dotted explorer trail across the valley
                var trail = Path()
                trail.move(to: CGPoint(x: cx - 13, y: cy + 5))
                trail.addCurve(
                    to: CGPoint(x: cx + 8, y: cy - 1),
                    control1: CGPoint(x: cx - 4, y: cy + 7),
                    control2: CGPoint(x: cx + 2, y: cy + 3)
                )
                ctx.stroke(trail, with: .color(active ? sheikahCyan : primary.opacity(0.85)),
                           style: StrokeStyle(lineWidth: 0.9, lineCap: .round, dash: [1.6, 2.2]))

                // Floating summit waypoint kite-diamond pin
                let px = cx + 8.5, py = cy - 4.5
                var pin = Path()
                pin.move(to: CGPoint(x: px, y: py - 3.6))
                pin.addLine(to: CGPoint(x: px + 2.2, y: py))
                pin.addLine(to: CGPoint(x: px, y: py + 2.8))
                pin.addLine(to: CGPoint(x: px - 2.2, y: py))
                pin.closeSubpath()
                ctx.fill(pin, with: .color(.white))
                ctx.stroke(pin, with: .color(active ? ochre : primary), style: StrokeStyle(lineWidth: 0.85, lineJoin: .round))

            case nil:
                // Custom W3C SVG skin badge
                var frame = Path()
                frame.move(to: CGPoint(x: cx, y: cy - 8))
                frame.addLine(to: CGPoint(x: cx + 11, y: cy))
                frame.addLine(to: CGPoint(x: cx, y: cy + 8))
                frame.addLine(to: CGPoint(x: cx - 11, y: cy))
                frame.closeSubpath()
                ctx.stroke(frame, with: .color(primary), style: line)
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 1.8, y: cy - 1.8, width: 3.6, height: 3.6)), with: .color(primary))
            }
        }
    }
}

// MARK: - Bottom Floating Unobstructed Stage Gallery Strip (Scheme 1)

struct StageGalleryStripView: View {
    @Environment(\.restpadLanguage) private var lang
    @ObservedObject var coordinator: DualSenseCoordinator
    @Bindable var presentation: CockpitPresentation
    let availableThemes: [ResolvedStageTheme]
    let onReloadThemes: () -> Void
    let onSelectTheme: (ResolvedStageTheme) -> Void
    let onClose: () -> Void

    @State private var copiedAgentSpec = false
    @State private var hoveredThemeID: String?

    private var hasCustomThemes: Bool {
        availableThemes.contains(where: { !$0.isBuiltIn })
    }

    private var visibleFilters: [StageGalleryFilter] {
        hasCustomThemes
            ? [.all, .spatialPhysics, .gameRealms, .custom]
            : [.all, .spatialPhysics, .gameRealms]
    }

    private var filteredThemes: [ResolvedStageTheme] {
        presentation.filteredThemes(in: availableThemes)
    }

    private var activeThemeID: String {
        StageThemeCatalog.resolve(id: coordinator.config.stageThemeID, in: availableThemes).id
    }

    private var snapshotScrollOffsetX: CGFloat {
        let items = filteredThemes
        guard let idx = items.firstIndex(where: { $0.id == activeThemeID }) else { return 0 }
        let viewportW: CGFloat = 724
        let step: CGFloat = 84
        let totalW = max(0, CGFloat(items.count) * step - 6)
        let cardCenter = CGFloat(idx) * step + 39
        return min(max(cardCenter - viewportW * 0.5, 0), max(0, totalW - viewportW))
    }

    var body: some View {
        FloatingHUDCard(cornerRadius: 18) {
            VStack(spacing: 8) {
                // Header row: category pills + Agent SVG tools + keyboard hint + close button
                HStack(spacing: 8) {
                    HStack(spacing: 0) {
                        let filters = visibleFilters
                        ForEach(Array(filters.enumerated()), id: \.element) { index, filter in
                            let selected = presentation.galleryFilter == filter
                            Button {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    presentation.galleryFilter = filter
                                }
                            } label: {
                                Text(filter.title(in: lang))
                                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? SpatialTheme.cobalt : SpatialTheme.inkSecondary)
                                    .lineLimit(1)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 3.5)
                                    .background(
                                        Capsule()
                                            .fill(selected ? Color.white : Color.clear)
                                            .shadow(color: selected ? Color.black.opacity(0.06) : .clear, radius: 2, y: 1)
                                    )
                                    .padding(.vertical, 2)
                                    .padding(.leading, CGFloat(index == 0 ? 2.0 : 1.0))
                                    .padding(.trailing, CGFloat(index == filters.count - 1 ? 2.0 : 1.0))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .background(Capsule().fill(SpatialTheme.cardSubtleFill))
                    .overlay(Capsule().strokeBorder(SpatialTheme.hairline, lineWidth: 1))

                    Spacer(minLength: 6)

                    Button {
                        let pasteboard = NSPasteboard.general
                        pasteboard.clearContents()
                        pasteboard.setString(StageThemeCatalog.agentPromptSpec(in: lang), forType: .string)
                        withAnimation(.easeOut(duration: 0.14)) {
                            copiedAgentSpec = true
                        }
                        Task { @MainActor in
                            do {
                                try await Task.sleep(for: .seconds(1.6))
                            } catch {
                                return
                            }
                            withAnimation(.easeOut(duration: 0.18)) {
                                copiedAgentSpec = false
                            }
                        }
                    } label: {
                        SpatialIcon(kind: copiedAgentSpec ? .check : .copy, size: 13, strokeWidth: 1.85)
                            .foregroundStyle(copiedAgentSpec ? SpatialTheme.emerald : SpatialTheme.inkSecondary)
                            .frame(width: 24, height: 22)
                            .background(Circle().fill(copiedAgentSpec ? SpatialTheme.emerald.opacity(0.11) : Color.clear))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .spatialTooltip(
                        copiedAgentSpec
                            ? lang.pick("已复制 Agent 皮肤规范", "Agent Skin Spec Copied")
                            : lang.pick("复制 Agent 皮肤制作规范", "Copy Agent SVG Skin Spec"),
                        edge: .top
                    )

                    Button {
                        let dir = StageThemeCatalog.resolveThemesDirectoryURL()
                        do {
                            try StageThemeCatalog.ensureDirectoryWithReadme(at: dir, in: lang)
                            onReloadThemes()
                            NSWorkspace.shared.open(dir)
                        } catch {
                            NSLog("Restpad: could not open Themes directory: \(error.localizedDescription)")
                        }
                    } label: {
                        SpatialIcon(kind: .folderOpen, size: 13.5, strokeWidth: 1.8)
                            .foregroundStyle(SpatialTheme.inkSecondary)
                            .frame(width: 24, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .spatialTooltip(lang.pick("打开自定义皮肤目录", "Open Themes Folder"), edge: .top)

                    Rectangle()
                        .fill(SpatialTheme.hairline)
                        .frame(width: 1, height: 11)

                    Text("← →")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(SpatialTheme.inkMuted)
                        .padding(.horizontal, 2)
                        .spatialTooltip(lang.pick("方向键实时试穿皮肤", "Arrow keys to preview"), edge: .top, anchor: .trailing)

                    Button(action: onClose) {
                        SpatialIcon(kind: .close, size: 12, strokeWidth: 1.85)
                            .foregroundStyle(SpatialTheme.inkSecondary)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(SpatialTheme.cardSubtleFill))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .spatialTooltip(lang.pick("收起画廊  Esc", "Close Gallery  Esc"), edge: .top, anchor: .trailing)
                }

                // Horizontal scrollable micro-preview skin strip
                ScrollViewReader { proxy in
                    SnapshotScrollView(.horizontal, snapshotOffsetX: snapshotScrollOffsetX) {
                        HStack(spacing: 6) {
                            ForEach(filteredThemes) { theme in
                                themeCard(theme)
                                    .id(theme.id)
                            }
                        }
                        .padding(.vertical, 1)
                    }
                    .frame(height: 56)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black, location: 0.018),
                                .init(color: .black, location: 0.982),
                                .init(color: .clear, location: 1.0),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .onAppear {
                        proxy.scrollTo(activeThemeID, anchor: .center)
                    }
                    .onChange(of: coordinator.config.stageThemeID) { _, newID in
                        withAnimation(.easeOut(duration: 0.18)) {
                            proxy.scrollTo(newID, anchor: .center)
                        }
                    }
                }
            }
            .frame(maxWidth: 724)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(maxWidth: 748)
    }

    private func themeCard(_ theme: ResolvedStageTheme) -> some View {
        let isActive = activeThemeID == theme.id
        let isHovered = hoveredThemeID == theme.id
        return Button {
            onSelectTheme(theme)
        } label: {
            VStack(spacing: 3) {
                StageThemeMicroPreview(theme: theme, active: isActive)
                    .frame(width: 56, height: 26)
                Text(theme.displayTitle(in: lang))
                    .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(isActive ? SpatialTheme.cobalt : SpatialTheme.inkSecondary)
                    .lineLimit(1)
            }
            .frame(width: 78, height: 52)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isActive ? SpatialTheme.cobalt.opacity(0.06) : (isHovered ? Color.white : SpatialTheme.cardSubtleFill))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isActive ? SpatialTheme.cobalt.opacity(0.55) : (isHovered ? SpatialTheme.hairlineStrong : SpatialTheme.hairline.opacity(0.75)),
                        lineWidth: isActive ? 1.25 : 0.9
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(theme.tooltipSubtitle(in: lang))
        .onHover { over in
            if over { hoveredThemeID = theme.id }
            else if hoveredThemeID == theme.id { hoveredThemeID = nil }
        }
    }
}
