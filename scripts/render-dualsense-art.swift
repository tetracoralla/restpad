#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Generates @2x (1846x1266, canonical 923x633) pure-white PS5 DualSense architectural line-art
// procedurally from photogrammetrically rectified owner hardware measurements — zero external
// base bitmaps, zero third-party edition decals, and zero Sony corporate PS trademark emblem.

let outputPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Resources/DualSenseLineArt.png"

let canonicalW = 923
let canonicalH = 633
let scale: CGFloat = 2.0
let outW = Int(CGFloat(canonicalW) * scale)
let outH = Int(CGFloat(canonicalH) * scale)
let cs = CGColorSpaceCreateDeviceRGB()

guard let ctx = CGContext(
    data: nil,
    width: outW,
    height: outH,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: cs,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fputs("Failed to allocate @2x output context\n", stderr)
    exit(1)
}

ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)
ctx.interpolationQuality = .high

// Top-left 923x633 canonical coordinate space
ctx.translateBy(x: 0, y: CGFloat(outH))
ctx.scaleBy(x: scale, y: -scale)

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: cs, components: [r / 255.0, g / 255.0, b / 255.0, a])!
}

let pureWhite     = color(255, 255, 255)
let primaryInk    = color(142, 157, 176) // #8E9DB0 primary outer & structural seams
let secondaryInk  = color(158, 172, 190) // #9EACBE medium control & secondary seams
let tertiaryInk   = color(182, 194, 209) // #B6C2D1 subtle inner cap & recessed rims
let whisperInk    = color(214, 223, 234) // #D6DFEA faint dome crease & micro-grille
let planarIconInk = color(148, 163, 184) // #94A3B8 planar button icons

let midX: CGFloat = 461.5
func pt(_ x: CGFloat, _ y: CGFloat, mirror: Bool = false) -> CGPoint {
    CGPoint(x: mirror ? (923.0 - x) : x, y: y)
}

// MARK: - 1. Shoulder Blades (Aligned 1:1 with DualSenseLayoutMap L2/L1 & R2/R1 Contours)

func shoulderCombinedPath(mirror: Bool) -> CGPath {
    let p = CGMutablePath()
    p.move(to: pt(130.5, 68.8, mirror: mirror))
    // The lower blade turns into the divider at the foot of the upper blade.
    p.addCurve(to: pt(141.0, 52.75, mirror: mirror),
               control1: pt(130.5, 59.0, mirror: mirror), control2: pt(133.0, 54.25, mirror: mirror))
    p.addCurve(to: pt(208.0, 27.2, mirror: mirror),
               control1: pt(154.0, 36.5, mirror: mirror), control2: pt(178.0, 28.4, mirror: mirror))
    p.addCurve(to: pt(254.2, 47.6, mirror: mirror),
               control1: pt(232.0, 26.24, mirror: mirror), control2: pt(254.2, 29.9216, mirror: mirror))
    p.addLine(to: pt(254.2, 54.0, mirror: mirror))
    p.addLine(to: pt(130.5, 74.0, mirror: mirror))
    p.closeSubpath()
    return p
}

func shoulderMidSeam(mirror: Bool) -> CGPath {
    let p = CGMutablePath()
    p.move(to: pt(141.0, 52.75, mirror: mirror))
    p.addQuadCurve(to: pt(249.6, 35.1, mirror: mirror), control: pt(193.0, 43.0, mirror: mirror))
    return p
}

for mirror in [false, true] {
    let blade = shoulderCombinedPath(mirror: mirror)
    ctx.addPath(blade)
    ctx.setFillColor(pureWhite)
    ctx.fillPath()

    ctx.saveGState()
    ctx.addPath(blade)
    ctx.clip()
    ctx.addPath(shoulderMidSeam(mirror: mirror))
    ctx.setStrokeColor(secondaryInk)
    ctx.setLineWidth(1.25)
    ctx.setLineCap(.round)
    ctx.strokePath()
    ctx.restoreGState()

    ctx.addPath(blade)
    ctx.setStrokeColor(primaryInk)
    ctx.setLineWidth(1.65)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.strokePath()
}

// MARK: - 2. Symmetric Body Silhouette

func buildBodyPath() -> CGPath {
    let p = CGMutablePath()
    // Tuck center top bridge cleanly behind the proud touchpad crown (drawn on top after body stroke).
    p.move(to: pt(461.5, 46.0))
    p.addLine(to: pt(624.0, 46.0))
    p.addCurve(to: pt(669.0, 47.6), control1: pt(657.3, 46.0), control2: pt(657.8, 46.0))
    p.addQuadCurve(to: pt(792.0, 68.2), control: pt(732.0, 56.6))
    p.addCurve(to: pt(817.5, 92.5), control1: pt(804.0, 70.52), control2: pt(811.2, 78.5))
    p.addCurve(to: pt(875.5, 272.0), control1: pt(841.35, 145.5), control2: pt(864.0, 204.0))
    p.addCurve(to: pt(889.0, 448.0), control1: pt(887.0, 340.0), control2: pt(894.0, 398.0))
    p.addCurve(to: pt(831.0, 587.5), control1: pt(883.2, 506.0), control2: pt(865.0, 564.38))
    p.addCurve(to: pt(782.0, 602.5), control1: pt(815.0, 598.38), control2: pt(796.0, 603.55))
    p.addCurve(to: pt(770.5, 593.0), control1: pt(775.6, 602.02), control2: pt(772.865, 598.5))
    p.addCurve(to: pt(706.0, 453.0), control1: pt(751.58, 549.0), control2: pt(729.1, 494.25))
    p.addCurve(to: pt(638.0, 403.5), control1: pt(685.56, 416.5), control2: pt(665.0, 401.475))
    p.addCurve(to: pt(582.0, 407.5), control1: pt(618.0, 405.0), control2: pt(602.0, 407.5))

    p.addLine(to: pt(582.0, 407.5, mirror: true))
    p.addCurve(to: pt(638.0, 403.5, mirror: true),
               control1: pt(602.0, 407.5, mirror: true), control2: pt(618.0, 405.0, mirror: true))
    p.addCurve(to: pt(706.0, 453.0, mirror: true),
               control1: pt(665.0, 401.475, mirror: true), control2: pt(685.56, 416.5, mirror: true))
    p.addCurve(to: pt(770.5, 593.0, mirror: true),
               control1: pt(729.1, 494.25, mirror: true), control2: pt(751.58, 549.0, mirror: true))
    p.addCurve(to: pt(782.0, 602.5, mirror: true),
               control1: pt(772.865, 598.5, mirror: true), control2: pt(775.6, 602.02, mirror: true))
    p.addCurve(to: pt(831.0, 587.5, mirror: true),
               control1: pt(796.0, 603.55, mirror: true), control2: pt(815.0, 598.38, mirror: true))
    p.addCurve(to: pt(889.0, 448.0, mirror: true),
               control1: pt(865.0, 564.38, mirror: true), control2: pt(883.2, 506.0, mirror: true))
    p.addCurve(to: pt(875.5, 272.0, mirror: true),
               control1: pt(894.0, 398.0, mirror: true), control2: pt(887.0, 340.0, mirror: true))
    p.addCurve(to: pt(817.5, 92.5, mirror: true),
               control1: pt(864.0, 204.0, mirror: true), control2: pt(841.35, 145.5, mirror: true))
    p.addCurve(to: pt(792.0, 68.2, mirror: true),
               control1: pt(811.2, 78.5, mirror: true), control2: pt(804.0, 70.52, mirror: true))
    p.addQuadCurve(to: pt(669.0, 47.6, mirror: true), control: pt(732.0, 56.6, mirror: true))
    p.addCurve(to: pt(624.0, 46.0, mirror: true),
               control1: pt(657.8, 46.0, mirror: true), control2: pt(657.3, 46.0, mirror: true))
    p.closeSubpath()
    return p
}

let bodyPath = buildBodyPath()
ctx.addPath(bodyPath)
ctx.setFillColor(pureWhite)
ctx.fillPath()

// MARK: - 3. Central Core Region & Shell Parting Seams (Clipped Inside Body)

// Join the seams below the silhouette. Clipping implicitly closes the top, stroking leaves it open.
func buildCoreRegionPath() -> CGPath {
    let p = CGMutablePath()
    p.move(to: pt(285.1, 45.0))
    p.addQuadCurve(to: pt(280.7, 74.0), control: pt(277.0, 55.5))
    p.addLine(to: pt(301.5, 178.0))
    p.addCurve(to: pt(261.0, 271.0), control1: pt(306.3, 202.0), control2: pt(284.2, 239.8))
    p.addCurve(to: pt(186.0, 412.0), control1: pt(232.0, 310.0), control2: pt(206.8, 360.0))
    p.addCurve(to: pt(111.0, 610.0), control1: pt(162.0, 472.0), control2: pt(135.0, 542.8))
    p.addLine(to: pt(111.0, 610.0, mirror: true))
    p.addCurve(to: pt(186.0, 412.0, mirror: true),
               control1: pt(135.0, 542.8, mirror: true), control2: pt(162.0, 472.0, mirror: true))
    p.addCurve(to: pt(261.0, 271.0, mirror: true),
               control1: pt(206.8, 360.0, mirror: true), control2: pt(232.0, 310.0, mirror: true))
    p.addCurve(to: pt(301.5, 178.0, mirror: true),
               control1: pt(284.2, 239.8, mirror: true), control2: pt(306.3, 202.0, mirror: true))
    p.addLine(to: pt(280.7, 74.0, mirror: true))
    p.addQuadCurve(to: pt(285.1, 45.0, mirror: true), control: pt(277.0, 55.5, mirror: true))
    return p
}

ctx.saveGState()
ctx.addPath(bodyPath)
ctx.clip()

let stickCenters = [pt(323.97, 313.34), pt(323.97, 313.34, mirror: true)]
let shellSeams = buildCoreRegionPath()

// Leave clear paper between each dome and the cradle, including both stroke radii.
ctx.saveGState()
ctx.addPath(shellSeams)
ctx.clip()
ctx.setStrokeColor(whisperInk)
ctx.setLineWidth(1.0)
for sc in stickCenters {
    ctx.strokeEllipse(in: CGRect(x: sc.x - 81.0, y: sc.y - 81.0, width: 162.0, height: 162.0))
}
ctx.restoreGState()

// The 1:5 tangent continues through the fork, with a 9.5 pt channel around the plate.
let tpUnderCradle = CGMutablePath()
tpUnderCradle.move(to: pt(301.5, 178.0))
tpUnderCradle.addLine(to: pt(302.5, 183.0))
tpUnderCradle.addQuadCurve(to: pt(356.5, 231.5), control: pt(312.2, 231.5))
tpUnderCradle.addLine(to: pt(356.5, 231.5, mirror: true))
tpUnderCradle.addQuadCurve(to: pt(302.5, 183.0, mirror: true), control: pt(312.2, 231.5, mirror: true))
tpUnderCradle.addLine(to: pt(301.5, 178.0, mirror: true))
ctx.addPath(tpUnderCradle)
ctx.setStrokeColor(secondaryInk)
ctx.setLineWidth(1.25)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.strokePath()

ctx.addPath(shellSeams)
ctx.setStrokeColor(primaryInk)
ctx.setLineWidth(1.55)
ctx.strokePath()

for mirror in [false, true] {
    let innerLip = CGMutablePath()
    innerLip.move(to: pt(140.0, 606.0, mirror: mirror))
    innerLip.addCurve(to: pt(209.5, 450.0, mirror: mirror),
                      control1: pt(162.0, 554.0, mirror: mirror), control2: pt(187.66, 492.0, mirror: mirror))
    innerLip.addCurve(to: pt(283.0, 399.5, mirror: mirror),
                      control1: pt(230.3, 410.0, mirror: mirror), control2: pt(256.0, 397.475, mirror: mirror))
    innerLip.addCurve(to: pt(342.0, 407.5, mirror: mirror),
                      control1: pt(304.0, 401.075, mirror: mirror), control2: pt(322.0, 407.5, mirror: mirror))
    ctx.addPath(innerLip)
    ctx.setStrokeColor(secondaryInk)
    ctx.setLineWidth(1.25)
    ctx.strokePath()
}

// Thumbstick Socket Wells & Concave Caps
for sc in stickCenters {
    ctx.saveGState()
    let wellRing = CGMutablePath()
    wellRing.addEllipse(in: CGRect(x: sc.x - 63.0, y: sc.y - 63.0, width: 126.0, height: 126.0))
    wellRing.addEllipse(in: CGRect(x: sc.x - 55.2, y: sc.y - 55.2, width: 110.4, height: 110.4))
    ctx.addPath(wellRing)
    ctx.clip(using: .evenOdd)
    let wellGrad = CGGradient(
        colorsSpace: cs,
        colors: [color(241, 246, 251), color(250, 252, 254), color(255, 255, 255)] as CFArray,
        locations: [0.0, 0.55, 1.0]
    )!
    ctx.drawLinearGradient(wellGrad, start: CGPoint(x: sc.x, y: sc.y - 63), end: CGPoint(x: sc.x, y: sc.y + 63), options: [])
    ctx.restoreGState()

    ctx.setStrokeColor(secondaryInk)
    ctx.setLineWidth(1.30)
    ctx.strokeEllipse(in: CGRect(x: sc.x - 63.0, y: sc.y - 63.0, width: 126.0, height: 126.0))

    ctx.setStrokeColor(tertiaryInk)
    ctx.setLineWidth(1.15)
    ctx.strokeEllipse(in: CGRect(x: sc.x - 55.2, y: sc.y - 55.2, width: 110.4, height: 110.4))

    ctx.saveGState()
    let capBevel = CGMutablePath()
    capBevel.addEllipse(in: CGRect(x: sc.x - 46.8, y: sc.y - 46.8, width: 93.6, height: 93.6))
    capBevel.addEllipse(in: CGRect(x: sc.x - 42.5, y: sc.y - 42.5, width: 85.0, height: 85.0))
    ctx.addPath(capBevel)
    ctx.clip(using: .evenOdd)
    let capGrad = CGGradient(
        colorsSpace: cs,
        colors: [color(250, 252, 254), color(238, 243, 249), color(226, 234, 243)] as CFArray,
        locations: [0.0, 0.55, 1.0]
    )!
    ctx.drawLinearGradient(capGrad, start: CGPoint(x: sc.x, y: sc.y - 47), end: CGPoint(x: sc.x, y: sc.y + 47), options: [])
    ctx.restoreGState()

    ctx.setStrokeColor(primaryInk)
    ctx.setLineWidth(1.50)
    ctx.strokeEllipse(in: CGRect(x: sc.x - 46.8, y: sc.y - 46.8, width: 93.6, height: 93.6))

    ctx.setStrokeColor(tertiaryInk)
    ctx.setLineWidth(1.05)
    ctx.strokeEllipse(in: CGRect(x: sc.x - 31.2, y: sc.y - 31.2, width: 62.4, height: 62.4))
}

ctx.restoreGState() // End body clip

ctx.addPath(bodyPath)
ctx.setStrokeColor(primaryInk)
ctx.setLineWidth(1.85)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.strokePath()

// Proud Touchpad Plate drawn on top of bodyPath stroke so its upper crown protrudes
// with a single crisp outline and zero top-corner intersections.
let tpOuter = CGMutablePath()
let crownStart = pt(309.0, 43.0)
let corner = pt(284.68, 45.4) // On the extension of the 1:5 plate flank.
let crownSlope = (crownStart.y - corner.y) / (crownStart.x - corner.x)
tpOuter.move(to: crownStart)
tpOuter.addQuadCurve(to: pt(crownStart.x, crownStart.y, mirror: true),
                     control: pt(midX, crownStart.y + (midX - crownStart.x) * crownSlope))
tpOuter.addQuadCurve(to: pt(633.0, 72.0), control: pt(corner.x, corner.y, mirror: true))
tpOuter.addLine(to: pt(611.0, 182.0))
tpOuter.addQuadCurve(to: pt(567.0, 222.0), control: pt(603.0, 222.0))
tpOuter.addLine(to: pt(356.0, 222.0))
tpOuter.addQuadCurve(to: pt(312.0, 182.0), control: pt(320.0, 222.0))
tpOuter.addLine(to: pt(290.0, 72.0))
tpOuter.addQuadCurve(to: crownStart, control: corner)
tpOuter.closeSubpath()
ctx.addPath(tpOuter)
ctx.setFillColor(pureWhite)
ctx.fillPath()
ctx.addPath(tpOuter)
ctx.setStrokeColor(primaryInk)
ctx.setLineWidth(1.65)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.strokePath()

// MARK: - 4. Rounded Polygon Helper

func roundedPolygon(_ raw: [(CGFloat, CGFloat)], radius: CGFloat) -> CGPath {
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
        let pStart = CGPoint(x: curr.x + v1.x / l1 * r, y: curr.y + v1.y / l1 * r)
        let pEnd = CGPoint(x: curr.x + v2.x / l2 * r, y: curr.y + v2.y / l2 * r)
        if i == 0 { p.move(to: pStart) } else { p.addLine(to: pStart) }
        p.addQuadCurve(to: pEnd, control: curr)
    }
    p.closeSubpath()
    return p
}

// MARK: - 5. D-Pad 4 Sculpted Crystal Keycaps & Planar Directional Arrows

let dpadCap = roundedPolygon([
    (-26.0, -74.5), (26.0, -74.5), (26.0, -38.0), (0.0, -12.0), (-26.0, -38.0)
], radius: 10.5)

for quarter in 0..<4 {
    var placement = CGAffineTransform(translationX: 191.0, y: 193.0).rotated(by: CGFloat(quarter) * .pi / 2)
    let outerCap = dpadCap.copy(using: &placement)!
    let bbox = outerCap.boundingBoxOfPath

    // Clip the bevel to the inner half of a centered stroke. Light stays vertical on all four caps.
    ctx.saveGState()
    ctx.addPath(outerCap)
    ctx.clip()
    ctx.addPath(outerCap)
    ctx.setLineWidth(8.0)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let bevelGrad = CGGradient(
        colorsSpace: cs,
        colors: [color(248, 250, 253), color(237, 242, 249), color(224, 232, 242)] as CFArray,
        locations: [0.0, 0.55, 1.0]
    )!
    ctx.drawLinearGradient(bevelGrad, start: CGPoint(x: bbox.midX, y: bbox.minY), end: CGPoint(x: bbox.midX, y: bbox.maxY), options: [])
    ctx.restoreGState()

    ctx.addPath(outerCap)
    ctx.setStrokeColor(primaryInk)
    ctx.setLineWidth(1.50)
    ctx.strokePath()

    ctx.saveGState()
    ctx.concatenate(placement)
    ctx.translateBy(x: 0, y: -54.5)
    ctx.addPath(roundedPolygon([(0.0, -6.2), (6.6, 3.6), (-6.6, 3.6)], radius: 1.6))
    ctx.setFillColor(planarIconInk)
    ctx.fillPath()
    ctx.restoreGState()
}

// MARK: - 6. Right 4 Crystal Circular Face Buttons & Planar Geometric Marks

enum FaceGlyph { case triangle, circle, cross, square }
let faceSpecs: [(CGPoint, FaceGlyph)] = [
    (CGPoint(x: 732.0, y: 130.5), .triangle),
    (CGPoint(x: 794.5, y: 193.0), .circle),
    (CGPoint(x: 732.0, y: 255.5), .cross),
    (CGPoint(x: 669.5, y: 193.0), .square),
]

for (c, glyph) in faceSpecs {
    let outerRect = CGRect(x: c.x - 27.2, y: c.y - 27.2, width: 54.4, height: 54.4)
    let innerRect = CGRect(x: c.x - 23.0, y: c.y - 23.0, width: 46.0, height: 46.0)
    ctx.setFillColor(pureWhite)
    ctx.fillEllipse(in: outerRect)

    ctx.saveGState()
    let ring = CGMutablePath()
    ring.addEllipse(in: outerRect)
    ring.addEllipse(in: innerRect)
    ctx.addPath(ring)
    ctx.clip(using: .evenOdd)
    let bevelGrad = CGGradient(
        colorsSpace: cs,
        colors: [color(248, 250, 253), color(236, 241, 248), color(223, 231, 241)] as CFArray,
        locations: [0.0, 0.55, 1.0]
    )!
    ctx.drawLinearGradient(bevelGrad, start: CGPoint(x: c.x, y: c.y - 27.5), end: CGPoint(x: c.x, y: c.y + 27.5), options: [])
    ctx.restoreGState()

    ctx.setStrokeColor(primaryInk)
    ctx.setLineWidth(1.50)
    ctx.strokeEllipse(in: outerRect)

    ctx.saveGState()
    ctx.translateBy(x: c.x, y: c.y)
    ctx.setStrokeColor(planarIconInk)
    ctx.setLineWidth(2.75)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    switch glyph {
    case .triangle:
        ctx.addPath(roundedPolygon([(0.0, -11.5), (11.8, 8.5), (-11.8, 8.5)], radius: 1.8))
        ctx.strokePath()
    case .circle:
        ctx.strokeEllipse(in: CGRect(x: -11.4, y: -11.4, width: 22.8, height: 22.8))
    case .cross:
        let d: CGFloat = 10.0
        ctx.move(to: CGPoint(x: -d, y: -d)); ctx.addLine(to: CGPoint(x: d, y: d))
        ctx.move(to: CGPoint(x:  d, y: -d)); ctx.addLine(to: CGPoint(x: -d, y: d))
        ctx.strokePath()
    case .square:
        ctx.addPath(CGPath(roundedRect: CGRect(x: -9.8, y: -9.8, width: 19.6, height: 19.6), cornerWidth: 2.0, cornerHeight: 2.0, transform: nil))
        ctx.strokePath()
    }
    ctx.restoreGState()
}

// MARK: - 7. Create & Options Tilted Capsules + Micro Legend Marks

func drawTiltedCapsule(cx: CGFloat, cy: CGFloat, w: CGFloat, h: CGFloat, angleDeg: CGFloat, isCreate: Bool) {
    ctx.saveGState()
    ctx.translateBy(x: cx, y: cy)
    ctx.rotate(by: angleDeg * .pi / 180.0)
    let cap = CGPath(roundedRect: CGRect(x: -w * 0.5, y: -h * 0.5, width: w, height: h),
                     cornerWidth: w * 0.5, cornerHeight: w * 0.5, transform: nil)
    ctx.addPath(cap)
    ctx.setFillColor(pureWhite)
    ctx.fillPath()
    ctx.addPath(cap)
    ctx.setStrokeColor(secondaryInk)
    ctx.setLineWidth(1.40)
    ctx.strokePath()

    ctx.setStrokeColor(tertiaryInk)
    ctx.setLineWidth(1.10)
    ctx.setLineCap(.round)
    if isCreate {
        ctx.move(to: CGPoint(x: 0, y: -26.5)); ctx.addLine(to: CGPoint(x: 0, y: -33.0))
        ctx.move(to: CGPoint(x: -5.2, y: -25.2)); ctx.addLine(to: CGPoint(x: -8.2, y: -31.0))
        ctx.move(to: CGPoint(x: 5.2, y: -25.2)); ctx.addLine(to: CGPoint(x: 8.2, y: -31.0))
    } else {
        for row in 0..<3 {
            let ly = -32.5 + CGFloat(row) * 3.4
            ctx.move(to: CGPoint(x: -5.8, y: ly)); ctx.addLine(to: CGPoint(x: 5.8, y: ly))
        }
    }
    ctx.strokePath()
    ctx.restoreGState()
}
drawTiltedCapsule(cx: 259.0, cy: 100.0, w: 21.5, h: 38.5, angleDeg: -6.2, isCreate: true)
drawTiltedCapsule(cx: 664.0, cy: 100.0, w: 21.5, h: 38.5, angleDeg:  6.2, isCreate: false)

// MARK: - 8. Center Bridge Speaker 9-Hole Grille (5 + 4), Mute Pill, Mic Slot & Restpad Stage Emblem

ctx.setStrokeColor(whisperInk)
ctx.setLineWidth(0.95)
for i in 0..<5 {
    let hx = midX + CGFloat(i - 2) * 16.0
    ctx.strokeEllipse(in: CGRect(x: hx - 3.6, y: 247.5 - 3.6, width: 7.2, height: 7.2))
}
for i in 0..<4 {
    let hx = midX + (CGFloat(i) - 1.5) * 16.0
    ctx.strokeEllipse(in: CGRect(x: hx - 3.6, y: 259.5 - 3.6, width: 7.2, height: 7.2))
}

let mutePath = CGPath(roundedRect: CGRect(x: midX - 21.5, y: 353.5, width: 43.0, height: 12.6),
                      cornerWidth: 6.3, cornerHeight: 6.3, transform: nil)
ctx.addPath(mutePath)
ctx.setFillColor(pureWhite)
ctx.fillPath()
ctx.addPath(mutePath)
ctx.setStrokeColor(secondaryInk)
ctx.setLineWidth(1.40)
ctx.strokePath()

let micSlot = CGPath(roundedRect: CGRect(x: midX - 7.5, y: 393.0, width: 15.0, height: 4.2),
                     cornerWidth: 2.1, cornerHeight: 2.1, transform: nil)
ctx.addPath(micSlot)
ctx.setStrokeColor(tertiaryInk)
ctx.setLineWidth(1.05)
ctx.strokePath()

// Center the concentric frame and capsule on the grille and mute pill.
do {
    let cy: CGFloat = 307.5
    let outerFrame = CGPath(
        roundedRect: CGRect(x: midX - 15.0, y: cy - 11.0, width: 30.0, height: 22.0),
        cornerWidth: 7.5, cornerHeight: 7.5, transform: nil
    )
    ctx.addPath(outerFrame)
    ctx.setStrokeColor(planarIconInk)
    ctx.setLineWidth(2.45)
    ctx.strokePath()

    let innerCore = CGPath(
        roundedRect: CGRect(x: midX - 6.8, y: cy - 3.4, width: 13.6, height: 6.8),
        cornerWidth: 3.4, cornerHeight: 3.4, transform: nil
    )
    ctx.addPath(innerCore)
    ctx.setFillColor(planarIconInk)
    ctx.fillPath()
}

guard let outCG = ctx.makeImage() else {
    fputs("Failed to make output CGImage\n", stderr)
    exit(1)
}
let rep = NSBitmapImageRep(cgImage: outCG)
rep.size = NSSize(width: canonicalW, height: canonicalH)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}
try pngData.write(to: URL(fileURLWithPath: outputPath))
print("Rendered procedural DualSense line-art: \(outputPath) (\(outW)x\(outH) @2x)")
