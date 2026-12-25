import RestpadCore
import SwiftUI

/// Official upstream Lucide v1.66.0 vector icon set (verbatim 24×24 SVG node geometry,
/// strictly rendered with round line caps and round line joins).
enum SpatialGlyphKind: CaseIterable, Sendable {
    case gamepad
    case bluetooth
    case usb
    case sliders
    case eyeOn
    case minus
    case plus
    case close
    case reset
    case shieldCheck
    case power
    case windowOpen
    case chevronLeft
    case chevronRight
    // Verbatim upstream Lucide v0.483.0 additions
    case mousePointerClick
    case squareMenu
    case mouse
    case zoomIn
    case zoomOut
    case gauge
    case zap
    case layoutGrid
    case crosshair
    case circlePause
    case ban
    case shirt
    // Verbatim upstream lucide-static v1.96.0 additions
    case command
    case moveVertical
    case folderOpen
    case columns2
    case rectangleHorizontal
    case copy
    case check
    case globe
    case undo2

    var lucideElements: [LucideSVG.Element] {
        switch self {
        case .gamepad: // lucide: gamepad-2
            return [
                .line(x1: 6, y1: 11, x2: 10, y2: 11),
                .line(x1: 8, y1: 9, x2: 8, y2: 13),
                .line(x1: 15, y1: 12, x2: 15.01, y2: 12),
                .line(x1: 18, y1: 10, x2: 18.01, y2: 10),
                .path("M17.32 5H6.68a4 4 0 0 0-3.978 3.59c-.006.052-.01.101-.017.152C2.604 9.416 2 14.456 2 16a3 3 0 0 0 3 3c1 0 1.5-.5 2-1l1.414-1.414A2 2 0 0 1 9.828 16h4.344a2 2 0 0 1 1.414.586L17 18c.5.5 1 1 2 1a3 3 0 0 0 3-3c0-1.545-.604-6.584-.685-7.258-.007-.05-.011-.1-.017-.151A4 4 0 0 0 17.32 5z"),
            ]
        case .bluetooth: // lucide: bluetooth
            return [
                .path("m7 7 10 10-5 5V2l5 5L7 17"),
            ]
        case .usb: // lucide: usb
            return [
                .circle(cx: 10, cy: 7, r: 1),
                .circle(cx: 4, cy: 20, r: 1),
                .path("M4.7 19.3 19 5"),
                .path("m21 3-3 1 2 2Z"),
                .path("M9.26 7.68 5 12l2 5"),
                .path("m10 14 5 2 3.5-3.5"),
                .path("m18 12 1-1 1 1-1 1Z"),
            ]
        case .sliders: // lucide: sliders-horizontal
            return [
                .path("M10 5H3"),
                .path("M12 19H3"),
                .path("M14 3v4"),
                .path("M16 17v4"),
                .path("M21 12h-9"),
                .path("M21 19h-5"),
                .path("M21 5h-7"),
                .path("M8 10v4"),
                .path("M8 12H3"),
            ]
        case .eyeOn: // lucide: eye
            return [
                .path("M2.062 12.348a1 1 0 0 1 0-.696 10.75 10.75 0 0 1 19.876 0 1 1 0 0 1 0 .696 10.75 10.75 0 0 1-19.876 0"),
                .circle(cx: 12, cy: 12, r: 3),
            ]
        case .minus: // lucide: minus
            return [
                .path("M5 12h14"),
            ]
        case .plus: // lucide: plus
            return [
                .path("M5 12h14"),
                .path("M12 5v14"),
            ]
        case .close: // lucide: x
            return [
                .path("M18 6 6 18"),
                .path("m6 6 12 12"),
            ]
        case .reset: // lucide: rotate-ccw
            return [
                .path("M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"),
                .path("M3 3v5h5"),
            ]
        case .shieldCheck: // lucide: shield-check
            return [
                .path("M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z"),
                .path("m9 12 2 2 4-4"),
            ]
        case .power: // lucide: power
            return [
                .path("M12 2v10"),
                .path("M18.4 6.6a9 9 0 1 1-12.77.04"),
            ]
        case .windowOpen: // lucide: app-window-mac
            return [
                .rect(x: 2, y: 4, width: 20, height: 16, rx: 2),
                .path("M6 8h.01"),
                .path("M10 8h.01"),
                .path("M14 8h.01"),
            ]
        case .chevronLeft: // lucide: chevron-left
            return [
                .path("m15 18-6-6 6-6"),
            ]
        case .chevronRight: // lucide: chevron-right
            return [
                .path("m9 18 6-6-6-6"),
            ]
        case .mousePointerClick: // lucide: mouse-pointer-click (v0.483.0)
            return [
                .path("M14 4.1 12 6"),
                .path("m5.1 8-2.9-.8"),
                .path("m6 12-1.9 2"),
                .path("M7.2 2.2 8 5.1"),
                .path("M9.037 9.69a.498.498 0 0 1 .653-.653l11 4.5a.5.5 0 0 1-.074.949l-4.349 1.041a1 1 0 0 0-.74.739l-1.04 4.35a.5.5 0 0 1-.95.074z"),
            ]
        case .squareMenu: // lucide: square-menu (v0.483.0)
            return [
                .rect(x: 3, y: 3, width: 18, height: 18, rx: 2),
                .path("M7 8h10"),
                .path("M7 12h10"),
                .path("M7 16h10"),
            ]
        case .mouse: // lucide: mouse (v0.483.0)
            return [
                .rect(x: 5, y: 2, width: 14, height: 20, rx: 7),
                .path("M12 6v4"),
            ]
        case .zoomIn: // lucide: zoom-in (v0.483.0)
            return [
                .circle(cx: 11, cy: 11, r: 8),
                .line(x1: 21, y1: 21, x2: 16.65, y2: 16.65),
                .line(x1: 11, y1: 8, x2: 11, y2: 14),
                .line(x1: 8, y1: 11, x2: 14, y2: 11),
            ]
        case .zoomOut: // lucide: zoom-out (v0.483.0)
            return [
                .circle(cx: 11, cy: 11, r: 8),
                .line(x1: 21, y1: 21, x2: 16.65, y2: 16.65),
                .line(x1: 8, y1: 11, x2: 14, y2: 11),
            ]
        case .gauge: // lucide: gauge (v0.483.0)
            return [
                .path("m12 14 4-4"),
                .path("M3.34 19a10 10 0 1 1 17.32 0"),
            ]
        case .zap: // lucide: zap (v0.483.0)
            return [
                .path("M4 14a1 1 0 0 1-.78-1.63l9.9-10.2a.5.5 0 0 1 .86.46l-1.92 6.02A1 1 0 0 0 13 10h7a1 1 0 0 1 .78 1.63l-9.9 10.2a.5.5 0 0 1-.86-.46l1.92-6.02A1 1 0 0 0 11 14z"),
            ]
        case .layoutGrid: // lucide: layout-grid (v0.483.0)
            return [
                .rect(x: 3, y: 3, width: 7, height: 7, rx: 1),
                .rect(x: 14, y: 3, width: 7, height: 7, rx: 1),
                .rect(x: 14, y: 14, width: 7, height: 7, rx: 1),
                .rect(x: 3, y: 14, width: 7, height: 7, rx: 1),
            ]
        case .crosshair: // lucide: crosshair (v0.483.0)
            return [
                .circle(cx: 12, cy: 12, r: 10),
                .line(x1: 22, y1: 12, x2: 18, y2: 12),
                .line(x1: 6, y1: 12, x2: 2, y2: 12),
                .line(x1: 12, y1: 6, x2: 12, y2: 2),
                .line(x1: 12, y1: 22, x2: 12, y2: 18),
            ]
        case .circlePause: // lucide: circle-pause (v0.483.0)
            return [
                .circle(cx: 12, cy: 12, r: 10),
                .line(x1: 10, y1: 15, x2: 10, y2: 9),
                .line(x1: 14, y1: 15, x2: 14, y2: 9),
            ]
        case .ban: // lucide: ban (v0.483.0)
            return [
                .circle(cx: 12, cy: 12, r: 10),
                .path("m4.9 4.9 14.2 14.2"),
            ]
        case .shirt: // lucide: shirt (verbatim upstream 24x24 path)
            return [
                .path("M20.38 3.46 16 2a4 4 0 0 1-8 0L3.62 3.46a2 2 0 0 0-1.34 2.23l.58 3.47a1 1 0 0 0 .99.84H6v10c0 1.1 0.9 2 2 2h8a2 2 0 0 0 2-2V10h2.15a1 1 0 0 0 .99-.84l.58-3.47a2 2 0 0 0-1.34-2.23z"),
            ]
        case .command: // lucide: command (v1.96.0)
            return [
                .path("M15 6v12a3 3 0 1 0 3-3H6a3 3 0 1 0 3 3V6a3 3 0 1 0-3 3h12a3 3 0 1 0-3-3"),
            ]
        case .moveVertical: // lucide: move-vertical (v1.96.0)
            return [
                .path("M12 2v20"),
                .path("m8 18 4 4 4-4"),
                .path("m8 6 4-4 4 4"),
            ]
        case .folderOpen: // lucide: folder-open (v1.96.0)
            return [
                .path("m6 14 1.5-2.9A2 2 0 0 1 9.24 10H20a2 2 0 0 1 1.94 2.5l-1.54 6a2 2 0 0 1-1.95 1.5H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h3.9a2 2 0 0 1 1.69.9l.81 1.2a2 2 0 0 0 1.67.9H18a2 2 0 0 1 2 2v2"),
            ]
        case .columns2: // lucide: columns-2 (v1.96.0)
            return [
                .rect(x: 3, y: 3, width: 18, height: 18, rx: 2),
                .path("M12 3v18"),
            ]
        case .rectangleHorizontal: // lucide: rectangle-horizontal (v1.96.0)
            return [
                .rect(x: 2, y: 5, width: 20, height: 14, rx: 2),
            ]
        case .copy: // lucide: copy (v1.96.0)
            return [
                .rect(x: 8, y: 8, width: 14, height: 14, rx: 2),
                .path("M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2"),
            ]
        case .check: // lucide: check (v1.96.0)
            return [
                .path("M20 6 9 17l-5-5"),
            ]
        case .globe: // lucide: globe (v1.96.0)
            return [
                .circle(cx: 12, cy: 12, r: 10),
                .path("M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20"),
                .path("M2 12h20"),
            ]
        case .undo2: // lucide: undo-2 (v1.96.0)
            return [
                .path("M9 14 4 9l5-5"),
                .path("M4 9h10.5a5.5 5.5 0 0 1 5.5 5.5 5.5 5.5 0 0 1-5.5 5.5H11"),
            ]
        }
    }
}

struct SpatialIcon: View {
    let kind: SpatialGlyphKind
    var size: CGFloat = 15
    /// Stroke weight in Lucide's native 24×24 viewBox space (scaled proportionally by `size / 24`
    /// just like `<svg viewBox="0 0 24 24" stroke-width="1.75">`).
    var strokeWidth: CGFloat = 1.75

    var body: some View {
        Canvas { ctx, canvasSize in
            let cgPath = LucideSVG.buildPath(elements: kind.lucideElements, in: canvasSize)
            let scale = min(canvasSize.width, canvasSize.height) / 24.0
            let actualStroke = max(0.95, strokeWidth * scale)
            ctx.stroke(
                Path(cgPath),
                with: .foreground,
                style: StrokeStyle(lineWidth: actualStroke, lineCap: .round, lineJoin: .round)
            )
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
