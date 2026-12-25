import CoreGraphics
import Foundation

/// Dependency-free W3C SVG geometry parser for verbatim upstream Lucide 24×24 icon nodes.
/// Supports `path` (`M/m, L/l, H/h, V/v, C/c, S/s, Q/q, T/t, A/a, Z/z` with exact SVG F.6.5/F.6.6
/// elliptical arc parameterization), `line`, `circle`, and `rect(rx:)`.
public enum LucideSVG {
    public enum Element: Sendable {
        case path(String)
        case line(x1: CGFloat, y1: CGFloat, x2: CGFloat, y2: CGFloat)
        case circle(cx: CGFloat, cy: CGFloat, r: CGFloat)
        case rect(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, rx: CGFloat)
    }

    public static func buildPath(elements: [Element], in size: CGSize) -> CGPath {
        let scale = min(size.width, size.height) / 24.0
        let ox = (size.width - 24.0 * scale) * 0.5
        let oy = (size.height - 24.0 * scale) * 0.5

        let raw = CGMutablePath()
        for el in elements {
            switch el {
            case .path(let d):
                appendPathData(d, to: raw)
            case .line(let x1, let y1, let x2, let y2):
                raw.move(to: CGPoint(x: x1, y: y1))
                raw.addLine(to: CGPoint(x: x2, y: y2))
            case .circle(let cx, let cy, let r):
                raw.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
            case .rect(let x, let y, let width, let height, let rx):
                let cr = min(rx, min(width, height) * 0.5)
                raw.addPath(CGPath(
                    roundedRect: CGRect(x: x, y: y, width: width, height: height),
                    cornerWidth: cr,
                    cornerHeight: cr,
                    transform: nil
                ))
            }
        }

        var transform = CGAffineTransform(translationX: ox, y: oy).scaledBy(x: scale, y: scale)
        return raw.copy(using: &transform) ?? raw
    }

    // MARK: - W3C SVG Path Data Parser

    private static func appendPathData(_ d: String, to path: CGMutablePath) {
        let chars = Array(d.utf8)
        let count = chars.count
        var i = 0

        func skipSeparators() {
            while i < count {
                let c = chars[i]
                if c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0x2C { // whitespace or ','
                    i += 1
                } else {
                    break
                }
            }
        }

        func isCommand(_ c: UInt8) -> Bool {
            (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)
        }

        func hasNumberAhead() -> Bool {
            skipSeparators()
            guard i < count else { return false }
            let c = chars[i]
            return (c >= 0x30 && c <= 0x39) || c == 0x2D || c == 0x2B || c == 0x2E // 0-9, -, +, .
        }

        func readNumber() -> CGFloat? {
            skipSeparators()
            guard i < count else { return nil }
            let start = i
            if chars[i] == 0x2D || chars[i] == 0x2B { i += 1 }
            var sawDot = false
            while i < count {
                let c = chars[i]
                if c >= 0x30 && c <= 0x39 {
                    i += 1
                } else if c == 0x2E && !sawDot {
                    sawDot = true
                    i += 1
                } else {
                    break
                }
            }
            if i < count && (chars[i] == 0x65 || chars[i] == 0x45) { // exponent e/E
                i += 1
                if i < count && (chars[i] == 0x2D || chars[i] == 0x2B) { i += 1 }
                while i < count && chars[i] >= 0x30 && chars[i] <= 0x39 { i += 1 }
            }
            guard i > start, let str = String(bytes: chars[start..<i], encoding: .utf8), let val = Double(str) else {
                return nil
            }
            return CGFloat(val)
        }

        func readFlag() -> Bool? {
            skipSeparators()
            guard i < count else { return nil }
            let c = chars[i]
            if c == 0x30 { i += 1; return false }
            if c == 0x31 { i += 1; return true }
            return nil
        }

        var curr = CGPoint.zero
        var subpathStart = CGPoint.zero
        var lastCubicControl: CGPoint? = nil
        var lastQuadControl: CGPoint? = nil
        var cmd: UInt8 = 0

        while true {
            skipSeparators()
            guard i < count else { break }
            if isCommand(chars[i]) {
                cmd = chars[i]
                i += 1
            } else if cmd == 0 {
                break
            }

            switch cmd {
            case UInt8(ascii: "M"), UInt8(ascii: "m"):
                let rel = (cmd == UInt8(ascii: "m"))
                guard let x = readNumber(), let y = readNumber() else { break }
                curr = rel ? CGPoint(x: curr.x + x, y: curr.y + y) : CGPoint(x: x, y: y)
                path.move(to: curr)
                subpathStart = curr
                lastCubicControl = nil
                lastQuadControl = nil
                // Per SVG spec, additional coordinate pairs after M/m are treated as implicit L/l
                cmd = rel ? UInt8(ascii: "l") : UInt8(ascii: "L")

            case UInt8(ascii: "L"), UInt8(ascii: "l"):
                let rel = (cmd == UInt8(ascii: "l"))
                while hasNumberAhead() {
                    guard let x = readNumber(), let y = readNumber() else { break }
                    curr = rel ? CGPoint(x: curr.x + x, y: curr.y + y) : CGPoint(x: x, y: y)
                    path.addLine(to: curr)
                    lastCubicControl = nil
                    lastQuadControl = nil
                }

            case UInt8(ascii: "H"), UInt8(ascii: "h"):
                let rel = (cmd == UInt8(ascii: "h"))
                while hasNumberAhead() {
                    guard let x = readNumber() else { break }
                    curr = CGPoint(x: rel ? curr.x + x : x, y: curr.y)
                    path.addLine(to: curr)
                    lastCubicControl = nil
                    lastQuadControl = nil
                }

            case UInt8(ascii: "V"), UInt8(ascii: "v"):
                let rel = (cmd == UInt8(ascii: "v"))
                while hasNumberAhead() {
                    guard let y = readNumber() else { break }
                    curr = CGPoint(x: curr.x, y: rel ? curr.y + y : y)
                    path.addLine(to: curr)
                    lastCubicControl = nil
                    lastQuadControl = nil
                }

            case UInt8(ascii: "C"), UInt8(ascii: "c"):
                let rel = (cmd == UInt8(ascii: "c"))
                while hasNumberAhead() {
                    guard let x1 = readNumber(), let y1 = readNumber(),
                          let x2 = readNumber(), let y2 = readNumber(),
                          let x = readNumber(), let y = readNumber() else { break }
                    let c1 = rel ? CGPoint(x: curr.x + x1, y: curr.y + y1) : CGPoint(x: x1, y: y1)
                    let c2 = rel ? CGPoint(x: curr.x + x2, y: curr.y + y2) : CGPoint(x: x2, y: y2)
                    let end = rel ? CGPoint(x: curr.x + x, y: curr.y + y) : CGPoint(x: x, y: y)
                    path.addCurve(to: end, control1: c1, control2: c2)
                    curr = end
                    lastCubicControl = c2
                    lastQuadControl = nil
                }

            case UInt8(ascii: "S"), UInt8(ascii: "s"):
                let rel = (cmd == UInt8(ascii: "s"))
                while hasNumberAhead() {
                    guard let x2 = readNumber(), let y2 = readNumber(),
                          let x = readNumber(), let y = readNumber() else { break }
                    let c1: CGPoint
                    if let prev = lastCubicControl {
                        c1 = CGPoint(x: 2 * curr.x - prev.x, y: 2 * curr.y - prev.y)
                    } else {
                        c1 = curr
                    }
                    let c2 = rel ? CGPoint(x: curr.x + x2, y: curr.y + y2) : CGPoint(x: x2, y: y2)
                    let end = rel ? CGPoint(x: curr.x + x, y: curr.y + y) : CGPoint(x: x, y: y)
                    path.addCurve(to: end, control1: c1, control2: c2)
                    curr = end
                    lastCubicControl = c2
                    lastQuadControl = nil
                }

            case UInt8(ascii: "Q"), UInt8(ascii: "q"):
                let rel = (cmd == UInt8(ascii: "q"))
                while hasNumberAhead() {
                    guard let x1 = readNumber(), let y1 = readNumber(),
                          let x = readNumber(), let y = readNumber() else { break }
                    let c1 = rel ? CGPoint(x: curr.x + x1, y: curr.y + y1) : CGPoint(x: x1, y: y1)
                    let end = rel ? CGPoint(x: curr.x + x, y: curr.y + y) : CGPoint(x: x, y: y)
                    path.addQuadCurve(to: end, control: c1)
                    curr = end
                    lastQuadControl = c1
                    lastCubicControl = nil
                }

            case UInt8(ascii: "T"), UInt8(ascii: "t"):
                let rel = (cmd == UInt8(ascii: "t"))
                while hasNumberAhead() {
                    guard let x = readNumber(), let y = readNumber() else { break }
                    let c1: CGPoint
                    if let prev = lastQuadControl {
                        c1 = CGPoint(x: 2 * curr.x - prev.x, y: 2 * curr.y - prev.y)
                    } else {
                        c1 = curr
                    }
                    let end = rel ? CGPoint(x: curr.x + x, y: curr.y + y) : CGPoint(x: x, y: y)
                    path.addQuadCurve(to: end, control: c1)
                    curr = end
                    lastQuadControl = c1
                    lastCubicControl = nil
                }

            case UInt8(ascii: "A"), UInt8(ascii: "a"):
                let rel = (cmd == UInt8(ascii: "a"))
                while hasNumberAhead() {
                    guard let rx = readNumber(), let ry = readNumber(),
                          let rotDeg = readNumber(),
                          let largeArc = readFlag(), let sweep = readFlag(),
                          let x = readNumber(), let y = readNumber() else { break }
                    let end = rel ? CGPoint(x: curr.x + x, y: curr.y + y) : CGPoint(x: x, y: y)
                    appendSVGArc(
                        to: path,
                        from: curr,
                        to: end,
                        rx: abs(Double(rx)),
                        ry: abs(Double(ry)),
                        rotationDeg: Double(rotDeg),
                        largeArc: largeArc,
                        sweep: sweep
                    )
                    curr = end
                    lastCubicControl = nil
                    lastQuadControl = nil
                }

            case UInt8(ascii: "Z"), UInt8(ascii: "z"):
                path.closeSubpath()
                curr = subpathStart
                lastCubicControl = nil
                lastQuadControl = nil
                cmd = 0

            default:
                cmd = 0
            }
        }
    }

    // W3C SVG 1.1 Implementation Notes F.6.5 & F.6.6: endpoint-to-center elliptical arc conversion
    // subdivided into <= 90-degree cubic Bézier segments.
    private static func appendSVGArc(
        to path: CGMutablePath,
        from p1: CGPoint,
        to p2: CGPoint,
        rx rxIn: Double,
        ry ryIn: Double,
        rotationDeg: Double,
        largeArc: Bool,
        sweep: Bool
    ) {
        let x1 = Double(p1.x), y1 = Double(p1.y)
        let x2 = Double(p2.x), y2 = Double(p2.y)
        if hypot(x2 - x1, y2 - y1) < 1e-7 { return }
        if rxIn < 1e-7 || ryIn < 1e-7 {
            path.addLine(to: p2)
            return
        }

        let phi = rotationDeg * .pi / 180.0
        let cosPhi = cos(phi), sinPhi = sin(phi)
        let dx2 = (x1 - x2) * 0.5
        let dy2 = (y1 - y2) * 0.5
        let x1p =  cosPhi * dx2 + sinPhi * dy2
        let y1p = -sinPhi * dx2 + cosPhi * dy2

        var rx = rxIn
        var ry = ryIn
        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1.0 {
            let s = sqrt(lambda)
            rx *= s
            ry *= s
        }

        let rx2 = rx * rx, ry2 = ry * ry
        let x1p2 = x1p * x1p, y1p2 = y1p * y1p
        let num = max(0.0, rx2 * ry2 - rx2 * y1p2 - ry2 * x1p2)
        let den = max(1e-12, rx2 * y1p2 + ry2 * x1p2)
        let coef = (largeArc == sweep ? -1.0 : 1.0) * sqrt(num / den)
        let cxp = coef * (rx * y1p / ry)
        let cyp = coef * (-ry * x1p / rx)

        let cx = cosPhi * cxp - sinPhi * cyp + (x1 + x2) * 0.5
        let cy = sinPhi * cxp + cosPhi * cyp + (y1 + y2) * 0.5

        func angleBetween(_ ux: Double, _ uy: Double, _ vx: Double, _ vy: Double) -> Double {
            let dot = ux * vx + uy * vy
            let mag = max(1e-12, hypot(ux, uy) * hypot(vx, vy))
            var ang = acos(min(1.0, max(-1.0, dot / mag)))
            if ux * vy - uy * vx < 0 { ang = -ang }
            return ang
        }

        let ux = (x1p - cxp) / rx, uy = (y1p - cyp) / ry
        let vx = (-x1p - cxp) / rx, vy = (-y1p - cyp) / ry
        let theta1 = angleBetween(1.0, 0.0, ux, uy)
        var dTheta = angleBetween(ux, uy, vx, vy)
        if !sweep && dTheta > 0 { dTheta -= 2.0 * .pi }
        if sweep && dTheta < 0 { dTheta += 2.0 * .pi }

        let segs = max(1, Int(ceil(abs(dTheta) / (.pi * 0.5))))
        let delta = dTheta / Double(segs)
        let alpha = (4.0 / 3.0) * tan(delta * 0.25)

        func mapPoint(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(
                x: cosPhi * (rx * x) - sinPhi * (ry * y) + cx,
                y: sinPhi * (rx * x) + cosPhi * (ry * y) + cy
            )
        }

        var t = theta1
        for _ in 0..<segs {
            let tNext = t + delta
            let cosT = cos(t), sinT = sin(t)
            let cosN = cos(tNext), sinN = sin(tNext)
            let c1 = mapPoint(cosT - alpha * sinT, sinT + alpha * cosT)
            let c2 = mapPoint(cosN + alpha * sinN, sinN - alpha * cosN)
            let ep = mapPoint(cosN, sinN)
            path.addCurve(to: ep, control1: c1, control2: c2)
            t = tNext
        }
    }
}
