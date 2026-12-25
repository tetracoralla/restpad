import CoreGraphics
import Foundation

/// Canonical normalized `(u, v)` anchors calibrated against `Resources/DualSenseLineArt.png` (923×633),
/// paired with exact physical edge contour paths and deterministic hit-testing with magnetic seam hysteresis.
public enum DualSenseLayoutMap {
    public struct Anchor: Sendable, Equatable {
        public let u: Double
        public let v: Double
        /// Visual ring & hit radius expressed as a fraction of image width.
        public let radiusFraction: Double

        public init(u: Double, v: Double, radiusFraction: Double) {
            self.u = u
            self.v = v
            self.radiusFraction = radiusFraction
        }
    }

    public static let aspectRatio: Double = 923.0 / 633.0
    public static let leftStickCenter = CGPoint(x: 0.351, y: 0.495)
    public static let rightStickCenter = CGPoint(x: 0.649, y: 0.495)
    public static let stickRadiusFraction: Double = 0.056
    public static let touchpadRect = CGRect(x: 0.330, y: 0.072, width: 0.340, height: 0.270)
    package static let stageFocalLength: CGFloat = 540.0
    package static let stageMaxTiltDegrees: CGFloat = 9.2

    public static func anchor(for input: GamepadInputID) -> Anchor {
        switch input {
        case .l2Press: return Anchor(u: 0.206, v: 0.057, radiusFraction: 0.022)
        case .r2Press: return Anchor(u: 0.794, v: 0.057, radiusFraction: 0.022)
        case .l1: return Anchor(u: 0.206, v: 0.087, radiusFraction: 0.025)
        case .r1: return Anchor(u: 0.794, v: 0.087, radiusFraction: 0.025)
        case .create: return Anchor(u: 258.9 / 923.0, v: 100.0 / 633.0, radiusFraction: 0.028)
        case .options: return Anchor(u: 664.3 / 923.0, v: 100.0 / 633.0, radiusFraction: 0.028)
        case .touchpadPress: return Anchor(u: 0.500, v: 0.205, radiusFraction: 0.072)
        case .touchpadLeft: return Anchor(u: 0.415, v: 0.205, radiusFraction: 0.052)
        case .touchpadRight: return Anchor(u: 0.585, v: 0.205, radiusFraction: 0.052)
        case .dpadUp: return Anchor(u: 0.206, v: 0.228, radiusFraction: 0.034)
        case .dpadDown: return Anchor(u: 0.206, v: 0.380, radiusFraction: 0.034)
        case .dpadLeft: return Anchor(u: 0.156, v: 0.305, radiusFraction: 0.034)
        case .dpadRight: return Anchor(u: 0.256, v: 0.305, radiusFraction: 0.034)
        case .triangle: return Anchor(u: 0.793, v: 0.206, radiusFraction: 0.038)
        case .circle: return Anchor(u: 0.861, v: 0.304, radiusFraction: 0.038)
        case .cross: return Anchor(u: 0.793, v: 0.402, radiusFraction: 0.038)
        case .square: return Anchor(u: 0.725, v: 0.304, radiusFraction: 0.038)
        case .l3: return Anchor(u: 0.351, v: 0.495, radiusFraction: 0.062)
        case .r3: return Anchor(u: 0.649, v: 0.495, radiusFraction: 0.062)
        case .ps: return Anchor(u: 460.8 / 923.0, v: 306.5 / 633.0, radiusFraction: 0.035)
        }
    }

    /// Returns the paired button (`L2 ⇄ L1`, `R2 ⇄ R1`, `触控左 ⇄ 触控右`) for quick sibling switching in the recorder.
    public static func shoulderSibling(for input: GamepadInputID) -> GamepadInputID? {
        switch input {
        case .l2Press: return .l1
        case .l1: return .l2Press
        case .r2Press: return .r1
        case .r1: return .r2Press
        case .touchpadLeft: return .touchpadRight
        case .touchpadRight: return .touchpadLeft
        default: return nil
        }
    }

    /// Returns an exact normalized `[0...1] × [0...1]` physical edge contour path for non-circular
    /// DualSense controls (`D-Pad`, `L1/L2/R1/R2`, `Create/Options`, `Touchpad`). Circular controls
    /// return `nil` and use circular rings.
    public static func contourPath(for input: GamepadInputID) -> CGPath? {
        switch input {
        case .touchpadPress:
            return touchpadPath
        case .touchpadLeft:
            return touchpadLeftPath
        case .touchpadRight:
            return touchpadRightPath
        case .dpadUp:
            return normalizedRoundedPolygon([
                (165.0, 118.0), (217.0, 118.0), (217.0, 155.0), (191.0, 181.0), (165.0, 155.0),
            ], radius: 10.5)
        case .dpadDown:
            return normalizedRoundedPolygon([
                (165.0, 267.0), (217.0, 267.0), (217.0, 231.0), (191.0, 205.0), (165.0, 231.0),
            ], radius: 10.5)
        case .dpadLeft:
            return normalizedRoundedPolygon([
                (116.5, 167.0), (116.5, 219.0), (153.5, 219.0), (179.0, 193.0), (153.5, 167.0),
            ], radius: 10.5)
        case .dpadRight:
            return normalizedRoundedPolygon([
                (264.5, 167.0), (264.5, 219.0), (227.5, 219.0), (202.0, 193.0), (227.5, 167.0),
            ], radius: 10.5)
        case .l2Press:
            return shoulderUpperPath(mirror: false)
        case .r2Press:
            return shoulderUpperPath(mirror: true)
        case .l1:
            return shoulderLowerPath(mirror: false)
        case .r1:
            return shoulderLowerPath(mirror: true)
        case .create:
            return capsulePath(cx: 258.9, cy: 100.0, width: 22.8, height: 40.0, angleDeg: -6.2)
        case .options:
            return capsulePath(cx: 664.3, cy: 100.0, width: 22.8, height: 40.0, angleDeg: 6.2)
        case .ps:
            return roundedRectPath(cx: 460.8, cy: 306.5, width: 64.0, height: 52.0, cornerRadius: 17.0)
        default:
            return nil
        }
    }

    /// Deterministically maps a normalized point `(u, v)` in `[0...1] × [0...1]` on the DualSense artwork
    /// to the exact physical button under the cursor, or `nil` on empty background.
    /// Pass `prior` during continuous hover to engage magnetic seam hysteresis between stacked `L1/L2` and `R1/R2`.
    public static func hitTest(
        u: Double,
        v: Double,
        prior: GamepadInputID? = nil,
        splitTouchpad: Bool = false
    ) -> GamepadInputID? {
        guard (0...1).contains(u), (0...1).contains(v) else { return nil }

        // Mirror the two thin shoulder strips and follow the sloping seam in artwork pixels.
        let x = min(u, 1 - u) * 923
        let y = v * 633
        let seam = 44 - (x - 191) * 0.19
        if (128...254).contains(x), (seam - 29...seam + 30).contains(y) {
            let upper: GamepadInputID = u < 0.5 ? .l2Press : .r2Press
            let lower: GamepadInputID = u < 0.5 ? .l1 : .r1
            let hysteresis: Double = 5.0
            let splitY: Double
            if prior == upper {
                splitY = seam + hysteresis
            } else if prior == lower {
                splitY = seam - hysteresis
            } else {
                splitY = seam
            }
            return y < splitY ? upper : lower
        }

        let normPt = CGPoint(x: u, y: v)
        if touchpadPath.contains(normPt) {
            guard splitTouchpad else { return .touchpadPress }
            let hysteresis = 0.008
            let splitU: Double
            if prior == .touchpadLeft {
                splitU = 0.5 + hysteresis
            } else if prior == .touchpadRight {
                splitU = 0.5 - hysteresis
            } else {
                splitU = 0.5
            }
            return u < splitU ? .touchpadLeft : .touchpadRight
        }

        // Exact contour hit-testing for non-circular controls so rounded edges match artwork 1:1
        for shaped in [GamepadInputID.dpadUp, .dpadDown, .dpadLeft, .dpadRight, .create, .options, .ps] {
            if let path = contourPath(for: shaped), path.contains(normPt) {
                return shaped
            }
        }

        var bestInput: GamepadInputID?
        var bestScore = Double.greatestFiniteMagnitude

        for input in GamepadInputID.allCases {
            switch input {
            case .l1, .r1, .l2Press, .r2Press, .touchpadPress, .touchpadLeft, .touchpadRight,
                 .dpadUp, .dpadDown, .dpadLeft, .dpadRight,
                 .create, .options, .ps:
                continue
            default: break
            }
            let a = anchor(for: input)
            let du = u - a.u
            let dv = (v - a.v) / aspectRatio // Convert v-delta into width-equivalent units for true circles
            let dist = hypot(du, dv)
            let hitScale: Double = (input == .l3 || input == .r3) ? 0.96 : 0.88
            let hitR = a.radiusFraction * hitScale
            if dist <= hitR && dist < bestScore {
                bestScore = dist
                bestInput = input
            }
        }
        return bestInput
    }

    // Use one outline for the visible highlight and the hit area.
    package static var touchpadPath: CGPath {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x / 923, y: y / 633) }
        let path = CGMutablePath()
        path.move(to: point(309, 43))
        path.addQuadCurve(to: point(614, 43), control: point(461.5, 28))
        path.addQuadCurve(to: point(633, 72), control: point(638, 46))
        path.addLine(to: point(611, 182))
        path.addQuadCurve(to: point(567, 222), control: point(603, 222))
        path.addLine(to: point(356, 222))
        path.addQuadCurve(to: point(312, 182), control: point(320, 222))
        path.addLine(to: point(290, 72))
        path.addQuadCurve(to: point(309, 43), control: point(285, 46))
        path.closeSubpath()
        return path
    }

    package static var touchpadLeftPath: CGPath {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x / 923, y: y / 633) }
        let path = CGMutablePath()
        path.move(to: point(309, 43))
        path.addQuadCurve(to: point(461.5, 35.5), control: point(385.25, 35.5))
        path.addLine(to: point(461.5, 222))
        path.addLine(to: point(356, 222))
        path.addQuadCurve(to: point(312, 182), control: point(320, 222))
        path.addLine(to: point(290, 72))
        path.addQuadCurve(to: point(309, 43), control: point(285, 46))
        path.closeSubpath()
        return path
    }

    package static var touchpadRightPath: CGPath {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x / 923, y: y / 633) }
        let path = CGMutablePath()
        path.move(to: point(461.5, 35.5))
        path.addQuadCurve(to: point(614, 43), control: point(537.75, 35.5))
        path.addQuadCurve(to: point(633, 72), control: point(638, 46))
        path.addLine(to: point(611, 182))
        path.addQuadCurve(to: point(567, 222), control: point(603, 222))
        path.addLine(to: point(461.5, 222))
        path.closeSubpath()
        return path
    }

    private struct StageRotation3x3 {
        let m11, m12, m13: CGFloat
        let m21, m22, m23: CGFloat
        let m31, m32, m33: CGFloat
    }

    private static func stageRotationMatrix(parallax: CGPoint, enabled: Bool) -> StageRotation3x3 {
        guard enabled, (parallax.x != 0 || parallax.y != 0) else {
            return StageRotation3x3(m11: 1, m12: 0, m13: 0, m21: 0, m22: 1, m23: 0, m31: 0, m32: 0, m33: 1)
        }
        let rad = Double(stageMaxTiltDegrees) * .pi / 180.0
        let px = -Double(parallax.y) * rad
        let py = Double(parallax.x) * rad
        let cx = CGFloat(cos(px)), sx = CGFloat(sin(px))
        let cy = CGFloat(cos(py)), sy = CGFloat(sin(py))
        // Matches Core Animation row-vector pitch(px) * yaw(py).
        return StageRotation3x3(
            m11: cy,       m12: 0,   m13: -sy,
            m21: sx * sy,  m22: cx,  m23: sx * cy,
            m31: cx * sy,  m32: -sx, m33: cx * cy
        )
    }

    /// Forward pinhole projection matching `StageCamera3D.project(_:_:_:)`, with coordinates relative to stage center.
    package static func projectStagePoint(
        _ point: CGPoint,
        z: CGFloat = 0,
        parallax: CGPoint,
        enabled: Bool
    ) -> CGPoint {
        guard enabled, (parallax.x != 0 || parallax.y != 0) else {
            let denom = max(120.0, stageFocalLength - z)
            let scale = stageFocalLength / denom
            return CGPoint(x: point.x * scale, y: point.y * scale)
        }
        let r = stageRotationMatrix(parallax: parallax, enabled: enabled)
        let rx = point.x * r.m11 + point.y * r.m21 + z * r.m31
        let ry = point.x * r.m12 + point.y * r.m22 + z * r.m32
        let rz = point.x * r.m13 + point.y * r.m23 + z * r.m33
        let denom = max(120.0, stageFocalLength - rz)
        let scale = stageFocalLength / denom
        return CGPoint(x: rx * scale, y: ry * scale)
    }

    /// Closed-form inverse ray-plane intersection mapping a projected screen offset (relative to stage center)
    /// back onto the tilted `z = 0` controller plane.
    package static func unprojectStagePoint(
        _ screenOffset: CGPoint,
        parallax: CGPoint,
        enabled: Bool
    ) -> CGPoint {
        guard enabled, (parallax.x != 0 || parallax.y != 0) else {
            return screenOffset
        }
        let r = stageRotationMatrix(parallax: parallax, enabled: enabled)
        let f = stageFocalLength
        let sx = screenOffset.x
        let sy = screenOffset.y
        let a11 = f * r.m11 + sx * r.m13
        let a12 = f * r.m21 + sx * r.m23
        let a21 = f * r.m12 + sy * r.m13
        let a22 = f * r.m22 + sy * r.m23
        let det = a11 * a22 - a12 * a21
        guard abs(det) > 1e-9 else { return screenOffset }
        let lx = f * (sx * a22 - sy * a12) / det
        let ly = f * (a11 * sy - a21 * sx) / det
        return CGPoint(x: lx, y: ly)
    }

    /// Exact 3×3 planar homography (`H` normalized to `H[8] == 1.0`, plus its exact algebraic matrix inverse `H⁻¹`)
    /// induced by the tilted `z = 0` controller plane under `StageCamera3D`'s 1× logical-point pinhole camera.
    package struct PlanarHomography: Sendable, Equatable {
        /// Row-major 3×3 forward homography normalized so `matrix[8] == 1.0`.
        package let matrix: [Double]
        /// Row-major 3×3 exact algebraic inverse (`matrix * inverse == I`).
        package let inverse: [Double]

        package init(
            center: CGPoint,
            parallax: CGPoint,
            enabled: Bool,
            focalLength: CGFloat = DualSenseLayoutMap.stageFocalLength
        ) {
            guard enabled, (parallax.x != 0 || parallax.y != 0) else {
                let identity = [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0]
                self.matrix = identity
                self.inverse = identity
                return
            }
            let r = DualSenseLayoutMap.stageRotationMatrix(parallax: parallax, enabled: true)
            let cx = Double(center.x)
            let cy = Double(center.y)
            let f = Double(focalLength)
            let a = Double(r.m11), b = Double(r.m21)
            let c = Double(r.m12), d = Double(r.m22)
            let p = -Double(r.m13) / f
            let q = -Double(r.m23) / f
            let w0 = 1.0 - p * cx - q * cy

            let raw = [
                a + cx * p, b + cx * q, cx * w0 - (a * cx + b * cy),
                c + cy * p, d + cy * q, cy * w0 - (c * cx + d * cy),
                p,          q,          w0,
            ]
            let h = raw.map { $0 / w0 }

            let c00 =  (h[4] * h[8] - h[5] * h[7])
            let c01 = -(h[3] * h[8] - h[5] * h[6])
            let c02 =  (h[3] * h[7] - h[4] * h[6])
            let c10 = -(h[1] * h[8] - h[2] * h[7])
            let c11 =  (h[0] * h[8] - h[2] * h[6])
            let c12 = -(h[0] * h[7] - h[1] * h[6])
            let c20 =  (h[1] * h[5] - h[2] * h[4])
            let c21 = -(h[0] * h[5] - h[2] * h[3])
            let c22 =  (h[0] * h[4] - h[1] * h[3])
            let det = h[0] * c00 + h[1] * c01 + h[2] * c02

            self.matrix = h
            self.inverse = [
                c00 / det, c10 / det, c20 / det,
                c01 / det, c11 / det, c21 / det,
                c02 / det, c12 / det, c22 / det,
            ]
        }

        package func project(_ point: CGPoint) -> CGPoint {
            Self.apply(matrix, to: point)
        }

        package func unproject(_ point: CGPoint) -> CGPoint {
            Self.apply(inverse, to: point)
        }

        private static func apply(_ m: [Double], to pt: CGPoint) -> CGPoint {
            let x = Double(pt.x)
            let y = Double(pt.y)
            let denom = m[6] * x + m[7] * y + m[8]
            guard abs(denom) > 1e-12 else { return pt }
            let ox = (m[0] * x + m[1] * y + m[2]) / denom
            let oy = (m[3] * x + m[4] * y + m[5]) / denom
            return CGPoint(x: ox, y: oy)
        }
    }

    /// Hit-tests a screen point in nominal `[0, stageSize.width] × [0, stageSize.height]` space (allowing bleed outside)
    /// by unprojecting via the exact inverse planar homography `H⁻¹` before evaluating button contours and seam hysteresis.
    package static func hitTestProjected(
        screenPoint: CGPoint,
        stageSize: CGSize,
        parallax: CGPoint,
        parallaxEnabled: Bool,
        prior: GamepadInputID? = nil,
        splitTouchpad: Bool = false
    ) -> GamepadInputID? {
        let w = max(1, stageSize.width)
        let h = max(1, stageSize.height)
        let homography = PlanarHomography(
            center: CGPoint(x: w * 0.5, y: h * 0.5),
            parallax: parallax,
            enabled: parallaxEnabled
        )
        let local = homography.unproject(screenPoint)
        let u = Double(local.x / w)
        let v = Double(local.y / h)
        return hitTest(u: u, v: v, prior: prior, splitTouchpad: splitTouchpad)
    }

    package static func tooltipCenter(
        for input: GamepadInputID,
        size: CGSize,
        parallax: CGPoint = .zero,
        parallaxEnabled: Bool = false
    ) -> CGPoint {
        let a = anchor(for: input)
        // Decouple L2/R2 (above) from L1/R1 (outer left/right) and never cover neighboring controls.
        let base: CGPoint = switch input {
        case .l2Press, .r2Press, .create, .options, .touchpadPress, .touchpadLeft, .touchpadRight:
            CGPoint(x: a.u * size.width, y: -16)
        case .l1, .r1:
            CGPoint(x: a.u < 0.5 ? -54 : size.width + 54, y: max(14, a.v * size.height))
        case .l3, .r3, .ps:
            CGPoint(x: a.u * size.width, y: size.height * 0.71)
        default:
            CGPoint(x: a.u < 0.5 ? -54 : size.width + 54, y: a.v * size.height)
        }
        guard parallaxEnabled, (parallax.x != 0 || parallax.y != 0) else { return base }
        let projected = projectStagePoint(
            CGPoint(x: base.x - size.width * 0.5, y: base.y - size.height * 0.5),
            z: 0,
            parallax: parallax,
            enabled: true
        )
        return CGPoint(x: size.width * 0.5 + projected.x, y: size.height * 0.5 + projected.y)
    }

    package static func recorderCenter(for input: GamepadInputID, stage: CGRect, canvas: CGSize) -> CGPoint {
        let anchor = anchor(for: input)
        let halfWidth: CGFloat = 139
        let side = min(stage.maxX + 12 + halfWidth, canvas.width - halfWidth - 18)
        let x = anchor.u < 0.5 ? canvas.width - side : side
        let y = min(max(stage.minY + anchor.v * stage.height, 238), canvas.height - 238)
        return CGPoint(x: x, y: y)
    }

    // MARK: - Canonical 923×633 Contour Builders

    private static func norm(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x / 923.0, y: y / 633.0)
    }

    private static func normalizedRoundedPolygon(_ raw: [(CGFloat, CGFloat)], radius: CGFloat) -> CGPath {
        let pts = raw.map { CGPoint(x: $0.0, y: $0.1) }
        let p = CGMutablePath()
        let n = pts.count
        for i in 0..<n {
            let prev = pts[(i - 1 + n) % n]
            let curr = pts[i]
            let next = pts[(i + 1) % n]
            let v1 = CGPoint(x: prev.x - curr.x, y: prev.y - curr.y)
            let v2 = CGPoint(x: next.x - curr.x, y: next.y - curr.y)
            let l1 = hypot(v1.x, v1.y), l2 = hypot(v2.x, v2.y)
            let r = min(radius, min(l1, l2) * 0.45)
            let start = CGPoint(x: curr.x + v1.x / l1 * r, y: curr.y + v1.y / l1 * r)
            let end = CGPoint(x: curr.x + v2.x / l2 * r, y: curr.y + v2.y / l2 * r)
            if i == 0 {
                p.move(to: norm(start.x, start.y))
            } else {
                p.addLine(to: norm(start.x, start.y))
            }
            p.addQuadCurve(to: norm(end.x, end.y), control: norm(curr.x, curr.y))
        }
        p.closeSubpath()
        return p
    }

    private static func shoulderUpperPath(mirror: Bool) -> CGPath {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            norm(mirror ? 923.0 - x : x, y)
        }
        let p = CGMutablePath()
        p.move(to: pt(142, 51.0))
        p.addCurve(to: pt(208, 27.2), control1: pt(154, 36.5), control2: pt(178, 28.0))
        p.addCurve(to: pt(246, 33.0), control1: pt(226, 26.8), control2: pt(241, 28.5))
        p.addQuadCurve(to: pt(246, 34.5), control: pt(247, 33.8))
        p.addQuadCurve(to: pt(142, 52.2), control: pt(191, 42.2))
        p.closeSubpath()
        return p
    }

    private static func shoulderLowerPath(mirror: Bool) -> CGPath {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            norm(mirror ? 923.0 - x : x, y)
        }
        let p = CGMutablePath()
        p.move(to: pt(134, 54.8))
        p.addQuadCurve(to: pt(249, 35.6), control: pt(191, 44.6))
        p.addQuadCurve(to: pt(254, 47.4), control: pt(254, 40.5))
        p.addQuadCurve(to: pt(131, 68.2), control: pt(191, 56.6))
        p.addQuadCurve(to: pt(134, 54.8), control: pt(130, 61.5))
        p.closeSubpath()
        return p
    }

    private static func capsulePath(cx: CGFloat, cy: CGFloat, width: CGFloat, height: CGFloat, angleDeg: CGFloat) -> CGPath {
        let local = CGPath(
            roundedRect: CGRect(x: -width * 0.5, y: -height * 0.5, width: width, height: height),
            cornerWidth: width * 0.5,
            cornerHeight: width * 0.5,
            transform: nil
        )
        var t = CGAffineTransform(scaleX: 1.0 / 923.0, y: 1.0 / 633.0)
            .translatedBy(x: cx, y: cy)
            .rotated(by: angleDeg * .pi / 180.0)
        return local.copy(using: &t) ?? local
    }

    private static func roundedRectPath(cx: CGFloat, cy: CGFloat, width: CGFloat, height: CGFloat, cornerRadius: CGFloat) -> CGPath {
        let rect = CGRect(x: cx - width * 0.5, y: cy - height * 0.5, width: width, height: height)
        let local = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        var t = CGAffineTransform(scaleX: 1.0 / 923.0, y: 1.0 / 633.0)
        return local.copy(using: &t) ?? local
    }
}
