import AppKit
import CoreGraphics
import Foundation

package func renderRestpadIcon(px: Int) -> Data? {
    let size = CGFloat(px)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    let s = size / 512.0

    // Top-left SVG coordinate space
    ctx.translateBy(x: 0, y: size)
    ctx.scaleBy(x: s, y: -s)

    // 1. Deep Cobalt-Sapphire Squircle Background (high Dock legibility at 32px–512px)
    let bgRect = CGRect(x: 24, y: 24, width: 464, height: 464)
    let bgPath = CGPath(roundedRect: bgRect, cornerWidth: 108, cornerHeight: 108, transform: nil)

    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()
    let cs = CGColorSpaceCreateDeviceRGB()
    let colors = [
        CGColor(red: 0.145, green: 0.388, blue: 0.922, alpha: 1.0), // #2563EB electric cobalt top
        CGColor(red: 0.114, green: 0.306, blue: 0.847, alpha: 1.0), // #1D4ED8 sapphire mid
        CGColor(red: 0.059, green: 0.090, blue: 0.165, alpha: 1.0), // #0F172A deep obsidian navy bottom
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: 180, y: 24),
            end: CGPoint(x: 330, y: 488),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }
    ctx.restoreGState()

    // Subtle specular inner rim
    let rimPath = CGPath(roundedRect: CGRect(x: 30, y: 30, width: 452, height: 452), cornerWidth: 102, cornerHeight: 102, transform: nil)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22))
    ctx.setLineWidth(4)
    ctx.addPath(rimPath)
    ctx.strokePath()

    // 2. Bold Sculptural Solid Porcelain-White PS5 DualSense Silhouette
    let pad = CGMutablePath()
    pad.move(to: CGPoint(x: 158, y: 158))
    pad.addLine(to: CGPoint(x: 354, y: 158))
    pad.addCurve(to: CGPoint(x: 408, y: 202), control1: CGPoint(x: 382, y: 158), control2: CGPoint(x: 400, y: 174))
    pad.addLine(to: CGPoint(x: 432, y: 308))
    pad.addCurve(to: CGPoint(x: 386, y: 356), control1: CGPoint(x: 438, y: 338), control2: CGPoint(x: 416, y: 364))
    pad.addCurve(to: CGPoint(x: 352, y: 332), control1: CGPoint(x: 374, y: 353), control2: CGPoint(x: 364, y: 344))
    pad.addLine(to: CGPoint(x: 322, y: 302))
    pad.addLine(to: CGPoint(x: 190, y: 302))
    pad.addLine(to: CGPoint(x: 160, y: 332))
    pad.addCurve(to: CGPoint(x: 126, y: 356), control1: CGPoint(x: 148, y: 344), control2: CGPoint(x: 138, y: 353))
    pad.addCurve(to: CGPoint(x: 80, y: 308), control1: CGPoint(x: 96, y: 364), control2: CGPoint(x: 74, y: 338))
    pad.addLine(to: CGPoint(x: 104, y: 202))
    pad.addCurve(to: CGPoint(x: 158, y: 158), control1: CGPoint(x: 112, y: 174), control2: CGPoint(x: 130, y: 158))
    pad.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 20 * s, color: CGColor(red: 0.02, green: 0.04, blue: 0.12, alpha: 0.42))
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.addPath(pad)
    ctx.fillPath()
    ctx.restoreGState()

    // 3. Crisp Negative-Space Touchpad Accent Bar
    let tpad = CGMutablePath()
    tpad.move(to: CGPoint(x: 198, y: 170))
    tpad.addLine(to: CGPoint(x: 314, y: 170))
    tpad.addLine(to: CGPoint(x: 304, y: 230))
    tpad.addLine(to: CGPoint(x: 208, y: 230))
    tpad.closeSubpath()
    ctx.setFillColor(CGColor(red: 0.114, green: 0.306, blue: 0.847, alpha: 0.14))
    ctx.addPath(tpad)
    ctx.fillPath()

    let bar = CGPath(roundedRect: CGRect(x: 218, y: 194, width: 76, height: 11), cornerWidth: 5.5, cornerHeight: 5.5, transform: nil)
    ctx.setFillColor(CGColor(red: 0.145, green: 0.388, blue: 0.922, alpha: 1.0))
    ctx.addPath(bar)
    ctx.fillPath()

    // 4. Bold Sculptural Thumbstick Wells
    let deepBlue = CGColor(red: 0.10, green: 0.20, blue: 0.48, alpha: 1.0)
    ctx.setFillColor(deepBlue)
    ctx.fillEllipse(in: CGRect(x: 171, y: 241, width: 50, height: 50))
    ctx.fillEllipse(in: CGRect(x: 291, y: 241, width: 50, height: 50))

    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.fillEllipse(in: CGRect(x: 185, y: 255, width: 22, height: 22))
    ctx.fillEllipse(in: CGRect(x: 305, y: 255, width: 22, height: 22))

    // 5. Crisp D-Pad Cross
    ctx.setFillColor(deepBlue)
    ctx.addPath(CGPath(roundedRect: CGRect(x: 140, y: 192, width: 15, height: 46), cornerWidth: 4.5, cornerHeight: 4.5, transform: nil))
    ctx.addPath(CGPath(roundedRect: CGRect(x: 124.5, y: 207.5, width: 46, height: 15), cornerWidth: 4.5, cornerHeight: 4.5, transform: nil))
    ctx.fillPath()

    // 6. Crisp PlayStation 4-Button Cluster
    ctx.setFillColor(CGColor(red: 0.145, green: 0.388, blue: 0.922, alpha: 1.0))
    ctx.fillEllipse(in: CGRect(x: 355.5, y: 188, width: 17, height: 17))
    ctx.setFillColor(deepBlue)
    ctx.fillEllipse(in: CGRect(x: 374.5, y: 207, width: 17, height: 17))
    ctx.fillEllipse(in: CGRect(x: 355.5, y: 226, width: 17, height: 17))
    ctx.fillEllipse(in: CGRect(x: 336.5, y: 207, width: 17, height: 17))

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}
