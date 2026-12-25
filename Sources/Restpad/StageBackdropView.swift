import AppKit
import RestpadCore
import SwiftUI

// MARK: - StageRGBColor SwiftUI Bridge

extension StageRGBColor {
    var swiftUIColor: Color {
        Color(red: r, green: g, blue: b)
    }
}

// MARK: - Stage projection

/// Stage coordinates are in points from the controller center, with positive Z toward the viewer.
struct StageCamera3D: GeometryEffect {
    static let spring = Animation.spring(response: 0.34, dampingFraction: 0.86)
    static let focalLength: CGFloat = DualSenseLayoutMap.stageFocalLength
    static let maxTiltDegrees: CGFloat = DualSenseLayoutMap.stageMaxTiltDegrees

    private let parallax: CGPoint
    private let rotation: CATransform3D
    private let planeZ: CGFloat

    var parallaxOffset: CGPoint { parallax }

    init(parallax: CGPoint, enabled: Bool, planeZ: CGFloat = 0) {
        let offset = enabled ? parallax : .zero
        self.parallax = offset
        self.planeZ = planeZ
        let radians = Self.maxTiltDegrees * .pi / 180
        let pitch = CATransform3DMakeRotation(-offset.y * radians, 1, 0, 0)
        let yaw = CATransform3DMakeRotation(offset.x * radians, 0, 1, 0)
        rotation = CATransform3DConcat(pitch, yaw)
    }

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(parallax.x, parallax.y) }
        set {
            self = Self(
                parallax: CGPoint(x: newValue.first, y: newValue.second),
                enabled: true,
                planeZ: planeZ
            )
        }
    }

    func project(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CGPoint {
        // Core Animation uses row vectors. Read the very same X-then-Y rotation as the plane below.
        let rx = x * rotation.m11 + y * rotation.m21 + z * rotation.m31
        let ry = x * rotation.m12 + y * rotation.m22 + z * rotation.m32
        let rz = x * rotation.m13 + y * rotation.m23 + z * rotation.m33
        let denom = max(120.0, Self.focalLength - rz)
        let scale = Self.focalLength / denom
        return CGPoint(x: rx * scale, y: ry * scale)
    }

    func polar(_ radius: CGFloat, _ degrees: CGFloat, _ z: CGFloat) -> CGPoint {
        let angle = degrees * .pi / 180
        return project(radius * cos(angle), radius * sin(angle), z)
    }

    func arc(_ radius: CGFloat, from start: CGFloat, to end: CGFloat, z: CGFloat) -> Path {
        var path = Path()
        path.move(to: polar(radius, start, z))
        let count = Int(ceil((end - start) / 2))
        for i in 1...count {
            path.addLine(to: polar(radius, start + (end - start) * CGFloat(i) / CGFloat(count), z))
        }
        return path
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        // Pure 1x logical-point projection so live Core Animation GPU compositing and
        // `DualSenseLayoutMap.PlanarHomography` share the exact same center pivot and focal length.
        let cx = size.width * 0.5
        let cy = size.height * 0.5
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / Self.focalLength
        let local = CATransform3DMakeTranslation(-cx, -cy, planeZ)
        let rotated = CATransform3DConcat(local, rotation)
        let projected = CATransform3DConcat(rotated, perspective)
        return ProjectionTransform(CATransform3DConcat(projected, CATransform3DMakeTranslation(cx, cy, 0)))
    }
}

private extension Path {
    mutating func segment(_ a: CGPoint, _ b: CGPoint) {
        move(to: a)
        addLine(to: b)
    }
}

private struct StageProjectionModifier: ViewModifier {
    let parallax: CGPoint
    let enabled: Bool
    let z: CGFloat
    let shadowColor: Color?
    let shadowRadius: CGFloat
    let shadowX: CGFloat
    let shadowY: CGFloat

    func body(content: Content) -> some View {
        // Pad before projecting so the near tilted edge never clips, while keeping Core Animation's
        // native 1x logical-point GPU projection (zero `.drawingGroup()` 2x pivot mismatch).
        let bleed: CGFloat = 88
        content
            .compositingGroup()
            .padding(bleed)
            .modifier(StageCamera3D(parallax: parallax, enabled: enabled, planeZ: z))
            .shadow(
                color: shadowColor ?? .clear,
                radius: shadowColor == nil ? 0 : shadowRadius,
                x: shadowX,
                y: shadowY
            )
            .padding(-bleed)
            .animation(StageCamera3D.spring, value: parallax)
    }
}

extension View {
    func stageProjection(
        parallax: CGPoint,
        enabled: Bool,
        z: CGFloat = 0,
        shadowColor: Color? = nil,
        shadowRadius: CGFloat = 0,
        shadowX: CGFloat = 0,
        shadowY: CGFloat = 0
    ) -> some View {
        modifier(
            StageProjectionModifier(
                parallax: parallax,
                enabled: enabled,
                z: z,
                shadowColor: shadowColor,
                shadowRadius: shadowRadius,
                shadowX: shadowX,
                shadowY: shadowY
            )
        )
    }
}

/// Interpolate the camera before drawing so every vertex follows the controller's spring.
private struct StageCanvas: View, Animatable {
    nonisolated var camera: StageCamera3D
    let stage: CGRect
    let draw: (inout GraphicsContext, CGSize, StageCamera3D) -> Void

    nonisolated var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { camera.animatableData }
        set { camera.animatableData = newValue }
    }

    var body: some View {
        GeometryReader { content in
            let size = content.size
            let top = content.safeAreaInsets.top
            Canvas { ctx, _ in
                guard stage.width > 0, stage.height > 0 else { return }
                ctx.translateBy(x: stage.midX, y: stage.midY + top)
                draw(&ctx, size, camera)
            }
            .ignoresSafeArea(edges: .top)
        }
    }
}

// MARK: - Construct Water-Wave Ripple State

struct StageRipple: Identifiable, Equatable, Sendable {
    let id: UUID
    /// Normalized `[0...1] × [0...1]` origin in window canvas coordinates.
    let origin: UnitPoint
    let startTime: TimeInterval
    let duration: TimeInterval
    let tintLayer: BindingLayer?

    init(
        id: UUID = UUID(),
        origin: UnitPoint,
        startTime: TimeInterval = Date.timeIntervalSinceReferenceDate,
        duration: TimeInterval = 2.35,
        tintLayer: BindingLayer? = nil
    ) {
        self.id = id
        self.origin = origin
        self.startTime = startTime
        self.duration = duration
        self.tintLayer = tintLayer
    }
}

// MARK: - Modification-Aware SVG Cache & Directory Watcher

@MainActor
enum StageSVGCache {
    private struct Entry {
        let modDate: Date?
        let image: NSImage
    }
    private static var entries: [URL: Entry] = [:]

    static func image(for url: URL?) -> NSImage? {
        guard let url else { return nil }
        let modDate: Date?
        do {
            let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
            modDate = attrs[.modificationDate] as? Date
        } catch {
            NSLog("Restpad: could not stat SVG '\(url.path)': \(error.localizedDescription)")
            return nil
        }
        if let cached = entries[url], cached.modDate == modDate {
            return cached.image
        }
        guard let loaded = NSImage(contentsOf: url) else {
            NSLog("Restpad: failed to render SVG '\(url.path)' via NSImage")
            return nil
        }
        entries[url] = Entry(modDate: modDate, image: loaded)
        return loaded
    }
}

@MainActor
final class StageThemeDirectoryWatcher {
    private var sources: [DispatchSourceFileSystemObject] = []

    func watch(directoryURL: URL, onChange: @escaping @MainActor () -> Void) {
        stop()
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directoryURL.path, isDirectory: &isDir), isDir.boolValue else {
            return
        }
        var targetDirs: [URL] = [directoryURL]
        if let children = try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for child in children {
                var childIsDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: child.path, isDirectory: &childIsDir), childIsDir.boolValue {
                    targetDirs.append(child)
                }
            }
        }
        for dirURL in targetDirs {
            let fd = open(dirURL.path, O_EVTONLY)
            guard fd >= 0 else { continue }
            let src = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.write, .delete, .rename, .attrib],
                queue: .main
            )
            src.setEventHandler {
                Task { @MainActor in onChange() }
            }
            src.setCancelHandler {
                close(fd)
            }
            sources.append(src)
            src.resume()
        }
    }

    func stop() {
        for src in sources {
            src.cancel()
        }
        sources.removeAll()
    }

    isolated deinit {
        stop()
    }
}

/// Clockwise right-hand curves from render-dualsense-art.swift, in its 923 × 633 space.
/// Each integer parameter starts a new Bézier. Cache the offset samples, never the projection.
private struct SketchContour {
    typealias Vector = SIMD2<Double>

    struct Sample {
        let point: Vector
        let edgePoint: Vector
        let tangent: Vector
        var normal: Vector { [tangent.y, -tangent.x] }
    }

    private static let steps = 32
    private let samples: [Sample]

    init(_ start: Vector, _ curves: [(Vector, Vector, Vector)], offset: Double) {
        var a = start
        var result: [Sample] = []
        for (b, c, d) in curves {
            for i in (result.isEmpty ? 0 : 1)...Self.steps {
                let t = Double(i) / Double(Self.steps)
                let u = 1 - t
                let ab = u * a + t * b
                let bc = u * b + t * c
                let cd = u * c + t * d
                let p = u * ab + t * bc
                let q = u * bc + t * cd
                let delta = q - p
                let tangent = delta / hypot(delta.x, delta.y)
                let normal = Vector(tangent.y, -tangent.x)
                let rawEdge = u * p + t * q - Vector(461.5, 316.5)
                let point = rawEdge + offset * normal
                result.append(Sample(point: point, edgePoint: rawEdge, tangent: tangent))
            }
            a = d
        }
        samples = result
    }

    private func index(_ t: Double) -> Int { Int((t * Double(Self.steps)).rounded()) }

    subscript(_ t: Double) -> Sample { samples[index(t)] }
    subscript(_ range: ClosedRange<Double>) -> ArraySlice<Sample> {
        samples[index(range.lowerBound)...index(range.upperBound)]
    }

    static let wing = SketchContour([792, 68.2], [
        ([804, 70.52], [811.2, 78.5], [817.5, 92.5]),
        ([841.35, 145.5], [864, 204], [875.5, 272]),
        ([887, 340], [894, 398], [889, 448]),
        ([883.2, 506], [865, 564.38], [831, 587.5]),
        ([815, 598.38], [796, 603.55], [782, 602.5]),
    ], offset: 108)

    static let shoulder = SketchContour([668.8, 47.6], [
        ([668.8, 29.9216], [691, 26.24], [715, 27.2]),
        ([745, 28.4], [769, 36.5], [782, 52.75]),
    ], offset: 88)

    static let arch = SketchContour([770.5, 593], [
        ([751.58, 549], [729.1, 494.25], [706, 453]),
        ([685.56, 416.5], [665, 401.475], [638, 403.5]),
        ([618, 405], [602, 407.5], [582, 407.5]),
    ], offset: 40)

    static let crown: SketchContour = {
        // Split tpOuter's quadratic at its apex and elevate the right half to a cubic.
        let slope = (43.0 - 45.4) / (309.0 - 284.68)
        let apex = Vector(461.5, 43 + 152.5 * slope / 2)
        let control = Vector(537.75, apex.y)
        let corner = Vector(614, 43)
        return SketchContour(apex, [
            (apex + (control - apex) * (2 / 3), corner + (control - corner) * (2 / 3), corner),
        ], offset: 78)
    }()
}

// MARK: - Shared Multi-Pass 3D Render Helpers (Astrolabe Back/Front + Welded Prism Rim Light)

enum StageSkinPasses {
    struct OrbitSpec {
        let rx: Double
        let ry: Double
        let ecc: Double
        let pitchDeg: Double
        let rollDeg: Double
        let zCenter: Double
        let dashedRear: Bool
    }

    static func orbitPoint(_ spec: OrbitSpec, deg: Double) -> SIMD3<Double> {
        // Kepler's 1st Law: DualSense sits at the orbital focus shifted by -e * rx along the major axis.
        let a = deg * .pi / 180.0
        let lx = cos(a) * spec.rx - spec.ecc * spec.rx
        let ly = sin(a) * spec.ry * sqrt(1.0 - spec.ecc * spec.ecc)
        let pRad = spec.pitchDeg * .pi / 180.0
        let rRad = spec.rollDeg * .pi / 180.0
        let y1 = ly * cos(pRad)
        let z1 = ly * sin(pRad)
        let x2 = lx * cos(rRad) - y1 * sin(rRad)
        let y2 = lx * sin(rRad) + y1 * cos(rRad)
        return SIMD3<Double>(x2, y2 - 4.0, z1 + spec.zCenter)
    }

    static func drawCelestialAstrolabe(
        ctx: inout GraphicsContext,
        stageFrame: CGRect,
        camera: StageCamera3D,
        gearAccent: Color?,
        frontPass: Bool
    ) {
        let stageW = Double(stageFrame.width)
        let slate = Color(red: 0.322, green: 0.376, blue: 0.467)  // #526077
        let midSlate = Color(red: 0.392, green: 0.455, blue: 0.545)
        let mist = Color(red: 0.796, green: 0.835, blue: 0.882)   // #CBD5E1
        let accent = gearAccent ?? SpatialTheme.cobalt

        func project(_ v: SIMD3<Double>) -> CGPoint {
            camera.project(CGFloat(v.x), CGFloat(v.y), CGFloat(v.z))
        }

        // Primary orbit plunges behind upper-left shoulders (z <= 0) and sweeps physically
        // OVER the lower-right DualSense grip (z > 0) for unmistakable 3D wrap-around depth.
        let primary = OrbitSpec(rx: stageW * 0.74, ry: stageW * 0.50, ecc: 0.22, pitchDeg: 60.0, rollDeg: -22.0, zCenter: -6.0, dashedRear: false)
        // Secondary counter-orbit stays slightly deeper behind the upper/lower silhouette without crossing center controls.
        let secondary = OrbitSpec(rx: stageW * 0.66, ry: stageW * 0.43, ecc: 0.16, pitchDeg: -58.0, rollDeg: 25.0, zCenter: -34.0, dashedRear: true)

        let orbitsToDraw: [(OrbitSpec, Bool)] = frontPass
            ? [(primary, true)]
            : [(secondary, false), (primary, true)]

        for (spec, isPrimary) in orbitsToDraw {
            let stepDeg = 2.5
            var deg = 0.0
            var segIndex = 0
            while deg < 360.0 {
                let p0 = orbitPoint(spec, deg: deg)
                let p1 = orbitPoint(spec, deg: deg + stepDeg)
                let midZ = (p0.z + p1.z) * 0.5
                let belongsToPass: Bool
                if !isPrimary {
                    belongsToPass = !frontPass
                } else {
                    belongsToPass = frontPass ? (midZ > 0.0) : (midZ <= 0.0)
                }

                if belongsToPass {
                    let depthT = min(max((midZ + 150.0) / 270.0, 0.0), 1.0)
                    let skipDash = spec.dashedRear && midZ < 6.0 && (segIndex % 3 == 2)
                    if !skipDash {
                        let a = project(p0)
                        let b = project(p1)
                        var seg = Path()
                        seg.segment(a, b)
                        let baseWeight: CGFloat = isPrimary ? 0.72 : 0.58
                        let weight = baseWeight + CGFloat(depthT) * (isPrimary ? 0.50 : 0.32)
                        if frontPass {
                            // Smoothly ramp the white air casing as z rises above 0 so the z=0 seam is unbroken
                            // while the foreground overpass across the lower-right grip reads crisp and dimensional.
                            let frontRamp = min(max(midZ / 26.0, 0.0), 1.0)
                            if frontRamp > 0.05 {
                                ctx.stroke(seg, with: .color(Color.white.opacity(0.76 * frontRamp)),
                                           style: StrokeStyle(lineWidth: weight + 2.6, lineCap: .round))
                            }
                            let inkAlpha = 0.48 + 0.34 * depthT
                            ctx.stroke(seg, with: .color(slate.opacity(inkAlpha)),
                                       style: StrokeStyle(lineWidth: weight, lineCap: .round))
                        } else {
                            let color: Color = isPrimary
                                ? midSlate.opacity(0.26 + 0.36 * depthT)
                                : mist.opacity(0.36 + 0.30 * depthT)
                            ctx.stroke(seg, with: .color(color), style: StrokeStyle(lineWidth: weight, lineCap: .round))
                        }
                    }
                }
                deg += stepDeg
                segIndex += 1
            }
        }

        if frontPass {
            // Kepler's 2nd Law: equal-time Mean Anomaly chronometer ticks (E - e sin E = M) near periapsis (z > 0).
            var ticks = Path()
            for (idx, mDeg) in stride(from: 14.0, through: 46.0, by: 4.0).enumerated() {
                let mRad = mDeg * .pi / 180.0
                var eRad = mRad
                for _ in 0..<3 {
                    eRad -= (eRad - primary.ecc * sin(eRad) - mRad) / (1.0 - primary.ecc * cos(eRad))
                }
                let p = orbitPoint(primary, deg: eRad * 180.0 / .pi)
                guard p.z > 0 else { continue }
                let radial = SIMD3<Double>(p.x, p.y, 0)
                let out = radial / max(1.0, hypot(radial.x, radial.y))
                let len = idx.isMultiple(of: 4) ? 7.5 : 4.0
                ticks.segment(project(p - out * 1.5), project(p + out * len))
            }
            ctx.stroke(ticks, with: .color(slate.opacity(0.52)), style: StrokeStyle(lineWidth: 0.85, lineCap: .round))

            let ascPos = orbitPoint(primary, deg: 36.0)
            let ascP = project(ascPos)
            ctx.fill(Path(ellipseIn: CGRect(x: ascP.x - 6.2, y: ascP.y - 6.2, width: 12.4, height: 12.4)), with: .color(.white))
            ctx.stroke(Path(ellipseIn: CGRect(x: ascP.x - 5.2, y: ascP.y - 5.2, width: 10.4, height: 10.4)),
                       with: .color(accent.opacity(0.80)), lineWidth: 1.1)
            ctx.fill(Path(ellipseIn: CGRect(x: ascP.x - 2.0, y: ascP.y - 2.0, width: 4.0, height: 4.0)),
                     with: .color(accent.opacity(0.92)))

            // Lower-left front declination micro-cross (+)
            let crossPos = orbitPoint(primary, deg: 150.0)
            if crossPos.z > 0 {
                let cp = project(crossPos)
                var cross = Path()
                cross.segment(CGPoint(x: cp.x - 3.6, y: cp.y), CGPoint(x: cp.x + 3.6, y: cp.y))
                cross.segment(CGPoint(x: cp.x, y: cp.y - 3.6), CGPoint(x: cp.x, y: cp.y + 3.6))
                ctx.stroke(cross, with: .color(accent.opacity(0.72)), style: StrokeStyle(lineWidth: 0.95, lineCap: .round))
            }
        } else {
            // Whisper-faint dashed line of nodes passing through the (0, 0, 0) orbital focus.
            let nodeRad = primary.rollDeg * .pi / 180.0
            let nodeDir = SIMD3<Double>(cos(nodeRad), sin(nodeRad), 0)
            let focusShift = SIMD3<Double>(0, -4.0, primary.zCenter)
            var lineOfNodes = Path()
            lineOfNodes.segment(
                project(-nodeDir * (stageW * 0.80) + focusShift),
                project(nodeDir * (stageW * 0.80) + focusShift)
            )
            ctx.stroke(
                lineOfNodes,
                with: .color(mist.opacity(0.40)),
                style: StrokeStyle(lineWidth: 0.68, lineCap: .round, dash: [3, 5])
            )

            // Back-pass secondary apsis node, micro-cross, and quiet deep star dots.
            let leftNode = orbitPoint(secondary, deg: 204.0)
            let leftP = project(leftNode)
            var pointer = Path()
            pointer.segment(leftP, project(leftNode * 1.055))
            ctx.stroke(pointer, with: .color(midSlate.opacity(0.46)), style: StrokeStyle(lineWidth: 0.85, lineCap: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: leftP.x - 4.0, y: leftP.y - 4.0, width: 8.0, height: 8.0)), with: .color(.white))
            ctx.stroke(Path(ellipseIn: CGRect(x: leftP.x - 3.4, y: leftP.y - 3.4, width: 6.8, height: 6.8)),
                       with: .color(midSlate.opacity(0.68)), lineWidth: 0.95)

            let rightCross = project(orbitPoint(secondary, deg: 332.0))
            var cross = Path()
            cross.segment(CGPoint(x: rightCross.x - 3.5, y: rightCross.y), CGPoint(x: rightCross.x + 3.5, y: rightCross.y))
            cross.segment(CGPoint(x: rightCross.x, y: rightCross.y - 3.5), CGPoint(x: rightCross.x, y: rightCross.y + 3.5))
            ctx.stroke(cross, with: .color(midSlate.opacity(0.46)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))

            for (spec, deg) in [(primary, 248.0), (primary, 308.0), (secondary, 98.0)] {
                let p = project(orbitPoint(spec, deg: deg))
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3.0, height: 3.0)),
                         with: .color(mist.opacity(0.75)))
            }
        }
    }

    /// Optical Rim-Light rendered directly inside `DualSenseStageView`'s canonical `[0, width] × [0, height]`
    /// coordinate space BEFORE `.stageProjection(...)`, so it stays 0.00px welded to the DualSense contour
    /// across every tilt angle, spring frame, window safe-area style, and Retina scale.
    static func drawLocalPrismControllerRimLight(
        ctx: inout GraphicsContext,
        size: CGSize,
        parallax: CGPoint
    ) {
        let sx = Double(size.width) / 923.0
        let sy = Double(size.height) / 633.0
        let shift = Double(parallax.x) * 0.12
        let champagne = Color(red: 0.992, green: 0.761, blue: 0.345) // #FDC258
        let cyan = Color(red: 0.220, green: 0.741, blue: 0.973)      // #38BDF8
        let indigo = Color(red: 0.506, green: 0.549, blue: 0.973)    // #818CF8
        let violet = Color(red: 0.655, green: 0.545, blue: 0.980)    // #A78BFA

        func localPoint(_ edge: SketchContour.Vector, side: Double) -> CGPoint {
            CGPoint(x: (461.5 + side * edge.x) * sx, y: (316.5 + edge.y) * sy)
        }

        func edgePath(_ contour: SketchContour, _ range: ClosedRange<Double>, side: Double) -> (Path, CGPoint, CGPoint) {
            let span = contour[range]
            var p = Path()
            let p0 = localPoint(span[span.startIndex].edgePoint, side: side)
            let p1 = localPoint(span[span.index(before: span.endIndex)].edgePoint, side: side)
            p.move(to: p0)
            for s in span.dropFirst() {
                p.addLine(to: localPoint(s.edgePoint, side: side))
            }
            return (p, p0, p1)
        }

        func strokeRim(_ path: Path, gradient: Gradient, start: CGPoint, end: CGPoint, gain: Double) {
            // 3-layer optical bloom: wide soft scatter -> medium chromatic sheen -> crisp specular rim edge.
            var glowCtx = ctx
            glowCtx.addFilter(.blur(radius: 4.5))
            glowCtx.opacity = 0.72 * gain
            glowCtx.stroke(path, with: .linearGradient(gradient, startPoint: start, endPoint: end),
                           style: StrokeStyle(lineWidth: 6.2, lineCap: .round, lineJoin: .round))
            var midCtx = ctx
            midCtx.addFilter(.blur(radius: 1.4))
            midCtx.opacity = 0.68 * gain
            midCtx.stroke(path, with: .linearGradient(gradient, startPoint: start, endPoint: end),
                          style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            ctx.opacity = 0.88 * gain
            ctx.stroke(path, with: .linearGradient(gradient, startPoint: start, endPoint: end),
                       style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            ctx.opacity = 1.0
        }

        // 1. Key Prismatic Rim-Light along left shoulder, upper-left wing, and left-to-center touchpad crown (facing Prism A).
        let (leftWingPath, lw0, lw1) = edgePath(.wing, 0.0...2.45, side: -1)
        let (leftShoulderPath, ls0, ls1) = edgePath(.shoulder, 0.0...2.0, side: -1)
        let (leftCrownPath, lc0, lc1) = edgePath(.crown, 0.0...1.0, side: -1)

        let sMid = min(max(0.45 + shift, 0.25), 0.68)
        let keyWingGrad = Gradient(stops: [
            .init(color: cyan.opacity(0.62), location: 0.0),
            .init(color: indigo.opacity(0.46), location: sMid),
            .init(color: violet.opacity(0.30), location: 0.78),
            .init(color: .clear, location: 1.0),
        ])
        let keyShoulderGrad = Gradient(stops: [
            .init(color: champagne.opacity(0.56), location: 0.0),
            .init(color: cyan.opacity(0.68), location: 0.55),
            .init(color: indigo.opacity(0.48), location: 1.0),
        ])
        let keyCrownGrad = Gradient(stops: [
            .init(color: .clear, location: 0.0),
            .init(color: champagne.opacity(0.44), location: 0.52),
            .init(color: cyan.opacity(0.52), location: 1.0),
        ])
        strokeRim(leftShoulderPath, gradient: keyShoulderGrad, start: ls0, end: ls1, gain: 0.92)
        strokeRim(leftWingPath, gradient: keyWingGrad, start: lw0, end: lw1, gain: 0.88)
        strokeRim(leftCrownPath, gradient: keyCrownGrad, start: lc0, end: lc1, gain: 0.80)

        // 2. Secondary Mirror-Bounce Rim-Light along lower-right outer grip (facing Relay Mirror B).
        let (rightGripPath, rg0, rg1) = edgePath(.wing, 1.55...4.65, side: 1)
        let bounceGrad = Gradient(stops: [
            .init(color: .clear, location: 0.0),
            .init(color: cyan.opacity(0.44), location: 0.34),
            .init(color: indigo.opacity(0.52), location: 0.64),
            .init(color: violet.opacity(0.30), location: 0.88),
            .init(color: .clear, location: 1.0),
        ])
        strokeRim(rightGripPath, gradient: bounceGrad, start: rg0, end: rg1, gain: 0.85)
    }
}

/// Zero-hit-test foreground pass rendered immediately ABOVE `DualSenseStageView` for presets
/// that physically pass in front of the DualSense body (`星轨天球` z > 0 orbit overpass).
struct StageForegroundView: View {
    let theme: ResolvedStageTheme
    let telemetry: LiveTelemetrySnapshot
    let parallaxOffset: CGPoint
    let enableParallax: Bool
    let stageFrame: CGRect

    private var effectiveParallax: CGPoint {
        enableParallax ? parallaxOffset : .zero
    }

    private var gearAccent: Color? {
        guard theme.tintWithActiveGear else { return nil }
        switch telemetry.activeModifierLayer {
        case .chord: return SpatialTheme.amber
        case .fastChord: return SpatialTheme.violet
        case .primary, nil: return nil
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            switch theme.preset {
            case .celestialAstrolabe:
                StageCanvas(
                    camera: StageCamera3D(parallax: parallaxOffset, enabled: enableParallax),
                    stage: stageFrame
                ) { ctx, _, camera in
                    StageSkinPasses.drawCelestialAstrolabe(
                        ctx: &ctx,
                        stageFrame: stageFrame,
                        camera: camera,
                        gearAccent: gearAccent,
                        frontPass: true
                    )
                }
                .animation(StageCamera3D.spring, value: effectiveParallax)

            default:
                EmptyView()
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Unified 3D Perspective Stage Backdrop & Construct Ripple Reveal

/// Renders the gallery-safe canvas gradient, built-in minimalist presets
/// (`白室水波` / `浮游线迹` / `测距游标` / `落日余晖` / `磁力流场` / `星轨天球` / `等高风洞` / `折光棱镜`),
/// or user/Agent W3C `.svg` skin layers strictly beneath the opaque `#FFFFFF` DualSense sculpture
/// with zero hit-testing interference.
struct StageBackdropView: View {
    let theme: ResolvedStageTheme
    let telemetry: LiveTelemetrySnapshot
    let parallaxOffset: CGPoint
    let enableParallax: Bool
    let stageFrame: CGRect
    let ripples: [StageRipple]
    var fixedRippleTime: TimeInterval? = nil

    private var activeModifierLayer: BindingLayer? {
        telemetry.activeModifierLayer
    }

    private var effectiveParallax: CGPoint {
        enableParallax ? parallaxOffset : .zero
    }

    private var gearAccent: Color? {
        guard theme.tintWithActiveGear else { return nil }
        switch activeModifierLayer {
        case .chord: return SpatialTheme.amber
        case .fastChord: return SpatialTheme.violet
        case .primary, nil: return nil
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // Keep the paper spotless white throughout a ripple, including its first and last frames.
            if theme.preset == .constructRipple {
                Color.white
                    .ignoresSafeArea()
            } else {
                RadialGradient(
                    colors: [theme.canvasCenter.swiftUIColor, theme.canvasEdge.swiftUIColor],
                    center: .center,
                    startRadius: 120,
                    endRadius: 680
                )
                .ignoresSafeArea()
            }

            // StageCanvas aligns via content.safeAreaInsets.top directly in the content frame.
            if let preset = theme.preset {
                builtInLayer(for: preset)
            } else {
                customSVGLayers
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func builtInLayer(for preset: StageThemePreset) -> some View {
        switch preset {
        case .constructRipple:
            if let fixedTime = fixedRippleTime, !ripples.isEmpty {
                constructRippleCanvas(now: fixedTime)
            } else if !ripples.isEmpty {
                // Zero idle CPU/GPU: TimelineView mounts strictly while at least one wave is in flight.
                TimelineView(.animation) { timeline in
                    constructRippleCanvas(now: timeline.date.timeIntervalSinceReferenceDate)
                }
            }

        case .floatingSketch:
            stageCanvas(drawFloatingSketch)

        case .vernier:
            stageCanvas(drawVernier)

        case .sunsetHorizon:
            stageCanvas(drawSunset)

        case .magneticField:
            stageCanvas(drawMagneticField)

        case .celestialAstrolabe:
            stageCanvas(drawCelestialAstrolabe)

        case .aeroContours:
            stageCanvas(drawAeroContours)

        case .causticPrism:
            stageCanvas(drawCausticPrism)

        case .lissajousHarmonic:
            stageCanvas(drawLissajousHarmonic)

        case .ballisticReticle:
            stageCanvas(drawBallisticReticle)

        case .spiritHorizon:
            stageCanvas(drawSpiritHorizon)

        case .arcaneAstrolabe:
            stageCanvas(drawArcaneAstrolabe)

        case .trilaneManifold:
            stageCanvas(drawTrilaneManifold)

        case .hexFrontier:
            stageCanvas(drawHexFrontier)

        case .wildernessIsolines:
            stageCanvas(drawWildernessIsolines)
        }
    }

    private func stageCanvas(_ draw: @escaping (inout GraphicsContext, CGSize, StageCamera3D) -> Void) -> some View {
        StageCanvas(
            camera: StageCamera3D(parallax: parallaxOffset, enabled: enableParallax),
            stage: stageFrame,
            draw: draw
        )
        .animation(StageCamera3D.spring, value: effectiveParallax)
    }

    // MARK: - Preset 2: 白室水波 (Wide-Band Construct Architectural HUD Revealed Inside Passing Wave)

    private func constructRippleCanvas(now: TimeInterval) -> some View {
        stageCanvas { ctx, size, camera in
            // Generous ~376pt feathered radial reveal window so multiple rings, ticks,
            // and telemetry callouts materialize legibly together inside each passing wave.
            let bandHalfWidth: CGFloat = 188.0

            struct ActiveWave {
                let center: CGPoint
                let crestR: CGFloat
                let env: Double
                let accent: Color
            }

            var waves: [ActiveWave] = []
            for ripple in ripples {
                let progress = (now - ripple.startTime) / max(0.2, ripple.duration)
                guard progress > 0, progress < 1 else { continue }
                let x = ripple.origin.x * size.width
                let y = ripple.origin.y * size.height
                let center = CGPoint(x: x - stageFrame.midX, y: y - stageFrame.midY)
                let reach = hypot(max(x, size.width - x), max(y, size.height - y))
                let travel = progress * (2.0 - progress)
                let accent: Color = switch ripple.tintLayer ?? activeModifierLayer {
                case .chord: SpatialTheme.amber
                case .fastChord: SpatialTheme.violet
                case .primary, nil: SpatialTheme.cobalt
                }
                waves.append(ActiveWave(
                    center: center,
                    crestR: CGFloat(travel) * (reach + bandHalfWidth),
                    env: sin(.pi * travel),
                    accent: accent
                ))
            }
            guard let dominant = waves.last else { return }

            // 2D cylindrical wave energy decay (A ∝ 1/√r) with leading optical edge & dispersive trailing wakes.
            for w in waves {
                let cylindrical = 1.0 / sqrt(1.0 + Double(w.crestR) / 140.0)
                let crestRect = CGRect(
                    x: w.center.x - w.crestR, y: w.center.y - w.crestR,
                    width: w.crestR * 2, height: w.crestR * 2
                )
                ctx.stroke(
                    Path(ellipseIn: crestRect),
                    with: .color(w.accent.opacity(0.22 * w.env * cylindrical)),
                    lineWidth: 0.9
                )

                let echoInset: CGFloat = 24.0
                if w.crestR > echoInset {
                    ctx.stroke(
                        Path(ellipseIn: crestRect.insetBy(dx: echoInset, dy: echoInset)),
                        with: .color(Color(red: 0.392, green: 0.455, blue: 0.545).opacity(0.11 * w.env * cylindrical)),
                        lineWidth: 0.7
                    )
                }

                let echoInset2: CGFloat = 52.0
                if w.crestR > echoInset2 {
                    ctx.stroke(
                        Path(ellipseIn: crestRect.insetBy(dx: echoInset2, dy: echoInset2)),
                        with: .color(Color(red: 0.392, green: 0.455, blue: 0.545).opacity(0.055 * w.env * cylindrical)),
                        lineWidth: 0.55
                    )
                }
            }

            // Reveal the Construct architectural Cyber-HUD strictly inside the moving wave band.
            ctx.drawLayer { layerCtx in
                drawConstructBlueprint(
                    ctx: &layerCtx,
                    size: size,
                    camera: camera,
                    accent: dominant.accent
                )

                layerCtx.blendMode = .destinationIn
                layerCtx.drawLayer { maskCtx in
                    // Broadened 9-stop cosine bell gives a fuller clear reveal zone while keeping
                    // both inner and outer wave edges feather-soft into spotless pure white.
                    let profile = Gradient(colors: [0.0, 0.20, 0.62, 0.92, 1.0, 0.92, 0.62, 0.20, 0.0].map {
                        Color.white.opacity($0)
                    })
                    maskCtx.blendMode = .normal
                    for w in waves {
                        let halfWidth = min(bandHalfWidth, w.crestR)
                        let outerR = w.crestR + halfWidth
                        let rect = CGRect(x: w.center.x - outerR, y: w.center.y - outerR, width: outerR * 2, height: outerR * 2)
                        maskCtx.opacity = 0.98 * w.env
                        maskCtx.fill(
                            Path(ellipseIn: rect),
                            with: .radialGradient(profile, center: w.center, startRadius: w.crestR - halfWidth, endRadius: outerR)
                        )
                    }
                }
            }
        }
    }

    private func drawConstructBlueprint(
        ctx: inout GraphicsContext,
        size: CGSize,
        camera: StageCamera3D,
        accent: Color
    ) {
        let slate = Color(red: 0.392, green: 0.455, blue: 0.545)
        let upper: CGFloat = -48
        let deep: CGFloat = -115
        let width = stageFrame.width
        let inner = width * 0.55
        let radius = width * 0.66
        let outer = width * 0.82

        // Ten cells to the dial radius puts the ends of the 6-8-10 drops exactly on lattice crosses.
        let step = radius / 10
        let columns = Int(ceil(size.width * 0.8 / step)) + 2
        let rows = Int(ceil(size.height * 0.8 / step)) + 2
        var lattice = Path()
        for i in -columns...columns {
            for j in -rows...rows {
                let x = CGFloat(i) * step
                let y = CGFloat(j) * step
                lattice.segment(camera.project(x - 3, y, deep), camera.project(x + 3, y, deep))
                lattice.segment(camera.project(x, y - 3, deep), camera.project(x, y + 3, deep))
            }
        }
        ctx.stroke(lattice, with: .color(slate.opacity(0.24)), style: StrokeStyle(lineWidth: 0.7, lineCap: .round))

        var drops = Path()
        for i in [-8, -6, 6, 8] {
            let x = CGFloat(i) * step
            let y = CGFloat(14 - abs(i)) * step
            for sy in [-y, y] {
                drops.segment(camera.project(x, sy, deep), camera.project(x, sy, upper))
            }
        }
        ctx.stroke(drops, with: .color(slate.opacity(0.37)), lineWidth: 0.8)

        let octant = inner * .pi / 4
        let pitch = octant / (octant / 9).rounded()
        ctx.stroke(
            camera.arc(inner, from: 0, to: 360, z: upper),
            with: .color(slate.opacity(0.32)),
            style: StrokeStyle(lineWidth: 0.8, lineCap: .round, dash: [4, pitch - 4], dashPhase: (pitch + 4) / 2)
        )
        ctx.stroke(camera.arc(outer, from: 0, to: 360, z: upper), with: .color(slate.opacity(0.24)), lineWidth: 0.75)
        for base: CGFloat in [0, 90, 180, 270] {
            let quadrant = camera.arc(radius, from: base + 12, to: base + 78, z: upper)
            ctx.stroke(quadrant, with: .color(accent.opacity(0.44)), style: StrokeStyle(lineWidth: 0.95, lineCap: .round))
        }

        var fineTicks = Path()
        var majorTicks = Path()
        for degree in stride(from: 0, to: 360, by: 5) {
            let angle = CGFloat(degree)
            if degree.isMultiple(of: 30) {
                majorTicks.segment(camera.polar(radius - 2, angle, upper), camera.polar(radius + 9.5, angle, upper))
            } else {
                fineTicks.segment(camera.polar(radius, angle, upper), camera.polar(radius + 4.2, angle, upper))
            }
        }
        ctx.stroke(fineTicks, with: .color(slate.opacity(0.30)), style: StrokeStyle(lineWidth: 0.7, lineCap: .round))
        ctx.stroke(majorTicks, with: .color(accent.opacity(0.50)), style: StrokeStyle(lineWidth: 1, lineCap: .round))

        var datums = Path()
        let halfW = size.width * 0.5
        let halfH = size.height * 0.5
        for y in [-0.005 * stageFrame.height, -0.428 * stageFrame.height] {
            datums.segment(camera.project(-halfW, y, upper), camera.project(halfW, y, upper))
        }
        datums.segment(camera.project(0, -halfH, upper), camera.project(0, halfH, upper))
        for angle: CGFloat in [45, 135, 225, 315] {
            datums.segment(camera.polar(radius + 4.2, angle, upper), camera.polar(outer, angle, upper))
        }
        ctx.stroke(datums, with: .color(slate.opacity(0.28)), style: StrokeStyle(lineWidth: 0.75, lineCap: .round))

        // Keep text screen-readable while its anchors ride the upper dial.
        let labelFont = Font.system(size: 8.5, weight: .medium, design: .monospaced)
        let labels: [(String, CGPoint, Color)] = [
            ("CONSTRUCT // 120HZ", camera.project(-width * 0.24, -width * 0.53, upper), accent.opacity(0.58)),
            ("HID 054C:0CE6", camera.project(width * 0.24, -width * 0.53, upper), slate.opacity(0.54)),
            ("AZ 270°", camera.project(-radius - 28, -10, upper), slate.opacity(0.52)),
            ("AZ 090°", camera.project(radius + 28, -10, upper), slate.opacity(0.52)),
            ("SCALE 1:1", camera.project(radius * 0.56, radius * 0.69, upper), slate.opacity(0.48)),
        ]
        let canvas = CGRect(x: -stageFrame.midX, y: -stageFrame.midY, width: size.width, height: size.height)
        for (text, point, color) in labels {
            let label = ctx.resolve(Text(text).font(labelFont).foregroundStyle(color))
            let extent = label.measure(in: size)
            let bounds = CGRect(x: point.x - extent.width / 2, y: point.y - extent.height / 2,
                                width: extent.width, height: extent.height)
            guard canvas.contains(bounds) else { continue }
            ctx.fill(Path(bounds.insetBy(dx: -4, dy: -1)), with: .color(.white))
            ctx.draw(label, at: point, anchor: .center)
        }
    }

    // MARK: - 浮游线迹

    private func drawFloatingSketch(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        // Finite, airy minimalist primitives positioned & tangent-aligned along the INVISIBLE
        // DualSense contour envelope across 3 Z-strata (Near / Mid / Far), with true 3D tilt,
        // atmospheric depth contrast, and subtle z=0 levitation shadow whispers (zero drawn contour shells).
        let nearInk = Color(red: 0.322, green: 0.376, blue: 0.467).opacity(0.68)  // #526077
        let midInk = Color(red: 0.557, green: 0.616, blue: 0.690).opacity(0.60)   // #8E9DB0
        let farInk = Color(red: 0.796, green: 0.835, blue: 0.882).opacity(0.62)   // #CBD5E1
        let shadowInk = Color(red: 0.322, green: 0.376, blue: 0.467).opacity(0.065)
        let accent = (gearAccent ?? SpatialTheme.cobalt).opacity(0.72)
        let scale = Double(stageFrame.width) / 923.0

        struct Anchor3D {
            let pos: SIMD3<Double>
            let tan: SIMD3<Double>
            let nrm: SIMD3<Double>
        }

        func anchor(_ contour: SketchContour, _ t: Double, side: Double, push: Double = 0, z: Double) -> Anchor3D {
            let s = contour[t]
            let p = s.point + push * s.normal
            let pos = SIMD3<Double>(side * p.x * scale, p.y * scale, z)
            let tan = SIMD3<Double>(side * s.tangent.x, s.tangent.y, 0)
            let nrm = SIMD3<Double>(side * s.normal.x, s.normal.y, 0)
            return Anchor3D(pos: pos, tan: tan, nrm: nrm)
        }

        func project(_ v: SIMD3<Double>) -> CGPoint {
            camera.project(CGFloat(v.x), CGFloat(v.y), CGFloat(v.z))
        }

        func draw3DSegment(
            _ a: SIMD3<Double>,
            _ b: SIMD3<Double>,
            color: Color,
            width: CGFloat,
            shadow: Bool = false
        ) {
            if shadow {
                var sh = Path()
                sh.segment(
                    project(SIMD3<Double>(a.x + 1.8, a.y + 4.4, a.z - 16.0)),
                    project(SIMD3<Double>(b.x + 1.8, b.y + 4.4, b.z - 16.0))
                )
                ctx.stroke(sh, with: .color(shadowInk), style: StrokeStyle(lineWidth: width + 1.2, lineCap: .round))
            }
            var line = Path()
            line.segment(project(a), project(b))
            ctx.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }

        /// Draws a closed 2D loop placed onto a 3D plane tilted around its tangent by `tiltZDeg`
        /// so circles foreshorten into crisp 3D perspective ellipses and micro-shapes float in true Z depth.
        func draw3DLoop(
            at a: Anchor3D,
            tiltZDeg: Double,
            points: [(Double, Double)],
            color: Color,
            width: CGFloat,
            shadow: Bool = false
        ) {
            let rad = tiltZDeg * .pi / 180.0
            let u = a.tan
            let v = a.nrm * cos(rad) + SIMD3<Double>(0, 0, sin(rad))
            let pts3D = points.map { a.pos + u * $0.0 + v * $0.1 }

            if shadow {
                var sh = Path()
                for (idx, p) in pts3D.enumerated() {
                    let sp = project(SIMD3<Double>(p.x + 1.8, p.y + 4.4, p.z - 16.0))
                    if idx == 0 { sh.move(to: sp) } else { sh.addLine(to: sp) }
                }
                sh.closeSubpath()
                ctx.stroke(sh, with: .color(shadowInk), style: StrokeStyle(lineWidth: width + 1.2, lineCap: .round, lineJoin: .round))
            }

            var path = Path()
            for (idx, p) in pts3D.enumerated() {
                let sp = project(p)
                if idx == 0 { path.move(to: sp) } else { path.addLine(to: sp) }
            }
            path.closeSubpath()
            ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }

        func draw3DDot(_ pos: SIMD3<Double>, baseRadius: CGFloat, color: Color, shadow: Bool = false) {
            let zScale = StageCamera3D.focalLength / max(180.0, StageCamera3D.focalLength - CGFloat(pos.z))
            let r = baseRadius * zScale
            if shadow {
                let sp = project(SIMD3<Double>(pos.x + 1.8, pos.y + 4.4, pos.z - 16.0))
                ctx.fill(Path(ellipseIn: CGRect(x: sp.x - r * 1.1, y: sp.y - r * 1.1, width: r * 2.2, height: r * 2.2)),
                         with: .color(shadowInk))
            }
            let p = project(pos)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(color))
        }

        func draw3DPlus(at a: Anchor3D, arm: Double, tiltZDeg: Double, color: Color, width: CGFloat) {
            let rad = tiltZDeg * .pi / 180.0
            let u = a.tan
            let v = a.nrm * cos(rad) + SIMD3<Double>(0, 0, sin(rad))
            draw3DSegment(a.pos - u * arm, a.pos + u * arm, color: color, width: width)
            draw3DSegment(a.pos - v * arm, a.pos + v * arm, color: color, width: width)
        }

        func drawZNeedle(
            _ contour: SketchContour,
            _ t: Double,
            side: Double,
            push: Double,
            zBack: Double,
            zFront: Double,
            nearColor: Color,
            dotAccent: Bool
        ) {
            let back = anchor(contour, t, side: side, push: push, z: zBack).pos
            let front = anchor(contour, t, side: side, push: push, z: zFront).pos
            let pBack = project(back)
            let pFront = project(front)
            let grad = Gradient(colors: [farInk.opacity(0.45), nearColor])
            var needle = Path()
            needle.segment(pBack, pFront)
            ctx.stroke(needle, with: .linearGradient(grad, startPoint: pBack, endPoint: pFront),
                       style: StrokeStyle(lineWidth: zFront > 40 ? 1.05 : 0.85, lineCap: .round))
            if dotAccent {
                draw3DDot(front, baseRadius: 1.65, color: accent, shadow: zFront >= 55)
            }
        }

        // MARK: 1. Far Recessed Stratum (z ∈ [-132, -82], subtle mist-slate wrapping behind DualSense)

        // Far upper-left whisper orbital fragment (tucks/peeks behind shoulder on tilt)
        do {
            var arc = Path()
            let span = SketchContour.wing[0.65...1.25]
            for (idx, s) in span.enumerated() {
                let p = s.point - 22.0 * s.normal
                let pt = project(SIMD3<Double>(-p.x * scale, p.y * scale, -112))
                if idx == 0 { arc.move(to: pt) } else { arc.addLine(to: pt) }
            }
            ctx.stroke(arc, with: .color(farInk), style: StrokeStyle(lineWidth: 0.78, lineCap: .round))
        }

        // Far upper-right subtle contour tangent glide
        let farRight = anchor(.wing, 0.78, side: 1, push: -24, z: -118)
        draw3DSegment(farRight.pos - farRight.tan * 13, farRight.pos + farRight.tan * 13, color: farInk, width: 0.75)

        // Far recessed Z-depth needles (upper-right crown & lower-left inner arch)
        drawZNeedle(.crown, 0.82, side: 1, push: -16, zBack: -132, zFront: -54, nearColor: midInk.opacity(0.70), dotAccent: false)
        drawZNeedle(.arch, 1.05, side: -1, push: 14, zBack: -128, zFront: -48, nearColor: midInk.opacity(0.65), dotAccent: false)

        // Far recessed top-crown floating bar & quiet pin-dots
        let farCrown = anchor(.crown, 0.22, side: -1, push: -12, z: -116)
        draw3DSegment(farCrown.pos - farCrown.tan * 11, farCrown.pos + farCrown.tan * 11, color: farInk, width: 0.75)
        draw3DDot(anchor(.crown, 0.54, side: 1, push: -14, z: -102).pos, baseRadius: 1.35, color: farInk)
        draw3DDot(anchor(.wing, 3.35, side: -1, push: -18, z: -124).pos, baseRadius: 1.35, color: farInk)
        draw3DDot(anchor(.wing, 3.92, side: 1, push: -22, z: -120).pos, baseRadius: 1.35, color: farInk)

        // MARK: 2. Mid-Orbit Stratum (z ∈ [-24, +38], balanced slate flow)

        // Mid-left 3D-tilted equilateral micro-triangle following invisible wing contour
        let triA = anchor(.wing, 1.62, side: -1, push: -8, z: 32)
        let triR = 6.0
        let triPts = (0..<3).map { i -> (Double, Double) in
            let ang = -Double.pi / 2.0 + Double(i) * (2.0 * .pi / 3.0)
            return (cos(ang) * triR, sin(ang) * triR)
        }
        draw3DLoop(at: triA, tiltZDeg: 40, points: triPts, color: midInk, width: 1.0)

        // Mid-left upper-shoulder micro-plus (+) in cobalt/gear signal accent
        draw3DPlus(at: anchor(.shoulder, 1.12, side: -1, push: -12, z: 18), arm: 3.8, tiltZDeg: 32, color: accent, width: 1.0)

        // Mid-right grip-tangent single line + quiet micro-plus
        let midRight = anchor(.wing, 2.48, side: 1, push: -14, z: 28)
        draw3DSegment(midRight.pos - midRight.tan * 15, midRight.pos + midRight.tan * 15, color: midInk, width: 0.95)
        draw3DPlus(at: anchor(.wing, 3.02, side: 1, push: -2, z: 14), arm: 3.4, tiltZDeg: -34, color: midInk, width: 0.9)

        // Mid-right lower heel 3D-tilted hollow diamond
        let diaA = anchor(.wing, 4.22, side: 1, push: -14, z: -22)
        let d = 4.6
        draw3DLoop(at: diaA, tiltZDeg: 46, points: [(0, -d), (d, 0), (0, d), (-d, 0)], color: midInk, width: 0.95)

        // Lower-center asymmetric floating bar + detached dot below inner arch
        let lowArch = anchor(.arch, 2.48, side: -1, push: 24, z: 38)
        draw3DSegment(lowArch.pos - lowArch.tan * 12, lowArch.pos + lowArch.tan * 12, color: midInk, width: 0.95)
        draw3DDot(lowArch.pos + lowArch.tan * 19, baseRadius: 1.5, color: midInk)

        // MARK: 3. Near Foreground Stratum (z ∈ [+68, +98], crisp ink, levitation shadow whispers & Z-needles)

        // Near-left sweeping contour-tangent line + detached trailing dash
        let nearLeft = anchor(.wing, 2.25, side: -1, push: 8, z: 90)
        draw3DSegment(nearLeft.pos - nearLeft.tan * 14, nearLeft.pos + nearLeft.tan * 16,
                      color: nearInk, width: 1.15, shadow: true)
        draw3DSegment(nearLeft.pos + nearLeft.tan * 22, nearLeft.pos + nearLeft.tan * 28,
                      color: nearInk.opacity(0.85), width: 1.10, shadow: true)

        // Near-left lower heel 3D-tilted hollow micro-capsule
        let capA = anchor(.wing, 4.18, side: -1, push: 4, z: 78)
        let capPts: [(Double, Double)] = {
            var pts: [(Double, Double)] = []
            let halfLen = 4.2, r = 2.3
            for i in 0...8 {
                let a = -Double.pi / 2.0 + Double(i) * .pi / 8.0
                pts.append((halfLen + cos(a) * r, sin(a) * r))
            }
            for i in 0...8 {
                let a = Double.pi / 2.0 + Double(i) * .pi / 8.0
                pts.append((-halfLen + cos(a) * r, sin(a) * r))
            }
            return pts
        }()
        draw3DLoop(at: capA, tiltZDeg: 36, points: capPts, color: nearInk, width: 1.10, shadow: true)

        // Near-right upper-wing 3D-tilted hollow circle (signal accent, visibly foreshortened ring!)
        let circA = anchor(.wing, 1.44, side: 1, push: 10, z: 96)
        let circPts = (0..<24).map { i -> (Double, Double) in
            let a = Double(i) * (2.0 * .pi / 24.0)
            return (cos(a) * 5.4, sin(a) * 5.4)
        }
        draw3DLoop(at: circA, tiltZDeg: -42, points: circPts, color: accent, width: 1.20, shadow: true)

        // Near-right upper-shoulder twin staggered parallel hairlines
        let nearShoulder = anchor(.shoulder, 1.28, side: 1, push: 12, z: 82)
        draw3DSegment(nearShoulder.pos - nearShoulder.tan * 13, nearShoulder.pos + nearShoulder.tan * 13,
                      color: nearInk, width: 1.10, shadow: true)
        let twinOffset = nearShoulder.pos + nearShoulder.nrm * 6.0 + nearShoulder.tan * 4.0
        draw3DSegment(twinOffset - nearShoulder.tan * 6, twinOffset + nearShoulder.tan * 8,
                      color: midInk, width: 0.95)

        // Foreground crisp 3D Z-perspective needles with cobalt/gear accent terminal dots
        drawZNeedle(.wing, 0.70, side: -1, push: 6, zBack: 6, zFront: 92, nearColor: nearInk, dotAccent: true)
        drawZNeedle(.wing, 3.55, side: 1, push: 4, zBack: -12, zFront: 78, nearColor: nearInk, dotAccent: true)

        // Two crisp foreground floating pin-dots
        draw3DDot(anchor(.shoulder, 0.72, side: -1, push: 16, z: 86).pos, baseRadius: 1.6, color: nearInk, shadow: true)
        draw3DDot(anchor(.wing, 1.98, side: 1, push: 18, z: 74).pos, baseRadius: 1.45, color: midInk, shadow: true)
    }

    // MARK: - 测距游标 (Leica Bright-Line Viewfinder Corners + Single-Arc 4/5 Nonius Coincidence Scale)

    private func drawVernier(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        let ink = gearAccent ?? Color(red: 0.392, green: 0.455, blue: 0.545)
        let signal = gearAccent ?? SpatialTheme.cobalt
        let zBack: CGFloat = -18
        let zFront: CGFloat = 28
        let zFrame: CGFloat = 54
        let f = StageCamera3D.focalLength

        // Perspective-compensated 3D radii keep a crisp 10.5pt optical air gap at rest with zero crossover at 9.2° tilt.
        let rOuterScreen = stageFrame.width * 0.596
        let rInnerScreen = rOuterScreen - 10.5
        let rBack = rOuterScreen * ((f - zBack) / f)
        let rFront = rInnerScreen * ((f - zFront) / f)

        // 4/5 Nonius: 7 rear main ticks at Δθ = 5.0° (-15°...+15°), 5 sliding front vernier ticks at Δθ_v = 4.0° (1.0° resolution).
        let deltaDeg = min(max(camera.parallaxOffset.x * 7.5, -7.5), 7.5)
        let baseStep = (deltaDeg / 5.0).rounded()
        let frac = deltaDeg - 5.0 * baseStep
        let coincidingK = min(max(Int((frac / 1.0).rounded()), -2), 2)
        let coincidingM = Int(baseStep) + coincidingK

        var mainTicks = Path()
        var vernierTicks = Path()
        var focusTicks = Path()

        for axis: CGFloat in [0, 180] {
            let mainArc = camera.arc(rBack, from: axis - 16.5, to: axis + 16.5, z: zBack)
            ctx.stroke(mainArc, with: .color(ink.opacity(0.32)), style: StrokeStyle(lineWidth: 0.78, lineCap: .round))

            let shuttleArc = camera.arc(rFront, from: axis + deltaDeg - 9.2, to: axis + deltaDeg + 9.2, z: zFront)
            ctx.stroke(shuttleArc, with: .color(ink.opacity(0.56)), style: StrokeStyle(lineWidth: 0.95, lineCap: .round))

            for m in -3...3 {
                let angle = axis + CGFloat(m) * 5.0
                let len: CGFloat = (m == 0 || abs(m) == 3) ? 7.8 : 4.6
                let a = camera.polar(rBack, angle, zBack)
                let b = camera.polar(rBack + len, angle, zBack)
                if m == coincidingM {
                    focusTicks.segment(a, b)
                } else {
                    mainTicks.segment(a, b)
                }
            }

            for k in -2...2 {
                let vAngle = axis + deltaDeg + CGFloat(k) * 4.0
                if k == 0 {
                    focusTicks.segment(camera.polar(rFront, vAngle, zFront), camera.polar(rFront - 7.2, vAngle, zFront))
                    let dotCenter = camera.polar(rFront - 10.0, vAngle, zFront)
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: dotCenter.x - 1.5, y: dotCenter.y - 1.5, width: 3.0, height: 3.0)),
                        with: .color(signal.opacity(0.88))
                    )
                } else if k == coincidingK {
                    focusTicks.segment(camera.polar(rFront, vAngle, zFront), camera.polar(rFront - 6.2, vAngle, zFront))
                } else {
                    vernierTicks.segment(camera.polar(rFront, vAngle, zFront), camera.polar(rFront - 4.0, vAngle, zFront))
                }
            }
        }

        ctx.stroke(mainTicks, with: .color(ink.opacity(0.46)), style: StrokeStyle(lineWidth: 0.82, lineCap: .round))
        ctx.stroke(vernierTicks, with: .color(ink.opacity(0.48)), style: StrokeStyle(lineWidth: 0.82, lineCap: .round))
        ctx.stroke(focusTicks, with: .color(signal.opacity(0.90)), style: StrokeStyle(lineWidth: 1.15, lineCap: .round))

        // Four Leica bright-line rounded L viewfinder framing corners floating gently in foreground Z.
        let scaleFrame = (f - zFrame) / f
        let dx = stageFrame.width * 0.585 * scaleFrame
        let dy = stageFrame.height * 0.485 * scaleFrame
        let arm: CGFloat = 13.5 * scaleFrame
        let chamfer: CGFloat = 2.6 * scaleFrame
        var corners = Path()
        for sx: CGFloat in [-1, 1] {
            for sy: CGFloat in [-1, 1] {
                let cx = sx * dx
                let cy = sy * dy
                corners.move(to: camera.project(cx - sx * arm, cy, zFrame))
                corners.addLine(to: camera.project(cx - sx * chamfer, cy, zFrame))
                corners.addQuadCurve(
                    to: camera.project(cx, cy - sy * chamfer, zFrame),
                    control: camera.project(cx, cy, zFrame)
                )
                corners.addLine(to: camera.project(cx, cy - sy * arm, zFrame))
            }
        }
        ctx.stroke(corners, with: .color(ink.opacity(0.52)), style: StrokeStyle(lineWidth: 0.95, lineCap: .round, lineJoin: .round))
    }

    // MARK: - 落日余晖 (Atmospheric Refraction Inferior Mirage + Horizon Floor)

    private func drawSunset(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        let radius = stageFrame.width * 0.52
        let centerY = -stageFrame.height * 0.255
        let sunZ: CGFloat = -225
        let sunGradient = Gradient(stops: [
            .init(color: Color(red: 1, green: 0.755, blue: 0.42).opacity(0.54), location: 0),
            .init(color: Color(red: 0.961, green: 0.494, blue: 0.678).opacity(0.39), location: 0.56),
            .init(color: Color(red: 0.761, green: 0.549, blue: 0.976).opacity(0.30), location: 1),
        ])

        // Clip in the disc's own plane. Both the limb and every slice share the same perspective.
        var disc = Path()
        disc.move(to: camera.project(radius, centerY, sunZ))
        for degree in stride(from: 2, through: 360, by: 2) {
            let angle = CGFloat(degree) * .pi / 180
            disc.addLine(to: camera.project(radius * cos(angle), centerY + radius * sin(angle), sunZ))
        }
        disc.closeSubpath()

        func sunPoint(_ x: CGFloat, _ fraction: CGFloat) -> CGPoint {
            camera.project(x, centerY + (2 * fraction - 1) * radius, sunZ)
        }
        // Unbroken upper solar dome + 5 geometrically thinning inferior-mirage lower horizon bands.
        var bands = Path()
        let slices: [ClosedRange<CGFloat>] = [
            0.0...0.495,
            0.512...0.628,
            0.654...0.742,
            0.776...0.842,
            0.884...0.930,
            0.974...1.0,
        ]
        for slice in slices {
            bands.move(to: sunPoint(-radius, slice.lowerBound))
            bands.addLine(to: sunPoint(radius, slice.lowerBound))
            bands.addLine(to: sunPoint(radius, slice.upperBound))
            bands.addLine(to: sunPoint(-radius, slice.upperBound))
            bands.closeSubpath()
        }
        var sun = ctx
        sun.clip(to: disc)
        sun.fill(bands, with: .linearGradient(sunGradient, startPoint: sunPoint(0, 0), endPoint: sunPoint(0, 1)))

        // A constant-height floor reaching behind sunZ so the horizon grid meets cleanly beneath the sun.
        let floorY = stageFrame.height * 0.50
        let far: CGFloat = -235
        let near: CGFloat = 135
        let span = stageFrame.width * 0.87
        let tint = (gearAccent ?? Color(red: 0.65, green: 0.61, blue: 0.84)).opacity(0.45)
        for row in 0...5 {
            let t = CGFloat(row) / 5
            let z = far + t * (near - far)
            let a = camera.project(-span, floorY, z)
            let b = camera.project(span, floorY, z)
            let color = tint.opacity(1 - 0.62 * t)
            let fade = Gradient(colors: [.clear, color, color, color, .clear])
            var line = Path()
            line.segment(a, b)
            ctx.stroke(line, with: .linearGradient(fade, startPoint: a, endPoint: b), lineWidth: row == 0 ? 1 : 0.8)
        }
        for column in -7...7 {
            let x = CGFloat(column) * span / 8
            let a = camera.project(x, floorY, far)
            let b = camera.project(x, floorY, near)
            let fade = Gradient(colors: [tint, tint.opacity(0.65), .clear])
            var ray = Path()
            ray.segment(a, b)
            ctx.stroke(ray, with: .linearGradient(fade, startPoint: a, endPoint: b), lineWidth: 0.8)
        }
    }

    // MARK: - Preset 5: 磁力流场 (Exact 3D Tilted Maxwell Geomagnetic Dipole: r = L * sin²θ)

    private func drawMagneticField(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        let stageW = Double(stageFrame.width)
        let stageH = Double(stageFrame.height)
        let accent = gearAccent ?? SpatialTheme.cobalt
        let nearInk = Color(red: 0.322, green: 0.376, blue: 0.467) // #526077
        let midInk = Color(red: 0.557, green: 0.616, blue: 0.690)  // #8E9DB0
        let farInk = Color(red: 0.796, green: 0.835, blue: 0.882)  // #CBD5E1

        let lMag = hypot(Double(telemetry.leftStick.x), Double(telemetry.leftStick.y))
        let rMag = hypot(Double(telemetry.rightStick.x), Double(telemetry.rightStick.y))
        let energy = min(1.0, max(lMag, rMag) + 0.5 * max(telemetry.l2Value, telemetry.r2Value))

        func normalize3(_ v: SIMD3<Double>) -> SIMD3<Double> {
            let len = max(1e-9, hypot(hypot(v.x, v.y), v.z))
            return v / len
        }

        func cross3(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3<Double>(
                a.y * b.z - a.z * b.y,
                a.z * b.x - a.x * b.z,
                a.x * b.y - a.y * b.x
            )
        }

        // Exact 3D Maxwell dipole basis tilted ~13.5° (modulated gently by live thumbsticks & triggers).
        let tiltDeg = 13.5 + Double(telemetry.leftStick.x - telemetry.rightStick.x) * 7.0
        let tiltRad = tiltDeg * Double.pi / 180.0
        let pitchZ = Double(telemetry.leftStick.y + telemetry.rightStick.y) * 0.12
        let nAxis = normalize3(SIMD3<Double>(sin(tiltRad), -cos(tiltRad), pitchZ))
        let e1 = normalize3(SIMD3<Double>(cos(tiltRad), sin(tiltRad), 0.0))
        let e2 = normalize3(cross3(nAxis, e1))

        // Closed-form 3D dipole curve r(θ, φ) = L * sin²θ, gently stretched in X (1.16×) to embrace the 1.46:1 silhouette.
        func dipolePoint(L: Double, theta: Double, phiDeg: Double) -> SIMD3<Double> {
            let phi = phiDeg * Double.pi / 180.0
            let st = sin(theta)
            let ct = cos(theta)
            let r = L * st * st
            let eq = r * st
            let ax = r * ct
            var p = nAxis * ax + e1 * (eq * cos(phi)) + e2 * (eq * sin(phi))
            p.x *= 1.16
            p.y -= 4.0
            return p
        }

        func project(_ v: SIMD3<Double>) -> CGPoint {
            camera.project(CGFloat(v.x), CGFloat(v.y), CGFloat(v.z))
        }

        // Subtle tilted geomagnetic dipole axis datum emerging faintly above the crown and below the arch.
        for sgn in [-1.0, 1.0] {
            var p0 = nAxis * (sgn * stageH * 0.42)
            var p1 = nAxis * (sgn * stageH * 0.80)
            p0.x *= 1.16; p0.y -= 4.0
            p1.x *= 1.16; p1.y -= 4.0
            let a = project(p0)
            let b = project(p1)
            var axisPath = Path()
            axisPath.segment(a, b)
            ctx.stroke(
                axisPath,
                with: .linearGradient(Gradient(colors: [farInk.opacity(0.44), .clear]), startPoint: a, endPoint: b),
                style: StrokeStyle(lineWidth: 0.7, lineCap: .round, dash: [3, 4])
            )
        }

        struct DipoleShell {
            let L: Double
            let phiDeg: Double
            let tier: Int
            let needleThetas: [Double]
        }

        // 6 closed 3D meridian dipole lobes emerging directly from behind the opaque #FFFFFF DualSense
        // across intersecting 3D meridian angles (front / mid / deep) + 2 wide outer polar whispers.
        let shells: [DipoleShell] = [
            // Right 3D meridian lobes
            DipoleShell(L: stageW * 0.66, phiDeg:   38.0, tier: 2, needleThetas: [1.18, 1.88]),
            DipoleShell(L: stageW * 0.78, phiDeg:   -8.0, tier: 1, needleThetas: [1.54]),
            DipoleShell(L: stageW * 0.88, phiDeg:  -46.0, tier: 0, needleThetas: [1.36]),
            // Left 3D meridian lobes
            DipoleShell(L: stageW * 0.66, phiDeg:  142.0, tier: 2, needleThetas: [1.26, 1.96]),
            DipoleShell(L: stageW * 0.78, phiDeg:  188.0, tier: 1, needleThetas: [1.60]),
            DipoleShell(L: stageW * 0.88, phiDeg:  226.0, tier: 0, needleThetas: [1.42]),
            // Outer open polar dipole lines softly fading before window margins
            DipoleShell(L: stageW * 1.28, phiDeg:   22.0, tier: 0, needleThetas: [0.64, 2.50]),
            DipoleShell(L: stageW * 1.28, phiDeg:  158.0, tier: 0, needleThetas: [0.64, 2.50]),
        ]

        let steps = 96
        for sh in shells {
            let pts: [SIMD3<Double>] = (1..<steps).map { i in
                let theta = Double(i) / Double(steps) * Double.pi
                return dipolePoint(L: sh.L, theta: theta, phiDeg: sh.phiDeg)
            }
            for i in 1..<pts.count {
                let a = pts[i - 1]
                let b = pts[i]
                let mid = (a + b) * 0.5
                let env = 1.0 - hypot(mid.x / (stageW * 1.02), mid.y / (stageH * 0.90))
                guard env > 0 else { continue }
                let fade = min(1.0, env / 0.22)
                var seg = Path()
                seg.segment(project(a), project(b))
                let strokeColor: Color = sh.tier == 2
                    ? midInk.opacity(0.46 * fade)
                    : (sh.tier == 1 ? midInk.opacity(0.32 * fade) : farInk.opacity(0.42 * fade))
                let lineWidth: CGFloat = sh.tier == 2 ? 0.92 : (sh.tier == 1 ? 0.78 : 0.66)
                ctx.stroke(seg, with: .color(strokeColor), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            }

            // Sparse, restrained two-tone 3D tangent compass needles pointing strictly North -> South (+θ).
            for th in sh.needleThetas {
                let p = dipolePoint(L: sh.L, theta: th, phiDeg: sh.phiDeg)
                let env = 1.0 - hypot(p.x / (stageW * 1.00), p.y / (stageH * 0.88))
                guard env > 0.08 else { continue }
                let pA = dipolePoint(L: sh.L, theta: th - 0.03, phiDeg: sh.phiDeg)
                let pB = dipolePoint(L: sh.L, theta: th + 0.03, phiDeg: sh.phiDeg)
                let dir = normalize3(pB - pA)
                let hl = sh.tier == 2 ? 9.4 : (sh.tier == 1 ? 7.8 : 6.2)
                let tail = p - dir * hl
                let mid = p - dir * (hl * 0.06)
                let tip = p + dir * hl

                let pt0 = project(tail)
                let ptM = project(mid)
                let pt1 = project(tip)
                var southHalf = Path()
                southHalf.segment(pt0, ptM)
                var northHalf = Path()
                northHalf.segment(ptM, pt1)

                let lw: CGFloat = sh.tier == 2 ? 1.35 : (sh.tier == 1 ? 1.10 : 0.90)
                let northColor: Color = sh.tier == 2
                    ? accent.opacity(0.84 + 0.14 * energy)
                    : (sh.tier == 1 ? accent.opacity(0.58 + 0.20 * energy) : nearInk.opacity(0.52))
                ctx.stroke(southHalf, with: .color(nearInk.opacity(sh.tier == 0 ? 0.36 : 0.55)),
                           style: StrokeStyle(lineWidth: lw * 0.85, lineCap: .round))
                ctx.stroke(northHalf, with: .color(northColor),
                           style: StrokeStyle(lineWidth: lw, lineCap: .round))
            }
        }
    }

    // MARK: - Preset 6: 星轨天球 (Back Pass z <= 0; Front z > 0 Overpass Lives in StageForegroundView)

    private func drawCelestialAstrolabe(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        StageSkinPasses.drawCelestialAstrolabe(
            ctx: &ctx,
            stageFrame: stageFrame,
            camera: camera,
            gearAccent: gearAccent,
            frontPass: false
        )
    }

    // MARK: - Preset 7: 等高风洞 (3D Stepped Laminar Wind-Tunnel Streamlines & Restrained Wind Chevrons)

    private func drawAeroContours(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        let stageW = Double(stageFrame.width)
        let stageH = Double(stageFrame.height)
        let scale = stageW / 923.0
        let slate = Color(red: 0.392, green: 0.455, blue: 0.545)  // #64748B
        let mist = Color(red: 0.557, green: 0.616, blue: 0.690)   // #8E9DB0
        let pale = Color(red: 0.796, green: 0.835, blue: 0.882)   // #CBD5E1
        let accent = gearAccent ?? SpatialTheme.cobalt
        let boostActive = (activeModifierLayer == .chord || activeModifierLayer == .fastChord)
            || max(telemetry.l2Value, telemetry.r2Value) > 0.15

        // Four nested laminar streamlines per side stepping progressively deeper along Z.
        let lanes: [(push: Double, z: CGFloat, weight: CGFloat, ink: Color, xPinch: Double)] = [
            (108.0, -112, 0.70, pale.opacity(0.65), 0.76),
            ( 68.0,  -48, 0.82, mist.opacity(0.55), 0.82),
            ( 36.0,   10, 0.94, mist.opacity(0.76), 0.88),
            ( 10.0,   58, 1.08, slate.opacity(0.64), 0.94),
        ]

        func sampleAeroPoints(side: Double, push: Double, xPinch: Double) -> [SIMD2<Double>] {
            // 2D incompressible continuity (Δn ∝ 1/v): streamtubes compress over the widest high-velocity
            // wing throat and diffuse gently upstream/downstream.
            let t0 = push * 1.16
            let t1 = push * 0.92
            let t2 = push * 0.74
            let t3 = push * 0.68
            let t4 = push * 0.78
            let t5 = push * 0.96
            let t6 = push * 1.18
            let anchors: [SIMD2<Double>] = [
                SIMD2<Double>((SketchContour.shoulder[0.55].point.x + t0 * 0.75) * xPinch, -stageH * 0.82 / scale),
                SketchContour.shoulder[1.15].point + t1 * SketchContour.shoulder[1.15].normal,
                SketchContour.wing[0.75].point + t2 * SketchContour.wing[0.75].normal,
                SketchContour.wing[1.85].point + t3 * SketchContour.wing[1.85].normal,
                SketchContour.wing[3.05].point + t4 * SketchContour.wing[3.05].normal,
                SketchContour.wing[4.25].point + t5 * SketchContour.wing[4.25].normal,
                SIMD2<Double>((SketchContour.wing[4.65].point.x + t6 * 0.55) * xPinch, stageH * 0.84 / scale),
            ]
            var result: [SIMD2<Double>] = []
            let segSteps = 14
            for i in 0..<(anchors.count - 1) {
                let p0 = anchors[max(0, i - 1)]
                let p1 = anchors[i]
                let p2 = anchors[i + 1]
                let p3 = anchors[min(anchors.count - 1, i + 2)]
                for s in (i == 0 ? 0 : 1)...segSteps {
                    let t = Double(s) / Double(segSteps)
                    let t2 = t * t
                    let t3 = t2 * t
                    let pt = 0.5 * (
                        (2.0 * p1)
                        + (-p0 + p2) * t
                        + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
                        + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
                    )
                    result.append(SIMD2<Double>(side * pt.x * scale, pt.y * scale))
                }
            }
            return result
        }

        // Sleek aerodynamic wind-direction chevron pointing strictly downstream along the streamline tangent.
        func drawFlowChevron(
            pts: [SIMD2<Double>],
            frac: Double,
            z: CGFloat,
            wingLen: Double,
            color: Color,
            lineWidth: CGFloat
        ) {
            let idx = min(max(2, Int(Double(pts.count - 3) * frac)), pts.count - 3)
            let tip = pts[idx]
            let d = pts[idx + 2] - pts[idx - 2]
            let len = max(1e-4, hypot(d.x, d.y))
            let fwd = d / len
            let perp = SIMD2<Double>(-fwd.y, fwd.x)
            let back = wingLen * 0.88
            let spread = wingLen * 0.46
            let wL = tip - fwd * back + perp * spread
            let wR = tip - fwd * back - perp * spread

            let pTip = camera.project(CGFloat(tip.x), CGFloat(tip.y), z)
            let pL = camera.project(CGFloat(wL.x), CGFloat(wL.y), z)
            let pR = camera.project(CGFloat(wR.x), CGFloat(wR.y), z)

            var chevron = Path()
            chevron.move(to: pL)
            chevron.addLine(to: pTip)
            chevron.addLine(to: pR)
            ctx.stroke(chevron, with: .color(color), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }

        for side: Double in [-1.0, 1.0] {
            for (laneIdx, lane) in lanes.enumerated() {
                let pts = sampleAeroPoints(side: side, push: lane.push, xPinch: lane.xPinch)
                guard let first = pts.first, let last = pts.last else { continue }
                var path = Path()
                let pStart = camera.project(CGFloat(first.x), CGFloat(first.y), lane.z)
                let pEnd = camera.project(CGFloat(last.x), CGFloat(last.y), lane.z)
                path.move(to: pStart)
                for pt in pts.dropFirst() {
                    path.addLine(to: camera.project(CGFloat(pt.x), CGFloat(pt.y), lane.z))
                }

                let fade = Gradient(stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: lane.ink, location: 0.18),
                    .init(color: lane.ink, location: 0.82),
                    .init(color: .clear, location: 1.0),
                ])
                ctx.stroke(
                    path,
                    with: .linearGradient(fade, startPoint: pStart, endPoint: pEnd),
                    style: StrokeStyle(lineWidth: lane.weight, lineCap: .round, lineJoin: .round)
                )

                // Restrained staggered wind-direction chevrons (only 3 per side = 6 total across the entire stage).
                if laneIdx == 3 {
                    let lo = Int(Double(pts.count) * 0.24)
                    let hi = Int(Double(pts.count) * 0.56)
                    var slip = Path()
                    let s0 = camera.project(CGFloat(pts[lo].x), CGFloat(pts[lo].y), lane.z)
                    let s1 = camera.project(CGFloat(pts[hi].x), CGFloat(pts[hi].y), lane.z)
                    slip.move(to: s0)
                    for pt in pts[(lo + 1)...hi] {
                        slip.addLine(to: camera.project(CGFloat(pt.x), CGFloat(pt.y), lane.z))
                    }
                    let slipAlpha = boostActive ? 0.72 : 0.42
                    let slipGrad = Gradient(stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: accent.opacity(slipAlpha), location: 0.45),
                        .init(color: .clear, location: 1.0),
                    ])
                    ctx.stroke(
                        slip,
                        with: .linearGradient(slipGrad, startPoint: s0, endPoint: s1),
                        style: StrokeStyle(lineWidth: boostActive ? 1.55 : 1.25, lineCap: .round)
                    )
                    drawFlowChevron(
                        pts: pts, frac: 0.43, z: lane.z, wingLen: 7.4,
                        color: accent.opacity(boostActive ? 0.88 : 0.68), lineWidth: 1.25
                    )
                } else if laneIdx == 2 {
                    drawFlowChevron(pts: pts, frac: 0.68, z: lane.z, wingLen: 6.2, color: slate.opacity(0.62), lineWidth: 1.0)
                } else if laneIdx == 1 {
                    drawFlowChevron(pts: pts, frac: 0.25, z: lane.z, wingLen: 5.4, color: mist.opacity(0.65), lineWidth: 0.85)
                }
            }
        }
    }

    // MARK: - Preset 8: 折光棱镜 (Snell's-Law Optical Relay: Upward Incident Beam -> Outer Prism A -> Internal & External Cauchy Dispersion -> Relay Mirror B)

    private func drawCausticPrism(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        let stageW = Double(stageFrame.width)
        let stageH = Double(stageFrame.height)
        let glassInk = Color(red: 0.557, green: 0.616, blue: 0.690) // #8E9DB0
        let paleEdge = Color(red: 0.796, green: 0.835, blue: 0.882) // #CBD5E1
        let steer = Double(effectiveParallax.x) * 0.045

        // Cauchy dispersion order: longer wavelength (champagne) bends least; shorter wavelength (violet) bends most.
        let champagne = Color(red: 0.992, green: 0.761, blue: 0.345) // #FDC258
        let cyan = Color(red: 0.220, green: 0.741, blue: 0.973)      // #38BDF8
        let indigo = Color(red: 0.506, green: 0.549, blue: 0.973)    // #818CF8
        let violet = Color(red: 0.655, green: 0.545, blue: 0.980)    // #A78BFA

        func pt(_ nx: Double, _ ny: Double, _ z: Double) -> CGPoint {
            camera.project(CGFloat(nx * stageW), CGFloat(ny * stageH), CGFloat(z))
        }

        // 1. Sculpted 3D Optical Prism A suspended cleanly in upper-left open negative space (zero controller occlusion).
        let pApex   = pt(-0.68, -0.56,  58)
        let pFrontL = pt(-0.78, -0.24,  66)
        let pFrontR = pt(-0.55, -0.30,  48)
        let pDepthT = pt(-0.63, -0.60,  20)
        let pDepthR = pt(-0.50, -0.34,  12)

        // Snell's Law entry (54% up left facet) and base-deflected exit band on right facet.
        let entryPt = CGPoint(x: pFrontL.x * 0.46 + pApex.x * 0.54, y: pFrontL.y * 0.46 + pApex.y * 0.54)
        let exitTop = CGPoint(x: pApex.x * 0.58 + pFrontR.x * 0.42, y: pApex.y * 0.58 + pFrontR.y * 0.42)
        let exitBot = CGPoint(x: pApex.x * 0.30 + pFrontR.x * 0.70, y: pApex.y * 0.30 + pFrontR.y * 0.70)

        // 2. Relay Mirror B suspended cleanly in lower-right open negative space, tilted along the reflection angle bisector.
        let mTopF = pt(0.71, 0.08,  14)
        let mBotF = pt(0.60, 0.44,  10)
        let mBotB = pt(0.65, 0.46, -20)
        let mTopB = pt(0.76, 0.10, -16)
        let mirrorHitTop = CGPoint(x: mTopF.x * 0.74 + mBotF.x * 0.26, y: mTopF.y * 0.74 + mBotF.y * 0.26)
        let mirrorHitBot = CGPoint(x: mTopF.x * 0.24 + mBotF.x * 0.76, y: mTopF.y * 0.24 + mBotF.y * 0.76)

        // A. Collimated Incident Light Shaft entering UPWARD-RIGHT from lower-left onto Prism A's left facet.
        let srcTop = pt(-1.08, -0.32 + steer * 0.35, 72)
        let srcBot = pt(-1.08, -0.27 + steer * 0.35, 72)
        var inBeam = Path()
        inBeam.move(to: srcTop); inBeam.addLine(to: CGPoint(x: entryPt.x, y: entryPt.y - 2.2))
        inBeam.addLine(to: CGPoint(x: entryPt.x, y: entryPt.y + 2.2)); inBeam.addLine(to: srcBot)
        inBeam.closeSubpath()
        let inGrad = Gradient(stops: [
            .init(color: .clear, location: 0.0),
            .init(color: Color(red: 0.84, green: 0.91, blue: 0.99).opacity(0.30), location: 0.55),
            .init(color: Color(red: 0.70, green: 0.84, blue: 1.00).opacity(0.48), location: 1.0),
        ])
        ctx.fill(inBeam, with: .linearGradient(inGrad, startPoint: srcTop, endPoint: entryPt))
        var inCore = Path()
        inCore.segment(CGPoint(x: (srcTop.x + srcBot.x) * 0.5, y: (srcTop.y + srcBot.y) * 0.5), entryPt)
        ctx.stroke(
            inCore,
            with: .linearGradient(
                Gradient(colors: [.clear, cyan.opacity(0.52), Color.white.opacity(0.95)]),
                startPoint: srcTop,
                endPoint: entryPt
            ),
            style: StrokeStyle(lineWidth: 1.15, lineCap: .round)
        )

        // B. External Dispersed Spectral Fan refracting further downward from Prism A toward DualSense & Relay Mirror B.
        let fanTargets: [(CGPoint, CGPoint, Color, Double)] = [
            // Longest wavelength (champagne): bends least -> grazes DualSense shoulder & touchpad crown
            (exitTop, pt(0.24, -0.44 + steer, -22), champagne, 0.12),
            // Sky-cyan: bathes left shoulder & upper wing
            (CGPoint(x: exitTop.x * 0.66 + exitBot.x * 0.34, y: exitTop.y * 0.66 + exitBot.y * 0.34),
             pt(0.74, -0.02 + steer, -30), cyan, 0.11),
            // Indigo: bends down onto Relay Mirror B
            (CGPoint(x: exitTop.x * 0.34 + exitBot.x * 0.66, y: exitTop.y * 0.34 + exitBot.y * 0.66),
             mirrorHitTop, indigo, 0.11),
            // Shortest wavelength (violet): bends most -> hits lower face of Relay Mirror B
            (exitBot, mirrorHitBot, violet, 0.10),
        ]

        ctx.drawLayer { beamCtx in
            beamCtx.addFilter(.blur(radius: 10))
            for i in 0..<(fanTargets.count - 1) {
                let a = fanTargets[i]
                let b = fanTargets[i + 1]
                var wedge = Path()
                wedge.move(to: a.0); wedge.addLine(to: a.1); wedge.addLine(to: b.1); wedge.addLine(to: b.0)
                wedge.closeSubpath()
                let midEnd = CGPoint(x: (a.1.x + b.1.x) * 0.5, y: (a.1.y + b.1.y) * 0.5)
                let grad = Gradient(stops: [
                    .init(color: a.2.opacity(a.3 * 1.35), location: 0.0),
                    .init(color: b.2.opacity(b.3), location: 0.55),
                    .init(color: .clear, location: 1.0),
                ])
                beamCtx.fill(wedge, with: .linearGradient(grad, startPoint: a.0, endPoint: midEnd))
            }

            // Secondary bounce light cone from Relay Mirror B grazing back onto the DualSense's lower-right grip.
            let bounceTargetTop = pt(0.24, 0.06 - steer * 0.6, 0)
            let bounceTargetBot = pt(0.18, 0.56 - steer * 0.6, 0)
            var bounceWedge = Path()
            bounceWedge.move(to: mirrorHitTop)
            bounceWedge.addLine(to: bounceTargetTop)
            bounceWedge.addLine(to: bounceTargetBot)
            bounceWedge.addLine(to: mirrorHitBot)
            bounceWedge.closeSubpath()
            let bGrad = Gradient(stops: [
                .init(color: cyan.opacity(0.14), location: 0.0),
                .init(color: violet.opacity(0.09), location: 0.55),
                .init(color: .clear, location: 1.0),
            ])
            beamCtx.fill(bounceWedge, with: .linearGradient(bGrad, startPoint: mirrorHitTop, endPoint: bounceTargetBot))
        }

        // Crisp whisper dispersion boundary filaments (giving optical precision to the soft shaft).
        for (start, end, color, _) in [fanTargets[0], fanTargets[2], fanTargets[3]] {
            var ray = Path()
            ray.segment(start, end)
            ctx.stroke(
                ray,
                with: .linearGradient(
                    Gradient(stops: [.init(color: color.opacity(0.36), location: 0.0), .init(color: color.opacity(0.14), location: 0.7), .init(color: .clear, location: 1.0)]),
                    startPoint: start,
                    endPoint: end
                ),
                style: StrokeStyle(lineWidth: 0.75, lineCap: .round)
            )
        }

        // C. Draw 3D Prism A crystal facets + visible internal refracted dispersion wedge inside the glass.
        var prismSide = Path()
        prismSide.move(to: pApex); prismSide.addLine(to: pDepthT); prismSide.addLine(to: pDepthR); prismSide.addLine(to: pFrontR)
        prismSide.closeSubpath()
        ctx.fill(prismSide, with: .color(Color(red: 0.89, green: 0.94, blue: 0.99).opacity(0.45)))
        ctx.stroke(prismSide, with: .color(paleEdge.opacity(0.75)), style: StrokeStyle(lineWidth: 0.8, lineJoin: .round))

        var prismFront = Path()
        prismFront.move(to: pApex); prismFront.addLine(to: pFrontR); prismFront.addLine(to: pFrontL)
        prismFront.closeSubpath()
        let prismWash = Gradient(colors: [Color.white.opacity(0.70), Color(red: 0.91, green: 0.96, blue: 1.0).opacity(0.40)])
        ctx.fill(prismFront, with: .linearGradient(prismWash, startPoint: pApex, endPoint: pFrontL))

        // Translucent internal refracted wedge connecting entryPt seamlessly to [exitTop .. exitBot] inside the glass.
        var innerWedge = Path()
        innerWedge.move(to: entryPt); innerWedge.addLine(to: exitTop); innerWedge.addLine(to: exitBot)
        innerWedge.closeSubpath()
        let exitMid = CGPoint(x: (exitTop.x + exitBot.x) * 0.5, y: (exitTop.y + exitBot.y) * 0.5)
        ctx.fill(
            innerWedge,
            with: .linearGradient(
                Gradient(colors: [Color.white.opacity(0.75), cyan.opacity(0.28), indigo.opacity(0.24)]),
                startPoint: entryPt,
                endPoint: exitMid
            )
        )
        var innerTopRay = Path()
        innerTopRay.segment(entryPt, exitTop)
        var innerBotRay = Path()
        innerBotRay.segment(entryPt, exitBot)
        ctx.stroke(innerTopRay, with: .color(champagne.opacity(0.48)), style: StrokeStyle(lineWidth: 0.75, lineCap: .round))
        ctx.stroke(innerBotRay, with: .color(violet.opacity(0.44)), style: StrokeStyle(lineWidth: 0.75, lineCap: .round))

        ctx.stroke(prismFront, with: .color(glassInk.opacity(0.68)), style: StrokeStyle(lineWidth: 1.0, lineJoin: .round))

        // Prismatic spectrum highlight strictly along Prism A's exit dispersion segment [exitTop .. exitBot].
        var exitEdge = Path()
        exitEdge.segment(exitTop, exitBot)
        ctx.stroke(
            exitEdge,
            with: .linearGradient(Gradient(colors: [champagne.opacity(0.90), cyan.opacity(0.90), violet.opacity(0.85)]), startPoint: exitTop, endPoint: exitBot),
            style: StrokeStyle(lineWidth: 1.55, lineCap: .round)
        )

        // D. Draw 3D Relay Mirror B cleanly in the lower-right open space.
        var mirrorBody = Path()
        mirrorBody.move(to: mTopF); mirrorBody.addLine(to: mTopB); mirrorBody.addLine(to: mBotB); mirrorBody.addLine(to: mBotF)
        mirrorBody.closeSubpath()
        let mirrorGrad = Gradient(colors: [Color(red: 0.93, green: 0.96, blue: 1.0).opacity(0.65), Color(red: 0.88, green: 0.91, blue: 0.98).opacity(0.45)])
        ctx.fill(mirrorBody, with: .linearGradient(mirrorGrad, startPoint: mTopF, endPoint: mBotB))
        ctx.stroke(mirrorBody, with: .color(glassInk.opacity(0.58)), style: StrokeStyle(lineWidth: 0.9, lineJoin: .round))

        var mirrorFace = Path()
        mirrorFace.segment(mTopF, mBotF)
        ctx.stroke(
            mirrorFace,
            with: .linearGradient(Gradient(colors: [cyan.opacity(0.80), indigo.opacity(0.78), violet.opacity(0.70)]), startPoint: mTopF, endPoint: mBotF),
            style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
        )

        // Crisp 4-point optical glints at Prism A incidence and Relay Mirror B reflection point.
        for (glint, color) in [(entryPt, cyan.opacity(0.78)), (mirrorHitTop, indigo.opacity(0.72))] {
            var star = Path()
            star.segment(CGPoint(x: glint.x - 4.4, y: glint.y), CGPoint(x: glint.x + 4.4, y: glint.y))
            star.segment(CGPoint(x: glint.x, y: glint.y - 4.4), CGPoint(x: glint.x, y: glint.y + 4.4))
            ctx.stroke(star, with: .color(color), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: glint.x - 1.35, y: glint.y - 1.35, width: 2.7, height: 2.7)), with: .color(color))
        }
    }

    // MARK: - Preset 9: 谐振弦音 (Acoustic Standing-Wave Plucked Strings & Gaussian Overtone Resonance Comb)

    private func drawLissajousHarmonic(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        let stageW = Double(stageFrame.width)
        let stageH = Double(stageFrame.height)
        let slate = Color(red: 0.392, green: 0.455, blue: 0.545)
        let mist = Color(red: 0.796, green: 0.835, blue: 0.882)
        let accent = gearAccent ?? SpatialTheme.cobalt

        let energy = min(
            1.0,
            hypot(Double(telemetry.leftStick.x), Double(telemetry.leftStick.y))
                + 0.5 * max(telemetry.l2Value, telemetry.r2Value)
        )
        let yStr = -6.0
        let zStr = 18.0
        let xInner = stageW * 0.515
        let xOuter = stageW * 0.86
        let span = xOuter - xInner
        let nodeU = 0.58

        func standingAmp(_ u: Double) -> Double {
            if u <= nodeU {
                return (25.0 + 7.0 * energy) * sin(Double.pi * (u / nodeU)) * exp(-0.45 * u)
            } else {
                return -(15.0 + 5.0 * energy) * sin(Double.pi * ((u - nodeU) / (1.0 - nodeU))) * (1.0 - 0.15 * u)
            }
        }

        // Taut equilibrium strings, strobe standing-wave overtone spindles, bridge pins, and cobalt harmonic nodes
        let traceSteps = 44
        for side: Double in [-1.0, 1.0] {
            var baseLine = Path()
            baseLine.segment(
                camera.project(CGFloat(side * xInner), CGFloat(yStr), CGFloat(zStr)),
                camera.project(CGFloat(side * xOuter), CGFloat(yStr), CGFloat(zStr))
            )
            ctx.stroke(baseLine, with: .color(mist.opacity(0.58)), style: StrokeStyle(lineWidth: 0.72, lineCap: .round))

            // 3-belly 3rd-harmonic standing mode anchored on the exact same zStr bridge endpoints
            var overtone = Path()
            for i in 0...traceSteps {
                let u = Double(i) / Double(traceSteps)
                let x = side * (xInner + u * span)
                let y = yStr + (9.5 + 2.5 * energy) * sin(3.0 * Double.pi * u) * exp(-0.20 * u)
                let pt = camera.project(CGFloat(x), CGFloat(y), CGFloat(zStr))
                if i == 0 { overtone.move(to: pt) } else { overtone.addLine(to: pt) }
            }
            ctx.stroke(overtone, with: .color(mist.opacity(0.46)), style: StrokeStyle(lineWidth: 0.58, lineCap: .round))

            // 4 strobe standing-wave string traces converging cleanly onto the exact bridge pins at u=0 and u=1
            for scale in [-1.0, -0.52, 0.52, 1.0] {
                let isOuter = abs(scale) > 0.9
                var trace = Path()
                for i in 0...traceSteps {
                    let u = Double(i) / Double(traceSteps)
                    let x = side * (xInner + u * span)
                    let y = yStr + standingAmp(u) * scale
                    let zLayer = CGFloat(zStr + abs(standingAmp(u) * scale) * 0.30)
                    let pt = camera.project(CGFloat(x), CGFloat(y), zLayer)
                    if i == 0 { trace.move(to: pt) } else { trace.addLine(to: pt) }
                }
                ctx.stroke(
                    trace,
                    with: .color(isOuter ? slate.opacity(0.56) : mist.opacity(0.52)),
                    style: StrokeStyle(lineWidth: isOuter ? 0.90 : 0.65, lineCap: .round, lineJoin: .round)
                )
            }

            // Outer acoustic bridge pin
            let pin = camera.project(CGFloat(side * xOuter), CGFloat(yStr), CGFloat(zStr))
            ctx.fill(Path(ellipseIn: CGRect(x: pin.x - 3.6, y: pin.y - 3.6, width: 7.2, height: 7.2)), with: .color(.white))
            ctx.stroke(Path(ellipseIn: CGRect(x: pin.x - 3.2, y: pin.y - 3.2, width: 6.4, height: 6.4)),
                       with: .color(slate.opacity(0.64)), lineWidth: 0.9)
            ctx.fill(Path(ellipseIn: CGRect(x: pin.x - 1.1, y: pin.y - 1.1, width: 2.2, height: 2.2)),
                     with: .color(slate.opacity(0.72)))

            // Stationary harmonic wave node (pinch point)
            let nodePt = camera.project(CGFloat(side * (xInner + nodeU * span)), CGFloat(yStr), CGFloat(zStr))
            ctx.fill(Path(ellipseIn: CGRect(x: nodePt.x - 4.4, y: nodePt.y - 4.4, width: 8.8, height: 8.8)), with: .color(.white))
            ctx.stroke(Path(ellipseIn: CGRect(x: nodePt.x - 3.6, y: nodePt.y - 3.6, width: 7.2, height: 7.2)),
                       with: .color(accent.opacity(0.88)), lineWidth: 1.05)
            ctx.fill(Path(ellipseIn: CGRect(x: nodePt.x - 1.4, y: nodePt.y - 1.4, width: 2.8, height: 2.8)),
                     with: .color(accent.opacity(0.92)))
        }

        // Open central under-arch 9-bar Gaussian acoustic resonance frequency comb (smooth monotonic fade outward)
        let combY = stageH * 0.34
        let combZ: CGFloat = 24
        var combDatum = Path()
        combDatum.segment(camera.project(-46, CGFloat(combY), combZ), camera.project(46, CGFloat(combY), combZ))
        ctx.stroke(combDatum, with: .color(mist.opacity(0.42)), style: StrokeStyle(lineWidth: 0.65, lineCap: .round))

        for i in -4...4 {
            let x = CGFloat(Double(i) * 9.5)
            let falloff = exp(-Double(i * i) / 4.2)
            let halfH = CGFloat(3.0 + (17.5 + 3.5 * energy) * falloff)
            var bar = Path()
            bar.segment(camera.project(x, CGFloat(combY) - halfH, combZ), camera.project(x, CGFloat(combY) + halfH, combZ))
            let color: Color = i == 0 ? accent.opacity(0.88) : slate.opacity(0.22 + 0.42 * falloff)
            let lw: CGFloat = i == 0 ? 1.15 : CGFloat(0.72 + 0.24 * falloff)
            ctx.stroke(bar, with: .color(color), style: StrokeStyle(lineWidth: lw, lineCap: .round))
        }
    }

    // MARK: - Preset 10: 毫厘弹道 (FFP Optical Mil-Dot Reticle & Parabolic Ballistic Drop y = ½gt²)

    private func drawBallisticReticle(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        let stageW = stageFrame.width
        let stageH = stageFrame.height
        let slate = Color(red: 0.392, green: 0.455, blue: 0.545)
        let mist = Color(red: 0.796, green: 0.835, blue: 0.882)
        let accent = gearAccent ?? SpatialTheme.cobalt

        let breath = min(1.0, max(telemetry.l2Value, (activeModifierLayer == .chord || activeModifierLayer == .fastChord) ? 1.0 : 0.0))
        let pinch = CGFloat(breath) * 4.5
        let zWire: CGFloat = 24
        let zDrop: CGFloat = 28
        let yAxis: CGFloat = -10

        // Two faint objective field-stop arcs in recessed Z
        let stopR = stageW * 0.77
        for (startDeg, endDeg): (CGFloat, CGFloat) in [(212, 238), (32, 58)] {
            ctx.stroke(
                camera.arc(stopR, from: startDeg, to: endDeg, z: -32),
                with: .color(mist.opacity(0.44)),
                style: StrokeStyle(lineWidth: 0.72, lineCap: .round)
            )
        }

        // Horizontal FFP windage hairlines + German #4 outer posts + 4 Mil-Dot calibrations per side
        let rIn = stageW * 0.535 - pinch
        let rMid = stageW * 0.72 - pinch
        let rOut = stageW * 0.84 - pinch
        var innerWires = Path()
        var outerPosts = Path()
        var milTicks = Path()

        for side: CGFloat in [-1, 1] {
            innerWires.segment(camera.project(side * rIn, yAxis, zWire), camera.project(side * rMid, yAxis, zWire))
            outerPosts.segment(camera.project(side * rMid, yAxis, zWire), camera.project(side * rOut, yAxis, zWire))

            let spanStart = rIn + 14
            let spanEnd = rMid - 10
            for idx in 0..<4 {
                let frac = CGFloat(idx) / 3.0
                let x = side * (spanStart + (spanEnd - spanStart) * frac)
                if idx == 0 || idx == 2 {
                    milTicks.segment(camera.project(x, yAxis - 3.4, zWire), camera.project(x, yAxis + 3.4, zWire))
                } else {
                    let p = camera.project(x, yAxis, zWire)
                    let r: CGFloat = idx == 1 ? 1.7 : 1.5
                    let color = idx == 1 ? accent.opacity(0.86) : slate.opacity(0.62)
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(color))
                }
            }
        }

        // Top elevation zero hairline above touchpad crown
        innerWires.segment(camera.project(0, -stageH * 0.50 + pinch, zWire), camera.project(0, -stageH * 0.82, zWire))
        milTicks.segment(camera.project(-3.5, -stageH * 0.62, zWire), camera.project(3.5, -stageH * 0.62, zWire))

        ctx.stroke(innerWires, with: .color(slate.opacity(0.48)), style: StrokeStyle(lineWidth: 0.80, lineCap: .round))
        ctx.stroke(outerPosts, with: .color(slate.opacity(0.64)), style: StrokeStyle(lineWidth: 1.35, lineCap: .round))
        ctx.stroke(milTicks, with: .color(slate.opacity(0.54)), style: StrokeStyle(lineWidth: 0.85, lineCap: .round))

        // Bottom parabolic gravity BDC drop ladder (Δy ∝ t²) inside open central under-arch bay
        let dropYs: [CGFloat] = [stageH * 0.21, stageH * 0.30, stageH * 0.42, stageH * 0.57]
        let dropHalfWs: [CGFloat] = [5.5, 8.8, 12.6, 17.0]
        var dropSpine = Path()
        dropSpine.segment(camera.project(0, dropYs[0] - 8, zDrop), camera.project(0, dropYs[3] + 10, zDrop))
        ctx.stroke(dropSpine, with: .color(mist.opacity(0.55)), style: StrokeStyle(lineWidth: 0.72, lineCap: .round))

        var lowerRungs = Path()
        for idx in 0..<dropYs.count {
            let y = dropYs[idx]
            let hw = dropHalfWs[idx]
            if idx == 0 {
                var zeroRung = Path()
                zeroRung.segment(camera.project(-hw, y, zDrop), camera.project(hw, y, zDrop))
                ctx.stroke(zeroRung, with: .color(accent.opacity(0.84)), style: StrokeStyle(lineWidth: 1.15, lineCap: .round))
            } else {
                lowerRungs.segment(camera.project(-hw, y, zDrop), camera.project(hw, y, zDrop))
            }
        }
        ctx.stroke(lowerRungs, with: .color(slate.opacity(0.52)), style: StrokeStyle(lineWidth: 0.90, lineCap: .round))

        // Two subtle wind-drift holdover dots flanking the 3rd drop rung
        for side: CGFloat in [-1, 1] {
            let p = camera.project(side * 23, dropYs[2], zDrop)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 1.3, y: p.y - 1.3, width: 2.6, height: 2.6)), with: .color(slate.opacity(0.56)))
        }
    }

    // MARK: - Preset 11: 平视天际 (Gyro-Stabilized Artificial Horizon & MIL-STD-1787 Pitch Ladder)

    private func drawSpiritHorizon(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        let stageW = Double(stageFrame.width)
        let stageH = Double(stageFrame.height)
        let slate = Color(red: 0.392, green: 0.455, blue: 0.545)
        let mist = Color(red: 0.796, green: 0.835, blue: 0.882)
        let accent = gearAccent ?? SpatialTheme.cobalt

        let bankRad = -Double(camera.parallaxOffset.x) * 0.14
        let pitchShift = Double(camera.parallaxOffset.y) * 16.0
        let cosB = cos(bankRad)
        let sinB = sin(bankRad)
        let pivotY = -6.0

        func hPt(_ hx: Double, _ hy: Double, _ z: CGFloat) -> CGPoint {
            let dy = hy + pitchShift
            let rx = hx * cosB - dy * sinB
            let ry = hx * sinB + dy * cosB + pivotY
            return camera.project(CGFloat(rx), CGFloat(ry), z)
        }

        // Split gyroscopic artificial horizon wing bars with MIL-STD-1787 inward downward hooks
        let zHoriz: CGFloat = 26
        let hIn = stageW * 0.545
        let hOut = stageW * 0.83
        var horizon = Path()
        for side: Double in [-1, 1] {
            horizon.move(to: hPt(side * hOut, 0, zHoriz))
            horizon.addLine(to: hPt(side * hIn, 0, zHoriz))
            horizon.addLine(to: hPt(side * hIn, 4.5, zHoriz))
        }
        ctx.stroke(horizon, with: .color(slate.opacity(0.62)), style: StrokeStyle(lineWidth: 1.05, lineCap: .round, lineJoin: .round))

        // MIL-STD-1787 Pitch Ladder: solid above horizon (+5°/+10°), dashed below (-5°/-10°), tips point toward horizon
        let zPitch: CGFloat = 14
        let pIn = stageW * 0.56
        let pOut = stageW * 0.655
        var posPitch = Path()
        var negPitch = Path()
        for hy in [-36.0, -70.0] {
            for side: Double in [-1, 1] {
                posPitch.move(to: hPt(side * pOut, hy, zPitch))
                posPitch.addLine(to: hPt(side * pIn, hy, zPitch))
                posPitch.addLine(to: hPt(side * pIn, hy + 3.5, zPitch))
            }
        }
        for hy in [36.0, 70.0] {
            for side: Double in [-1, 1] {
                negPitch.move(to: hPt(side * pOut, hy, zPitch))
                negPitch.addLine(to: hPt(side * pIn, hy, zPitch))
                negPitch.addLine(to: hPt(side * pIn, hy - 3.5, zPitch))
            }
        }
        ctx.stroke(posPitch, with: .color(slate.opacity(0.46)), style: StrokeStyle(lineWidth: 0.85, lineCap: .round, lineJoin: .round))
        ctx.stroke(negPitch, with: .color(slate.opacity(0.42)), style: StrokeStyle(lineWidth: 0.85, lineCap: .round, lineJoin: .round, dash: [4, 3]))

        // Top gyro bank-angle roll scale above touchpad crown
        let zRoll: CGFloat = 32
        let rollR = CGFloat(stageH * 0.62)
        ctx.stroke(
            camera.arc(rollR, from: -108, to: -72, z: zRoll),
            with: .color(mist.opacity(0.56)),
            style: StrokeStyle(lineWidth: 0.75, lineCap: .round)
        )
        var bankTicks = Path()
        for offset: CGFloat in [-18, -9, 0, 9, 18] {
            let deg = -90 + offset
            let len: CGFloat = offset == 0 ? 5.5 : 3.2
            bankTicks.segment(camera.polar(rollR, deg, zRoll), camera.polar(rollR + len, deg, zRoll))
        }
        ctx.stroke(bankTicks, with: .color(slate.opacity(0.50)), style: StrokeStyle(lineWidth: 0.80, lineCap: .round))

        // Crisp cobalt roll-index micro-triangle tracking live gyro bank angle
        let bankDeg = CGFloat(bankRad * 180.0 / .pi)
        let tip = camera.polar(rollR - 2.0, -90 + bankDeg, zRoll)
        let leftBase = camera.polar(rollR - 6.8, -90 + bankDeg - 1.3, zRoll)
        let rightBase = camera.polar(rollR - 6.8, -90 + bankDeg + 1.3, zRoll)
        var pointer = Path()
        pointer.move(to: tip)
        pointer.addLine(to: leftBase)
        pointer.addLine(to: rightBase)
        pointer.closeSubpath()
        ctx.fill(pointer, with: .color(accent.opacity(0.86)))
    }

    // MARK: - Preset 12: 秘仪法阵 (5-Layer 3D Sacred Geometry Array: Elder Futhark Rune Band, Tria Prima Seals & Astral Motes)

    private func drawArcaneAstrolabe(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        let stageW = Double(stageFrame.width)
        let stageH = Double(stageFrame.height)
        let slate = Color(red: 0.392, green: 0.455, blue: 0.545)
        let mist = Color(red: 0.796, green: 0.835, blue: 0.882)
        let gold = Color(red: 0.835, green: 0.596, blue: 0.196)       // Antique Champagne Gold (#D59832)
        let amethyst = Color(red: 0.494, green: 0.416, blue: 0.898)   // Carian Amethyst (#7E6AE5)
        let glintCyan = Color(red: 0.220, green: 0.710, blue: 0.945)  // Glintstone Cyan (#38B5F1)

        let stickEnergy = min(
            1.0,
            hypot(Double(telemetry.leftStick.x), Double(telemetry.leftStick.y))
                + 0.5 * max(telemetry.l2Value, telemetry.r2Value)
        )
        let goldGain: Double = activeModifierLayer == .chord ? 1.28 : (1.0 + 0.18 * stickEnergy)
        let mysticGain: Double = activeModifierLayer == .fastChord ? 1.28 : (1.0 + 0.18 * stickEnergy)

        let pitchRad = 48.0 * Double.pi / 180.0
        let cosP = cos(pitchRad)
        let sinP = sin(pitchRad)
        let centerY = stageH * 0.045
        let zBase = -44.0
        let rx = stageW * 0.725
        let ry = stageH * 0.54

        func planePoint(_ lx: Double, _ ly: Double, zLift: Double = 0) -> CGPoint {
            // Surface normal of the 48°-pitched floor plane is (0, -sinP, cosP) pointing upward & toward viewer.
            let y = centerY + ly * cosP - zLift * sinP
            let z = zBase + ly * sinP + zLift * cosP
            return camera.project(CGFloat(lx), CGFloat(y), CGFloat(z))
        }

        func polarPlane(_ scale: Double, _ deg: Double, zLift: Double = 0) -> CGPoint {
            let a = deg * Double.pi / 180.0
            return planePoint(rx * scale * cos(a), ry * scale * sin(a), zLift: zLift)
        }

        func ellipseLoop(scale: Double, steps: Int = 96, zLift: Double = 0) -> Path {
            var p = Path()
            for i in 0...steps {
                let deg = Double(i) / Double(steps) * 360.0
                let pt = polarPlane(scale, deg, zLift: zLift)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
            return p
        }

        func angularDistance(_ a: Double, _ b: Double) -> Double {
            var d = abs(a - b).truncatingRemainder(dividingBy: 360.0)
            if d > 180.0 { d = 360.0 - d }
            return d
        }

        let leftAnchor = polarPlane(1.02, 180.0)
        let rightAnchor = polarPlane(1.02, 0.0)
        let dualRingGrad = Gradient(stops: [
            .init(color: amethyst.opacity(0.56), location: 0.0),
            .init(color: glintCyan.opacity(0.44), location: 0.36),
            .init(color: slate.opacity(0.46), location: 0.50),
            .init(color: gold.opacity(0.56), location: 0.68),
            .init(color: gold.opacity(0.64), location: 1.0),
        ])

        // MARK: Layer 1 — Restrained Dual-Tone Fantasy Aura (Golden Order × Carian Glintstone)
        ctx.drawLayer { glow in
            glow.addFilter(.blur(radius: 13))
            let auraGrad = Gradient(stops: [
                .init(color: amethyst.opacity(min(0.22, 0.14 * mysticGain)), location: 0.0),
                .init(color: glintCyan.opacity(min(0.18, 0.11 * mysticGain)), location: 0.36),
                .init(color: gold.opacity(min(0.22, 0.15 * goldGain)), location: 0.72),
                .init(color: gold.opacity(min(0.22, 0.14 * goldGain)), location: 1.0),
            ])
            glow.stroke(
                ellipseLoop(scale: 0.967, steps: 96),
                with: .linearGradient(auraGrad, startPoint: leftAnchor, endPoint: rightAnchor),
                style: StrokeStyle(lineWidth: 10.0, lineCap: .round)
            )
            // Soft luminous halo blooms beneath the 3 primary Tria Prima medallions
            for (deg, color, radius, alpha) in [
                (164.0, amethyst, CGFloat(24.0), 0.13 * mysticGain),
                (90.0, gold, CGFloat(28.0), 0.15 * goldGain),
                (16.0, gold, CGFloat(24.0), 0.13 * goldGain),
            ] {
                let c = polarPlane(0.967, deg)
                glow.fill(
                    Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)),
                    with: .color(color.opacity(min(0.22, alpha)))
                )
            }
        }

        // MARK: Layer 2 — Double-Walled Concentric Rune Inscription Band (Elder Futhark Staves)
        let rInner = 0.912
        let rOuter = 1.022
        let rMid = 0.967
        let rCausal = 1.058

        ctx.stroke(
            ellipseLoop(scale: rCausal, steps: 112),
            with: .color(mist.opacity(0.62)),
            style: StrokeStyle(lineWidth: 0.62, lineCap: .round, dash: [5, 4])
        )
        ctx.stroke(
            ellipseLoop(scale: rOuter, steps: 112),
            with: .linearGradient(dualRingGrad, startPoint: leftAnchor, endPoint: rightAnchor),
            style: StrokeStyle(lineWidth: 0.96, lineCap: .round)
        )
        ctx.stroke(
            ellipseLoop(scale: rInner, steps: 112),
            with: .linearGradient(dualRingGrad, startPoint: leftAnchor, endPoint: rightAnchor),
            style: StrokeStyle(lineWidth: 0.80, lineCap: .round)
        )

        // 8 authentic Elder Futhark geometric stave runes in local (u, v) ∈ [-1, 1] × [-1, 1]
        let futharkGlyphs: [[(Double, Double, Double, Double)]] = [
            // Algiz ᛉ
            [(0, -1.0, 0, 1.0), (0, 0.12, -0.70, 0.92), (0, 0.12, 0.70, 0.92)],
            // Othala ᛟ
            [(-0.66, -1.0, 0.66, 0.18), (0.66, -1.0, -0.66, 0.18), (-0.66, 0.18, 0, 1.0), (0.66, 0.18, 0, 1.0)],
            // Dagaz ᛞ
            [(-0.66, -0.95, -0.66, 0.95), (-0.66, 0.95, 0.66, -0.95), (0.66, -0.95, 0.66, 0.95), (0.66, 0.95, -0.66, -0.95)],
            // Ansuz ᚫ
            [(-0.46, -1.0, -0.46, 1.0), (-0.46, 0.94, 0.56, 0.34), (-0.46, 0.24, 0.56, -0.34)],
            // Ingwaz ᛜ
            [(-0.64, 0, 0, 0.88), (0, 0.88, 0.64, 0), (0.64, 0, 0, -0.88), (0, -0.88, -0.64, 0)],
            // Fehu ᚠ
            [(-0.46, -1.0, -0.46, 1.0), (-0.46, 0.20, 0.56, 0.94), (-0.46, -0.34, 0.56, 0.34)],
            // Sowilo ᛊ
            [(-0.48, 0.95, 0.48, 0.12), (0.48, 0.12, -0.48, -0.12), (-0.48, -0.12, 0.48, -0.95)],
            // Eihwaz ᛇ
            [(0, -1.0, 0, 1.0), (0, 1.0, 0.60, 0.40), (0, -1.0, -0.60, -0.40)],
        ]

        let primaryMedallions: [Double] = [16.0, 90.0, 164.0]
        let minorMedallions: [Double] = [205.0, 335.0]
        let runeSlots = 28
        let slotSpan = 360.0 / Double(runeSlots)
        var leftRunes = Path()
        var rightRunes = Path()
        var partitionTicks = Path()

        for slot in 0..<runeSlots {
            let deg = Double(slot) * slotSpan + slotSpan * 0.5
            let nearPrimary = primaryMedallions.contains { angularDistance(deg, $0) < 11.5 }
            let nearMinor = minorMedallions.contains { angularDistance(deg, $0) < 8.5 }

            // Subtle radial compartment divider ticks between rune slots
            let tickDeg = Double(slot) * slotSpan
            let tickBlocked = primaryMedallions.contains { angularDistance(tickDeg, $0) < 10.0 }
                || minorMedallions.contains { angularDistance(tickDeg, $0) < 7.0 }
            if !tickBlocked {
                partitionTicks.segment(polarPlane(rInner, tickDeg), polarPlane(rInner + 0.022, tickDeg))
                partitionTicks.segment(polarPlane(rOuter - 0.022, tickDeg), polarPlane(rOuter, tickDeg))
            }

            guard !nearPrimary && !nearMinor else { continue }
            let glyph = futharkGlyphs[slot % futharkGlyphs.count]
            let isRightSolar = cos(deg * Double.pi / 180.0) >= 0

            for (u0, v0, u1, v1) in glyph {
                let p0 = polarPlane(rMid + v0 * 0.033, deg + u0 * 2.45)
                let p1 = polarPlane(rMid + v1 * 0.033, deg + u1 * 2.45)
                if isRightSolar {
                    rightRunes.segment(p0, p1)
                } else {
                    leftRunes.segment(p0, p1)
                }
            }
        }
        ctx.stroke(partitionTicks, with: .color(mist.opacity(0.60)), style: StrokeStyle(lineWidth: 0.56, lineCap: .round))
        ctx.stroke(leftRunes, with: .color(amethyst.opacity(0.58)), style: StrokeStyle(lineWidth: 0.76, lineCap: .round, lineJoin: .round))
        ctx.stroke(rightRunes, with: .color(gold.opacity(0.62)), style: StrokeStyle(lineWidth: 0.76, lineCap: .round, lineJoin: .round))

        // MARK: Layer 3 — Interlocking Sacred Geometry Core ({8/3} Octagram, Golden Diamond & Carian Arcs)
        let octVertices: [SIMD2<Double>] = (0..<8).map { i in
            let a = (22.5 + 45.0 * Double(i)) * Double.pi / 180.0
            return SIMD2<Double>(rx * rInner * cos(a), ry * rInner * sin(a))
        }
        var octagram = Path()
        let chordSteps = 16
        for i in 0..<8 {
            let v0 = octVertices[i]
            let v1 = octVertices[(i + 3) % 8]
            for s in 0...chordSteps {
                let t = Double(s) / Double(chordSteps)
                let pt = planePoint(v0.x + (v1.x - v0.x) * t, v0.y + (v1.y - v0.y) * t)
                if s == 0 { octagram.move(to: pt) } else { octagram.addLine(to: pt) }
            }
        }
        ctx.stroke(octagram, with: .color(slate.opacity(0.30)), style: StrokeStyle(lineWidth: 0.72, lineCap: .round))

        // Golden-Order rotated cardinal diamond square (0°, 90°, 180°, 270°)
        let cardinalVertices: [SIMD2<Double>] = [0.0, 90.0, 180.0, 270.0].map { deg in
            let a = deg * Double.pi / 180.0
            return SIMD2<Double>(rx * rInner * cos(a), ry * rInner * sin(a))
        }
        var diamond = Path()
        for i in 0..<4 {
            let v0 = cardinalVertices[i]
            let v1 = cardinalVertices[(i + 1) % 4]
            for s in 0...chordSteps {
                let t = Double(s) / Double(chordSteps)
                let pt = planePoint(v0.x + (v1.x - v0.x) * t, v0.y + (v1.y - v0.y) * t)
                if s == 0 { diamond.move(to: pt) } else { diamond.addLine(to: pt) }
            }
        }
        ctx.stroke(diamond, with: .color(gold.opacity(0.40)), style: StrokeStyle(lineWidth: 0.76, lineCap: .round))

        // Two intersecting Carian "Law of Regression" lunar arcs sweeping cleanly inside rInner
        func drawCarianArc(centerNormX: Double, centerNormY: Double, radiusNorm: Double, color: Color) {
            var arcPath = Path()
            var penDown = false
            let steps = 120
            for i in 0...steps {
                let a = Double(i) / Double(steps) * 2.0 * Double.pi
                let nx = centerNormX + radiusNorm * cos(a)
                let ny = centerNormY + radiusNorm * sin(a)
                if hypot(nx, ny) <= rInner - 0.004 {
                    let pt = planePoint(nx * rx, ny * ry)
                    if !penDown {
                        arcPath.move(to: pt)
                        penDown = true
                    } else {
                        arcPath.addLine(to: pt)
                    }
                } else {
                    penDown = false
                }
            }
            ctx.stroke(arcPath, with: .color(color), style: StrokeStyle(lineWidth: 0.74, lineCap: .round))
        }
        drawCarianArc(centerNormX: -0.42, centerNormY: 0.18, radiusNorm: 0.62, color: amethyst.opacity(0.36))
        drawCarianArc(centerNormX: 0.42, centerNormY: 0.18, radiusNorm: 0.62, color: glintCyan.opacity(0.38))

        // Inner dashed mana-conduit ring
        ctx.stroke(
            ellipseLoop(scale: 0.54, steps: 72),
            with: .color(mist.opacity(0.56)),
            style: StrokeStyle(lineWidth: 0.64, lineCap: .round, dash: [3.5, 4.5])
        )

        // MARK: Layer 4 — White-Knockout Orbital Satellite Medallions (Hermetic Tria Prima + Upper Nodes)
        func drawMedallion(
            deg: Double,
            rScale: Double,
            strokeColor: Color,
            glyph: (_ localPt: (Double, Double) -> CGPoint) -> Void
        ) {
            let a = deg * Double.pi / 180.0
            let cx = rx * rMid * cos(a)
            let cy = ry * rMid * sin(a)
            let mrx = rx * rScale
            let mry = ry * rScale

            func discLoop(_ factor: Double) -> Path {
                var p = Path()
                let segs = 36
                for i in 0...segs {
                    let t = Double(i) / Double(segs) * 2.0 * Double.pi
                    let pt = planePoint(cx + mrx * factor * cos(t), cy + mry * factor * sin(t))
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                p.closeSubpath()
                return p
            }

            let outerDisc = discLoop(1.0)
            ctx.fill(outerDisc, with: .color(.white))
            ctx.stroke(outerDisc, with: .color(strokeColor.opacity(0.74)), style: StrokeStyle(lineWidth: 0.90, lineCap: .round))
            ctx.stroke(discLoop(0.78), with: .color(strokeColor.opacity(0.34)), style: StrokeStyle(lineWidth: 0.56, lineCap: .round))

            glyph { u, v in
                planePoint(cx + u * mrx * 0.56, cy + v * mry * 0.56)
            }
        }

        // Left Wing (164°): Luna Crescent Moon + Glintstone Star Dot
        drawMedallion(deg: 164.0, rScale: 0.082, strokeColor: amethyst) { pt in
            var crescent = Path()
            let outerSteps = 20
            for i in 0...outerSteps {
                let t = (48.0 + 264.0 * Double(i) / Double(outerSteps)) * Double.pi / 180.0
                let p = pt(0.08 + 0.72 * cos(t), 0.72 * sin(t))
                if i == 0 { crescent.move(to: p) } else { crescent.addLine(to: p) }
            }
            for i in 0...outerSteps {
                let t = (288.0 - 216.0 * Double(i) / Double(outerSteps)) * Double.pi / 180.0
                let p = pt(0.32 + 0.54 * cos(t), 0.54 * sin(t))
                crescent.addLine(to: p)
            }
            crescent.closeSubpath()
            ctx.stroke(crescent, with: .color(amethyst.opacity(0.84)), style: StrokeStyle(lineWidth: 0.80, lineCap: .round, lineJoin: .round))

            let starC = pt(0.36, 0.0)
            ctx.fill(Path(ellipseIn: CGRect(x: starC.x - 1.5, y: starC.y - 1.5, width: 3.0, height: 3.0)), with: .color(glintCyan.opacity(0.92)))
        }

        // Front-Center Nadir (90°): Philosopher's Seal (Upward Triangle + Inscribed Circle + Golden Spark + Nadir Pointer)
        var nadirSpear = Path()
        nadirSpear.segment(polarPlane(1.055, 90.0), polarPlane(1.145, 90.0))
        nadirSpear.segment(polarPlane(1.095, 88.2), polarPlane(1.145, 90.0))
        nadirSpear.segment(polarPlane(1.095, 91.8), polarPlane(1.145, 90.0))
        ctx.stroke(nadirSpear, with: .color(gold.opacity(0.72)), style: StrokeStyle(lineWidth: 0.82, lineCap: .round, lineJoin: .round))

        drawMedallion(deg: 90.0, rScale: 0.090, strokeColor: gold) { pt in
            var tri = Path()
            tri.move(to: pt(0, -0.82))
            tri.addLine(to: pt(0.76, 0.56))
            tri.addLine(to: pt(-0.76, 0.56))
            tri.closeSubpath()
            ctx.stroke(tri, with: .color(gold.opacity(0.86)), style: StrokeStyle(lineWidth: 0.84, lineCap: .round, lineJoin: .round))

            var innerCircle = Path()
            let steps = 24
            for i in 0...steps {
                let t = Double(i) / Double(steps) * 2.0 * Double.pi
                let p = pt(0.34 * cos(t), 0.14 + 0.34 * sin(t))
                if i == 0 { innerCircle.move(to: p) } else { innerCircle.addLine(to: p) }
            }
            innerCircle.closeSubpath()
            ctx.stroke(innerCircle, with: .color(gold.opacity(0.70)), style: StrokeStyle(lineWidth: 0.70, lineCap: .round))

            let spark = pt(0, 0.14)
            ctx.fill(Path(ellipseIn: CGRect(x: spark.x - 1.7, y: spark.y - 1.7, width: 3.4, height: 3.4)), with: .color(gold.opacity(0.95)))
        }

        // Right Wing (16°): Paracelsus's Sol / Sulfur (△ + †)
        drawMedallion(deg: 16.0, rScale: 0.082, strokeColor: gold) { pt in
            var sulfur = Path()
            sulfur.move(to: pt(0, -0.82))
            sulfur.addLine(to: pt(0.62, 0.08))
            sulfur.addLine(to: pt(-0.62, 0.08))
            sulfur.closeSubpath()
            sulfur.segment(pt(0, 0.08), pt(0, 0.88))
            sulfur.segment(pt(-0.46, 0.48), pt(0.46, 0.48))
            ctx.stroke(sulfur, with: .color(gold.opacity(0.84)), style: StrokeStyle(lineWidth: 0.80, lineCap: .round, lineJoin: .round))
        }

        // Two Upper-Flank Star Nodes (205° Amethyst, 335° Gold) + Outward Astrolabe Needles
        for (deg, color) in [(205.0, amethyst), (335.0, gold)] {
            var needle = Path()
            needle.segment(polarPlane(1.028, deg), polarPlane(1.115, deg))
            ctx.stroke(needle, with: .color(color.opacity(0.54)), style: StrokeStyle(lineWidth: 0.70, lineCap: .round))

            drawMedallion(deg: deg, rScale: 0.048, strokeColor: color) { pt in
                var star = Path()
                star.segment(pt(0, -0.72), pt(0, 0.72))
                star.segment(pt(-0.72, 0), pt(0.72, 0))
                ctx.stroke(star, with: .color(color.opacity(0.84)), style: StrokeStyle(lineWidth: 0.74, lineCap: .round))
            }
        }

        // MARK: Layer 5 — Elevated 3D Coaxial Astral Ring & Glintstone Star Motes (zLift = +26pt)
        let astralScale = 0.85
        let astralLift = 26.0
        ctx.stroke(
            ellipseLoop(scale: astralScale, steps: 96, zLift: astralLift),
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: amethyst.opacity(0.42), location: 0.0),
                    .init(color: glintCyan.opacity(0.48), location: 0.45),
                    .init(color: gold.opacity(0.46), location: 1.0),
                ]),
                startPoint: polarPlane(astralScale, 180.0, zLift: astralLift),
                endPoint: polarPlane(astralScale, 0.0, zLift: astralLift)
            ),
            style: StrokeStyle(lineWidth: 0.70, lineCap: .round, dash: [4.5, 4.5])
        )

        // 4 hair-thin 3D ascension filaments topped with 4-point sparkling star motes (✦)
        for (deg, color) in [
            (38.0, gold),
            (142.0, amethyst),
            (186.0, glintCyan),
            (354.0, gold),
        ] {
            let basePt = polarPlane(astralScale, deg, zLift: 0)
            let topPt = polarPlane(astralScale, deg, zLift: astralLift)

            var filament = Path()
            filament.segment(basePt, topPt)
            ctx.stroke(filament, with: .color(color.opacity(0.32)), style: StrokeStyle(lineWidth: 0.58, lineCap: .round))

            ctx.fill(
                Path(ellipseIn: CGRect(x: basePt.x - 1.25, y: basePt.y - 1.25, width: 2.5, height: 2.5)),
                with: .color(color.opacity(0.55))
            )

            // 4-point diamond star mote (✦) at elevated 3D apex
            let rLong: CGFloat = 4.6
            let rWaist: CGFloat = 1.25
            var mote = Path()
            mote.move(to: CGPoint(x: topPt.x, y: topPt.y - rLong))
            mote.addLine(to: CGPoint(x: topPt.x + rWaist, y: topPt.y - rWaist))
            mote.addLine(to: CGPoint(x: topPt.x + rLong, y: topPt.y))
            mote.addLine(to: CGPoint(x: topPt.x + rWaist, y: topPt.y + rWaist))
            mote.addLine(to: CGPoint(x: topPt.x, y: topPt.y + rLong))
            mote.addLine(to: CGPoint(x: topPt.x - rWaist, y: topPt.y + rWaist))
            mote.addLine(to: CGPoint(x: topPt.x - rLong, y: topPt.y))
            mote.addLine(to: CGPoint(x: topPt.x - rWaist, y: topPt.y - rWaist))
            mote.closeSubpath()
            ctx.fill(mote, with: .color(color.opacity(0.88)))
        }
    }

    // MARK: - Preset 13: 三途弈境 (Authentic Summoner's Rift 3D Isometric Architectural Blueprint)

    private func drawTrilaneManifold(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        let stageW = Double(stageFrame.width)
        let stageH = Double(stageFrame.height)
        let slate = Color(red: 0.392, green: 0.455, blue: 0.545)
        let mist = Color(red: 0.796, green: 0.835, blue: 0.882)
        let accent = gearAccent ?? SpatialTheme.cobalt

        func rift(_ u: Double, _ v: Double, zLift: Double = 0) -> CGPoint {
            // Shifted downward (+56pt) and widened (+10%) so the S-curve River, Mid Lane, and Dragon Pit
            // unfold clearly inside the open under-arch bay while eliminating any tight grip-edge pinch.
            let sx = (u * 0.74 + v * 0.09) * stageW
            let sy = (-v * 0.44 - u * 0.03) * stageH + 56.0
            let sz = -22.0 - (u + v) * 24.0 + zLift
            return camera.project(CGFloat(sx), CGFloat(sy), CGFloat(sz))
        }

        func addArc(_ path: inout Path, cu: Double, cv: Double, r: Double, startDeg: Double, endDeg: Double, steps: Int = 20) {
            for i in 0...steps {
                let a = (startDeg + (endDeg - startDeg) * Double(i) / Double(steps)) * Double.pi / 180.0
                let pt = rift(cu + r * cos(a), cv + r * sin(a))
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
        }

        // A. Chamfered outer Rift perimeter + Top-Left & Bottom-Right side-lane alcove ears
        let b = 0.97
        let ch = 0.14
        var border = Path()
        let perim: [(Double, Double)] = [
            (-b + ch, -b), (b - ch, -b), (b, -b + ch),
            (b, b - ch), (b - ch, b), (-b + ch, b),
            (-b, b - ch), (-b, -b + ch),
        ]
        border.move(to: rift(perim[0].0, perim[0].1))
        for p in perim.dropFirst() { border.addLine(to: rift(p.0, p.1)) }
        border.closeSubpath()
        ctx.stroke(border, with: .color(mist.opacity(0.36)), style: StrokeStyle(lineWidth: 0.55, lineCap: .round, lineJoin: .round))

        var alcoves = Path()
        alcoves.move(to: rift(-b, 0.82))
        alcoves.addQuadCurve(to: rift(-0.82, b), control: rift(-1.06, 1.06))
        alcoves.move(to: rift(0.82, -b))
        alcoves.addQuadCurve(to: rift(b, -0.82), control: rift(1.06, -1.06))
        ctx.stroke(alcoves, with: .color(slate.opacity(0.42)), style: StrokeStyle(lineWidth: 0.75, lineCap: .round))

        // B. Blue (bottom-left) & Red (top-right) Fountains + Base High-Ground Walls (with 3 Inhibitor gate gaps)
        var fountains = Path()
        var baseWalls = Path()
        addArc(&fountains, cu: -b, cv: -b, r: 0.18, startDeg: 4, endDeg: 86, steps: 14)
        addArc(&fountains, cu: b, cv: b, r: 0.18, startDeg: 184, endDeg: 266, steps: 14)
        // Base walls broken at Top/Mid/Bot lane inhibitor gates
        for (s0, s1) in [(16.0, 36.0), (54.0, 74.0)] {
            addArc(&baseWalls, cu: -b, cv: -b, r: 0.43, startDeg: s0, endDeg: s1, steps: 10)
            addArc(&baseWalls, cu: b, cv: b, r: 0.43, startDeg: s0 + 180.0, endDeg: s1 + 180.0, steps: 10)
        }
        ctx.stroke(fountains, with: .color(slate.opacity(0.46)), style: StrokeStyle(lineWidth: 0.78, lineCap: .round))
        ctx.stroke(baseWalls, with: .color(slate.opacity(0.50)), style: StrokeStyle(lineWidth: 0.85, lineCap: .round))

        // C. Three double-edged architectural lane corridors (Top / Bot / Mid)
        func addLane(_ path: inout Path, lane: Double, corner: Double, isTop: Bool) {
            if isTop {
                path.move(to: rift(-lane, -0.52))
                path.addLine(to: rift(-lane, corner))
                path.addQuadCurve(to: rift(-corner, lane), control: rift(-lane, lane))
                path.addLine(to: rift(0.52, lane))
            } else {
                path.move(to: rift(-0.52, -lane))
                path.addLine(to: rift(corner, -lane))
                path.addQuadCurve(to: rift(lane, -corner), control: rift(lane, -lane))
                path.addLine(to: rift(lane, 0.52))
            }
        }

        var lanes = Path()
        var innerRails = Path()
        addLane(&lanes, lane: 0.88, corner: 0.78, isTop: true)
        addLane(&lanes, lane: 0.88, corner: 0.78, isTop: false)
        addLane(&innerRails, lane: 0.81, corner: 0.71, isTop: true)
        addLane(&innerRails, lane: 0.81, corner: 0.71, isTop: false)
        ctx.stroke(innerRails, with: .color(mist.opacity(0.36)), style: StrokeStyle(lineWidth: 0.58, lineCap: .round))
        ctx.stroke(lanes, with: .color(slate.opacity(0.52)), style: StrokeStyle(lineWidth: 0.96, lineCap: .round))

        var midLane = Path()
        midLane.segment(rift(-0.72, -0.72), rift(0.72, 0.72))
        ctx.stroke(midLane, with: .color(slate.opacity(0.42)), style: StrokeStyle(lineWidth: 0.86, lineCap: .round))

        // D. Sinuous Dual-Banked S-Curve River + Unobstructed Dragon Pit & Baron Pit
        var riverLeft = Path()
        var riverRight = Path()
        var riverMid = Path()
        let riverSteps = 48
        for i in 0...riverSteps {
            let t = -0.84 + 1.68 * Double(i) / Double(riverSteps)
            let wave = 0.058 * sin(t * 3.8)
            let cu = t + wave
            let cv = -t + wave
            let bank = 0.044
            let pL = rift(cu - bank, cv - bank)
            let pR = rift(cu + bank, cv + bank)
            let pM = rift(cu, cv)
            if i == 0 {
                riverLeft.move(to: pL); riverRight.move(to: pR); riverMid.move(to: pM)
            } else {
                riverLeft.addLine(to: pL); riverRight.addLine(to: pR); riverMid.addLine(to: pM)
            }
        }
        ctx.stroke(riverLeft, with: .color(slate.opacity(0.34)), style: StrokeStyle(lineWidth: 0.76, lineCap: .round))
        ctx.stroke(riverRight, with: .color(slate.opacity(0.34)), style: StrokeStyle(lineWidth: 0.76, lineCap: .round))
        ctx.stroke(riverMid, with: .color(mist.opacity(0.52)), style: StrokeStyle(lineWidth: 0.65, lineCap: .round, dash: [3, 4]))

        // Dragon Pit (100% unobstructed inside central under-arch bay, opening NW toward river) + Baron Pit
        var pits = Path()
        addArc(&pits, cu: 0.14, cv: -0.34, r: 0.095, startDeg: -75, endDeg: 165, steps: 24)
        addArc(&pits, cu: -0.24, cv: 0.20, r: 0.092, startDeg: 105, endDeg: 345, steps: 24)
        ctx.stroke(pits, with: .color(slate.opacity(0.62)), style: StrokeStyle(lineWidth: 0.96, lineCap: .round))

        let drakePt = rift(0.14, -0.34, zLift: 2)
        ctx.fill(Path(ellipseIn: CGRect(x: drakePt.x - 2.1, y: drakePt.y - 2.1, width: 4.2, height: 4.2)), with: .color(accent.opacity(0.90)))
        let baronPt = rift(-0.24, 0.20, zLift: 2)
        ctx.fill(Path(ellipseIn: CGRect(x: baronPt.x - 1.9, y: baronPt.y - 1.9, width: 3.8, height: 3.8)), with: .color(slate.opacity(0.66)))

        // E. Symmetric Turret Micro-Diamonds along Top, Bot, and Mid lanes
        func drawRiftDiamond(u: Double, v: Double, half: Double, strokeColor: Color, lineWidth: CGFloat, filled: Bool = true) {
            let pts = [
                rift(u, v + half),
                rift(u + half, v),
                rift(u, v - half),
                rift(u - half, v),
            ]
            var d = Path()
            d.move(to: pts[0]); d.addLine(to: pts[1]); d.addLine(to: pts[2]); d.addLine(to: pts[3]); d.closeSubpath()
            if filled { ctx.fill(d, with: .color(.white)) }
            ctx.stroke(d, with: .color(strokeColor), style: StrokeStyle(lineWidth: lineWidth, lineJoin: .round))
        }

        let blueTurrets: [(Double, Double)] = [
            (-0.88, -0.52), (-0.88, -0.06), (-0.88, 0.46),
            (-0.52, -0.88), (-0.06, -0.88), (0.46, -0.88),
            (-0.54, -0.54),
        ]
        let redTurrets: [(Double, Double)] = [
            (-0.46, 0.88), (0.06, 0.88), (0.52, 0.88),
            (0.88, -0.46), (0.88, 0.06), (0.88, 0.52),
            (0.54, 0.54),
        ]
        for (u, v) in blueTurrets {
            drawRiftDiamond(u: u, v: v, half: 0.020, strokeColor: accent.opacity(0.74), lineWidth: 0.90)
        }
        for (u, v) in redTurrets {
            drawRiftDiamond(u: u, v: v, half: 0.020, strokeColor: slate.opacity(0.58), lineWidth: 0.85)
        }

        // Blue & Red Nexus Crystals
        drawRiftDiamond(u: -0.79, v: -0.79, half: 0.056, strokeColor: slate.opacity(0.62), lineWidth: 0.92)
        drawRiftDiamond(u: -0.79, v: -0.79, half: 0.028, strokeColor: accent.opacity(0.88), lineWidth: 1.05, filled: false)
        drawRiftDiamond(u: 0.79, v: 0.79, half: 0.052, strokeColor: slate.opacity(0.56), lineWidth: 0.88)
        drawRiftDiamond(u: 0.79, v: 0.79, half: 0.025, strokeColor: slate.opacity(0.56), lineWidth: 0.85, filled: false)

        // River Brush Vision Ward Ring positioned clearly in open lower-right river mouth
        var wardRing = Path()
        addArc(&wardRing, cu: 0.72, cv: -0.68, r: 0.072, startDeg: 0, endDeg: 360, steps: 28)
        ctx.stroke(wardRing, with: .color(accent.opacity(0.62)), style: StrokeStyle(lineWidth: 0.78, lineCap: .round, dash: [2.5, 3.2]))
        let wp = rift(0.72, -0.68, zLift: 2)
        ctx.fill(Path(ellipseIn: CGRect(x: wp.x - 1.8, y: wp.y - 1.8, width: 3.6, height: 3.6)), with: .color(accent.opacity(0.90)))
    }

    // MARK: - Preset 14: 六方疆界 (13-Tile 3D Extruded Hex-Prism Archipelago & Parabolic Artillery Arc)

    private func drawHexFrontier(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        let stageW = Double(stageFrame.width)
        let stageH = Double(stageFrame.height)
        let slate = Color(red: 0.392, green: 0.455, blue: 0.545)
        let mist = Color(red: 0.796, green: 0.835, blue: 0.882)
        let accent = gearAccent ?? SpatialTheme.cobalt

        let hexR = stageW * 0.072
        let pitchRad = 46.0 * Double.pi / 180.0
        let rollRad = -11.0 * Double.pi / 180.0
        let cosP = cos(pitchRad), sinP = sin(pitchRad)
        let cosR = cos(rollRad), sinR = sin(rollRad)

        func hex3D(_ lx: Double, _ ly: Double, zLift: Double, origin: SIMD3<Double>) -> SIMD3<Double> {
            let rx = lx * cosR - ly * sinR
            let ry0 = lx * sinR + ly * cosR
            return SIMD3<Double>(
                origin.x + rx,
                origin.y + ry0 * cosP - zLift * sinP * 0.32,
                origin.z + ry0 * sinP + zLift
            )
        }

        func hexCenterLocal(q: Int, r: Int) -> SIMD2<Double> {
            SIMD2<Double>(
                hexR * 1.5 * Double(q),
                hexR * sqrt(3.0) * (Double(r) + 0.5 * Double(q))
            )
        }

        func project(_ v: SIMD3<Double>) -> CGPoint {
            camera.project(CGFloat(v.x), CGFloat(v.y), CGFloat(v.z))
        }

        struct HexTile {
            let q: Int
            let r: Int
            let tier: Int
            let scout: Bool
            let citadel: Bool
        }

        func drawArchipelago(origin: SIMD3<Double>, tiles: [HexTile], isForeground: Bool) {
            // Paint back-to-front by axial r then tier so raised porcelain prism blocks occlude rear skirts cleanly.
            let sorted = tiles.sorted { a, b in
                if a.r != b.r { return a.r < b.r }
                return a.tier < b.tier
            }
            for tile in sorted {
                let c = hexCenterLocal(q: tile.q, r: tile.r)
                let zTop = Double(tile.tier) * 11.5
                let zBot = -9.5

                let topPts = (0..<6).map { v -> CGPoint in
                    let a = Double(v) * Double.pi / 3.0
                    return project(hex3D(c.x + hexR * cos(a), c.y + hexR * sin(a), zLift: zTop, origin: origin))
                }
                let botPts = (0..<6).map { v -> CGPoint in
                    let a = Double(v) * Double.pi / 3.0
                    return project(hex3D(c.x + hexR * cos(a), c.y + hexR * sin(a), zLift: zBot, origin: origin))
                }

                if !tile.scout {
                    // Solid 3D porcelain prism side facets (subtle 5% cool slate fill + crisp vertical drop edges)
                    for v in 0..<3 {
                        var face = Path()
                        face.move(to: topPts[v])
                        face.addLine(to: topPts[v + 1])
                        face.addLine(to: botPts[v + 1])
                        face.addLine(to: botPts[v])
                        face.closeSubpath()
                        let shade = (v == 1 ? 0.058 : 0.042) * (isForeground ? 1.0 : 0.72)
                        ctx.fill(face, with: .color(slate.opacity(shade)))
                    }
                    var verticals = Path()
                    for v in 0...3 {
                        verticals.segment(topPts[v], botPts[v])
                    }
                    ctx.stroke(
                        verticals,
                        with: .color(mist.opacity(isForeground ? 0.56 : 0.42)),
                        style: StrokeStyle(lineWidth: 0.68, lineCap: .round)
                    )
                    var sill = Path()
                    sill.move(to: botPts[0])
                    sill.addLine(to: botPts[1])
                    sill.addLine(to: botPts[2])
                    sill.addLine(to: botPts[3])
                    ctx.stroke(
                        sill,
                        with: .color(mist.opacity(isForeground ? 0.34 : 0.24)),
                        style: StrokeStyle(lineWidth: 0.62, lineCap: .round, lineJoin: .round)
                    )
                }

                var topFace = Path()
                topFace.move(to: topPts[0])
                for p in topPts.dropFirst() { topFace.addLine(to: p) }
                topFace.closeSubpath()

                if !tile.scout {
                    ctx.fill(topFace, with: .color(Color.white.opacity(0.90)))
                    let alpha = (isForeground ? 0.40 : 0.28) + 0.10 * Double(tile.tier)
                    let lw = 0.80 + 0.10 * CGFloat(tile.tier)
                    ctx.stroke(topFace, with: .color(slate.opacity(alpha)), style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))
                } else {
                    ctx.stroke(
                        topFace,
                        with: .color(mist.opacity(0.56)),
                        style: StrokeStyle(lineWidth: 0.72, lineCap: .round, lineJoin: .round, dash: [2.8, 2.8])
                    )
                }

                if tile.citadel {
                    var inner = Path()
                    for v in 0..<6 {
                        let a = Double(v) * Double.pi / 3.0
                        let p = project(hex3D(c.x + hexR * 0.64 * cos(a), c.y + hexR * 0.64 * sin(a), zLift: zTop, origin: origin))
                        if v == 0 { inner.move(to: p) } else { inner.addLine(to: p) }
                    }
                    inner.closeSubpath()
                    ctx.stroke(inner, with: .color(slate.opacity(0.36)), style: StrokeStyle(lineWidth: 0.68, lineCap: .round, lineJoin: .round))
                }
            }
        }

        let leftOrigin = SIMD3<Double>(-stageW * 0.69, stageH * 0.10, 18)
        let rightOrigin = SIMD3<Double>(stageW * 0.67, -stageH * 0.11, -24)

        let leftTiles: [HexTile] = [
            HexTile(q: -1, r: -1, tier: 0, scout: true,  citadel: false),
            HexTile(q:  0, r: -1, tier: 2, scout: false, citadel: true),
            HexTile(q:  1, r: -1, tier: 1, scout: false, citadel: false),
            HexTile(q: -1, r:  0, tier: 1, scout: false, citadel: false),
            HexTile(q:  0, r:  0, tier: 1, scout: false, citadel: false),
            HexTile(q:  1, r:  0, tier: 0, scout: true,  citadel: false),
            HexTile(q: -1, r:  1, tier: 0, scout: false, citadel: false),
            HexTile(q:  0, r:  1, tier: 0, scout: false, citadel: false),
        ]
        let rightTiles: [HexTile] = [
            HexTile(q:  0, r: -1, tier: 0, scout: true,  citadel: false),
            HexTile(q:  0, r:  0, tier: 1, scout: false, citadel: true),
            HexTile(q:  1, r:  0, tier: 0, scout: false, citadel: false),
            HexTile(q: -1, r:  1, tier: 0, scout: false, citadel: false),
            HexTile(q:  0, r:  1, tier: 1, scout: false, citadel: false),
        ]

        drawArchipelago(origin: rightOrigin, tiles: rightTiles, isForeground: false)
        drawArchipelago(origin: leftOrigin, tiles: leftTiles, isForeground: true)

        // 3-hop tactical march path (-1, 1) -> (-1, 0) -> (0, 0)
        func tileCenter3D(_ q: Int, _ r: Int, tier: Int, origin: SIMD3<Double>) -> SIMD3<Double> {
            let c = hexCenterLocal(q: q, r: r)
            return hex3D(c.x, c.y, zLift: Double(tier) * 11.5, origin: origin)
        }
        let m0 = tileCenter3D(-1, 1, tier: 0, origin: leftOrigin)
        let m1 = tileCenter3D(-1, 0, tier: 1, origin: leftOrigin)
        let m2 = tileCenter3D( 0, 0, tier: 1, origin: leftOrigin)
        let citadel3D = tileCenter3D(0, -1, tier: 2, origin: leftOrigin)

        var march = Path()
        march.move(to: project(m0))
        march.addLine(to: project(m1))
        march.addLine(to: project(m2))
        ctx.stroke(march, with: .color(accent.opacity(0.78)), style: StrokeStyle(lineWidth: 0.95, lineCap: .round, lineJoin: .round, dash: [3, 3]))

        let p0 = project(m0)
        ctx.fill(Path(ellipseIn: CGRect(x: p0.x - 1.6, y: p0.y - 1.6, width: 3.2, height: 3.2)), with: .color(accent.opacity(0.78)))
        let p2 = project(m2)
        ctx.fill(Path(ellipseIn: CGRect(x: p2.x - 2.2, y: p2.y - 2.2, width: 4.4, height: 4.4)), with: .color(accent.opacity(0.92)))

        // Ground shadow chord + high-arcing 3D parabolic trajectory clearing all intermediate hex corners
        var shadowChord = Path()
        shadowChord.segment(project(m2), project(citadel3D))
        ctx.stroke(shadowChord, with: .color(mist.opacity(0.50)), style: StrokeStyle(lineWidth: 0.72, lineCap: .round, dash: [2, 3]))

        var arc = Path()
        let arcSteps = 28
        for i in 0...arcSteps {
            let t = Double(i) / Double(arcSteps)
            let lift = 52.0 * 4.0 * t * (1.0 - t)
            let p3 = m2 + (citadel3D - m2) * t + SIMD3<Double>(-8.0 * sin(Double.pi * t), -lift * 0.88, lift)
            let sp = project(p3)
            if i == 0 { arc.move(to: sp) } else { arc.addLine(to: sp) }
        }
        ctx.stroke(arc, with: .color(accent.opacity(0.88)), style: StrokeStyle(lineWidth: 1.10, lineCap: .round))

        let target = project(citadel3D)
        ctx.fill(Path(ellipseIn: CGRect(x: target.x - 5.0, y: target.y - 5.0, width: 10.0, height: 10.0)), with: .color(.white))
        ctx.stroke(Path(ellipseIn: CGRect(x: target.x - 4.4, y: target.y - 4.4, width: 8.8, height: 8.8)),
                   with: .color(accent.opacity(0.92)), lineWidth: 1.15)
    }

    // MARK: - Preset 15: 旷野等高 (Vast 4-Quadrant Panoramic 3D Open-World Adventure Terrain & Waypoint Atlas)

    private func drawWildernessIsolines(ctx: inout GraphicsContext, size: CGSize, camera: StageCamera3D) {
        let stageW = Double(stageFrame.width)
        let stageH = Double(stageFrame.height)
        let slate = Color(red: 0.392, green: 0.455, blue: 0.545)
        let mist = Color(red: 0.796, green: 0.835, blue: 0.882)
        let ochre = Color(red: 0.812, green: 0.584, blue: 0.243)       // Sheikah Parchment Ochre (#CF953E)
        let sheikahCyan = Color(red: 0.196, green: 0.686, blue: 0.910) // Waypoint Spring Cyan (#32AFE8)
        let accent = gearAccent ?? sheikahCyan

        let stickEnergy = min(
            1.0,
            hypot(Double(telemetry.leftStick.x), Double(telemetry.leftStick.y))
                + 0.5 * max(telemetry.l2Value, telemetry.r2Value)
        )
        let auraBoost = 1.0 + 0.18 * stickEnergy

        // Wide 4-quadrant panoramic terrain sheet exposing North Horizon peaks above touchpad/shoulders,
        // wide West Caldera & East Watchtower expanses on both flanks, and South Foreground River Valley below grips.
        let pitchRad = 44.0 * Double.pi / 180.0
        let cosP = cos(pitchRad)
        let sinP = sin(pitchRad)
        let centerY = -stageH * 0.045
        let zBase = -68.0
        let rx = stageW * 1.15
        let ry = stageH * 0.98

        func terrainPoint(_ u: Double, _ v: Double, h: Double = 0, extraLift: Double = 0) -> CGPoint {
            let lx = u * rx
            let ly = v * ry
            let zLift = h * 62.0 + extraLift
            let y = centerY + ly * cosP - zLift * sinP
            let z = zBase + ly * sinP + zLift * cosP
            return camera.project(CGFloat(lx), CGFloat(y), CGFloat(z))
        }

        func riverU(_ v: Double) -> Double {
            -0.04 + 0.16 * sin(v * 2.5 - 0.30)
        }

        // Continuous asymmetric domain-warped elevation field across all 4 exposed stage quadrants
        func elevation(_ u: Double, _ v: Double) -> Double {
            let wu = u + 0.046 * sin(v * 4.0 + 0.6) + 0.022 * cos(u * 5.2 - v * 3.0)
            let wv = v + 0.042 * cos(u * 3.6 - 0.4) + 0.020 * sin(v * 4.8 + u * 2.5)

            // 1. Distant North Alpine Horizon Twin Peaks (peeking cleanly above touchpad crown & shoulders)
            let northWestPeak = 0.86 * exp(-((wu + 0.36) * (wu + 0.36) / 0.068 + (wv + 0.80) * (wv + 0.80) / 0.036))
            let northEastPeak = 0.78 * exp(-((wu - 0.26) * (wu - 0.26) / 0.072 + (wv + 0.82) * (wv + 0.82) / 0.034))
            let northCol = 0.36 * exp(-((wu + 0.04) * (wu + 0.04) / 0.14 + (wv + 0.76) * (wv + 0.76) / 0.038))

            // 2. Wide West Caldera Crater & Southwest Fast-Travel Shrine Headland
            let dx2 = wu + 0.78
            let dy2 = wv + 0.06
            let r2a = dx2 * 0.76 - dy2 * 0.65
            let r2b = dx2 * 0.65 + dy2 * 0.76
            let westMesa = 0.90 * exp(-(r2a * r2a / 0.082 + r2b * r2b / 0.050))
            let calderaDip = 0.28 * exp(-((wu + 0.80) * (wu + 0.80) / 0.017 + (wv + 0.08) * (wv + 0.08) / 0.017))
            let westHeadland = 0.56 * exp(-((wu + 0.68) * (wu + 0.68) / 0.075 + (wv - 0.44) * (wv - 0.44) / 0.056))

            // 3. Wide East Grand Watchtower Twin-Spire Massif & Southeast Bluff
            let dx1 = wu - 0.76
            let dy1 = wv - 0.02
            let r1a = dx1 * 0.82 + dy1 * 0.57
            let r1b = -dx1 * 0.57 + dy1 * 0.82
            let eastMain = 1.00 * exp(-(r1a * r1a / 0.048 + r1b * r1b / 0.095))
            let eastCrag = 0.68 * exp(-((wu - 0.84) * (wu - 0.84) / 0.044 + (wv + 0.42) * (wv + 0.42) / 0.052))
            let eastBluff = 0.58 * exp(-((wu - 0.66) * (wu - 0.66) / 0.068 + (wv - 0.42) * (wv - 0.42) / 0.058))

            // 4. Wide South Foreground Lookout Knolls framing the under-arch river valley
            let southWestKnoll = 0.46 * exp(-((wu + 0.28) * (wu + 0.28) / 0.065 + (wv - 0.58) * (wv - 0.58) / 0.042))
            let southEastKnoll = 0.48 * exp(-((wu - 0.34) * (wu - 0.34) / 0.072 + (wv - 0.56) * (wv - 0.56) / 0.044))

            // Central meandering river gorge carved diagonally from northern pass through southern estuary
            let duRiver = u - riverU(v)
            let gorgeCarve = 0.30 * exp(-(duRiver * duRiver) / 0.024)

            // Wide soft radial envelope keeping all 4 quadrants generously exposed while closing contours cleanly
            let edgeR = hypot(u / 1.04, (v + 0.06) / 0.94)
            let tEdge = max(0.0, (edgeR - 0.84) / 0.20)
            let envelope = max(0.0, 1.0 - tEdge * tEdge)

            let raw = northWestPeak + northEastPeak + northCol
                + westMesa - calderaDip + westHeadland
                + eastMain + eastCrag + eastBluff
                + southWestKnoll + southEastKnoll
                - gorgeCarve
            return max(0.0, raw * envelope)
        }

        // MARK: Layer 1 — Whisper Parchment-Ochre & Spring-Cyan Relief Aura
        ctx.drawLayer { glow in
            glow.addFilter(.blur(radius: 15))
            for (u, v, h, color, radius, alpha) in [
                (0.76, 0.02, 0.88, ochre, CGFloat(48.0), 0.115 * auraBoost),
                (-0.78, -0.06, 0.64, ochre, CGFloat(42.0), 0.085 * auraBoost),
                (-0.36, -0.80, 0.72, ochre, CGFloat(34.0), 0.075 * auraBoost),
                (0.26, -0.82, 0.68, ochre, CGFloat(32.0), 0.075 * auraBoost),
                (-0.68, 0.44, 0.42, sheikahCyan, CGFloat(26.0), 0.105 * auraBoost),
                (riverU(0.44), 0.44, 0.04, sheikahCyan, CGFloat(36.0), 0.095 * auraBoost),
            ] {
                let c = terrainPoint(u, v, h: h)
                glow.fill(
                    Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)),
                    with: .color(color.opacity(min(0.18, alpha)))
                )
            }
        }

        // MARK: Layer 2 — Continuous Marching-Squares 3D Terraced Contours (112 × 80 Grid, 8 Strata)
        let cols = 112
        let rows = 80
        let uMin = -1.02, uMax = 1.02
        let vMin = -0.96, vMax = 0.84
        let du = (uMax - uMin) / Double(cols)
        let dv = (vMax - vMin) / Double(rows)

        var grid = [Double](repeating: 0, count: (cols + 1) * (rows + 1))
        for j in 0...rows {
            let v = vMin + Double(j) * dv
            let rowOff = j * (cols + 1)
            for i in 0...cols {
                let u = uMin + Double(i) * du
                grid[rowOff + i] = elevation(u, v)
            }
        }

        let msTable: [[(Int, Int)]] = [
            [],               [(3, 2)],         [(2, 1)],         [(3, 1)],
            [(0, 1)],         [(3, 0), (2, 1)], [(0, 2)],         [(3, 0)],
            [(0, 3)],         [(0, 2)],         [(0, 1), (3, 2)], [(0, 1)],
            [(1, 3)],         [(1, 2)],         [(2, 3)],         [],
        ]

        let levels = [0.14, 0.24, 0.35, 0.46, 0.58, 0.70, 0.82, 0.93]
        for (levelIdx, iso) in levels.enumerated() {
            var contour = Path()

            for j in 0..<rows {
                let v0 = vMin + Double(j) * dv
                let v1 = v0 + dv
                let r0 = j * (cols + 1)
                let r1 = (j + 1) * (cols + 1)

                for i in 0..<cols {
                    let vTL = grid[r0 + i]
                    let vTR = grid[r0 + i + 1]
                    let vBR = grid[r1 + i + 1]
                    let vBL = grid[r1 + i]
                    var mask = 0
                    if vTL >= iso { mask |= 8 }
                    if vTR >= iso { mask |= 4 }
                    if vBR >= iso { mask |= 2 }
                    if vBL >= iso { mask |= 1 }
                    let pairs = msTable[mask]
                    guard !pairs.isEmpty else { continue }

                    let u0 = uMin + Double(i) * du
                    let u1 = u0 + du

                    func interp(_ a: Double, _ b: Double) -> Double {
                        let denom = b - a
                        guard abs(denom) > 1e-9 else { return 0.5 }
                        return min(max((iso - a) / denom, 0.0), 1.0)
                    }

                    func edgePoint(_ edge: Int) -> CGPoint {
                        let eu: Double
                        let ev: Double
                        switch edge {
                        case 0:
                            eu = u0 + interp(vTL, vTR) * du
                            ev = v0
                        case 1:
                            eu = u1
                            ev = v0 + interp(vTR, vBR) * dv
                        case 2:
                            eu = u0 + interp(vBL, vBR) * du
                            ev = v1
                        default:
                            eu = u0
                            ev = v0 + interp(vTL, vBL) * dv
                        }
                        return terrainPoint(eu, ev, h: iso)
                    }

                    for (e0, e1) in pairs {
                        contour.segment(edgePoint(e0), edgePoint(e1))
                    }
                }
            }

            let isIndex = (levelIdx == 2 || levelIdx == 5 || levelIdx == 7)
            let color: Color
            if isIndex {
                color = levelIdx >= 5 ? ochre.opacity(0.62) : slate.opacity(0.48)
            } else if levelIdx < 2 {
                color = mist.opacity(0.56)
            } else if levelIdx >= 5 {
                color = ochre.opacity(0.40)
            } else {
                color = slate.opacity(0.34)
            }
            let lw: CGFloat = isIndex ? 0.86 : 0.58
            ctx.stroke(contour, with: .color(color), style: StrokeStyle(lineWidth: lw, lineCap: .round))
        }

        // MARK: Layer 3 — Meandering River Stream & Foreground Under-Arch Ford
        var streamCenter = Path()
        var bankLeft = Path()
        var bankRight = Path()
        let riverSteps = 56
        for i in 0...riverSteps {
            let v = -0.62 + 1.38 * Double(i) / Double(riverSteps)
            let cu = riverU(v)
            let pM = terrainPoint(cu, v, h: 0.03)
            let pL = terrainPoint(cu - 0.022, v, h: 0.03)
            let pR = terrainPoint(cu + 0.022, v, h: 0.03)
            if i == 0 {
                streamCenter.move(to: pM)
                bankLeft.move(to: pL)
                bankRight.move(to: pR)
            } else {
                streamCenter.addLine(to: pM)
                bankLeft.addLine(to: pL)
                bankRight.addLine(to: pR)
            }
        }
        ctx.stroke(bankLeft, with: .color(sheikahCyan.opacity(0.24)), style: StrokeStyle(lineWidth: 0.55, lineCap: .round, dash: [5, 4]))
        ctx.stroke(bankRight, with: .color(sheikahCyan.opacity(0.24)), style: StrokeStyle(lineWidth: 0.55, lineCap: .round, dash: [5, 4]))
        ctx.stroke(streamCenter, with: .color(sheikahCyan.opacity(0.48)), style: StrokeStyle(lineWidth: 0.86, lineCap: .round))

        let vFord = 0.44
        let uFord = riverU(vFord)
        var fordBridge = Path()
        for dvOff in [-0.019, 0.019] {
            fordBridge.segment(
                terrainPoint(uFord - 0.032, vFord + dvOff, h: 0.045),
                terrainPoint(uFord + 0.032, vFord + dvOff, h: 0.045)
            )
        }
        ctx.stroke(fordBridge, with: .color(ochre.opacity(0.74)), style: StrokeStyle(lineWidth: 0.86, lineCap: .round))

        // MARK: Layer 4 — Continuous Smooth Catmull-Rom Explorer's Footpath Across the Whole Continent
        let waypoints: [SIMD2<Double>] = [
            SIMD2<Double>(-0.68, 0.44),
            SIMD2<Double>(-0.48, 0.54),
            SIMD2<Double>(-0.22, 0.54),
            SIMD2<Double>(uFord, vFord),
            SIMD2<Double>(0.28, 0.52),
            SIMD2<Double>(0.50, 0.48),
            SIMD2<Double>(0.68, 0.36),
            SIMD2<Double>(0.62, 0.20),
            SIMD2<Double>(0.73, 0.11),
            SIMD2<Double>(0.75, 0.04),
        ]
        var trail = Path()
        let subSteps = 8
        var started = false
        for seg in 0..<(waypoints.count - 1) {
            let p0 = waypoints[max(0, seg - 1)]
            let p1 = waypoints[seg]
            let p2 = waypoints[seg + 1]
            let p3 = waypoints[min(waypoints.count - 1, seg + 2)]
            let startS = seg == 0 ? 0 : 1
            for s in startS...subSteps {
                let t = Double(s) / Double(subSteps)
                let t2 = t * t
                let t3 = t2 * t
                let c1 = 2.0 * p1
                let c2 = (-p0 + p2) * t
                let c3 = (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
                let c4 = (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
                let pt = 0.5 * (c1 + c2 + c3 + c4)
                let h = elevation(pt.x, pt.y) + 0.015
                let sp = terrainPoint(pt.x, pt.y, h: h)
                if !started {
                    trail.move(to: sp)
                    started = true
                } else {
                    trail.addLine(to: sp)
                }
            }
        }
        ctx.stroke(
            trail,
            with: .color(accent.opacity(0.80)),
            style: StrokeStyle(lineWidth: 0.96, lineCap: .round, lineJoin: .round, dash: [1.8, 3.4])
        )

        // MARK: Layer 5 — Open-World Exploration Landmarks (Shrine Portal, Floating 3D Watchtower Pin & Compass Vane)
        // 1. Southwest Fast-Travel Shrine Node (-0.68, +0.44)
        let shrinePt = terrainPoint(-0.68, 0.44, h: elevation(-0.68, 0.44) + 0.015)
        let shrineR: CGFloat = 5.6
        let shrineRing = Path(ellipseIn: CGRect(x: shrinePt.x - shrineR, y: shrinePt.y - shrineR, width: shrineR * 2, height: shrineR * 2))
        ctx.fill(shrineRing, with: .color(.white))
        ctx.stroke(shrineRing, with: .color(sheikahCyan.opacity(0.86)), style: StrokeStyle(lineWidth: 0.92))
        var shrineDiamond = Path()
        let sd: CGFloat = 2.8
        shrineDiamond.move(to: CGPoint(x: shrinePt.x, y: shrinePt.y - sd))
        shrineDiamond.addLine(to: CGPoint(x: shrinePt.x + sd, y: shrinePt.y))
        shrineDiamond.addLine(to: CGPoint(x: shrinePt.x, y: shrinePt.y + sd))
        shrineDiamond.addLine(to: CGPoint(x: shrinePt.x - sd, y: shrinePt.y))
        shrineDiamond.closeSubpath()
        ctx.fill(shrineDiamond, with: .color(sheikahCyan.opacity(0.90)))

        // 2. East Summit Floating 3D Watchtower Waypoint Beacon (+0.76, +0.02)
        let hPeak = elevation(0.76, 0.02)
        let peakBase = terrainPoint(0.76, 0.02, h: hPeak)
        let beamTop = terrainPoint(0.76, 0.02, h: hPeak, extraLift: 22.0)
        let pinCenter = terrainPoint(0.76, 0.02, h: hPeak, extraLift: 25.0)

        let groundR: CGFloat = 4.8
        let groundRing = Path(ellipseIn: CGRect(x: peakBase.x - groundR, y: peakBase.y - groundR * 0.62, width: groundR * 2, height: groundR * 1.24))
        ctx.fill(groundRing, with: .color(.white))
        ctx.stroke(groundRing, with: .color(ochre.opacity(0.74)), style: StrokeStyle(lineWidth: 0.88))

        var beam = Path()
        beam.segment(peakBase, beamTop)
        ctx.stroke(beam, with: .color(ochre.opacity(0.50)), style: StrokeStyle(lineWidth: 0.68, lineCap: .round))

        var kite = Path()
        kite.move(to: CGPoint(x: pinCenter.x, y: pinCenter.y - 6.0))
        kite.addLine(to: CGPoint(x: pinCenter.x + 3.5, y: pinCenter.y))
        kite.addLine(to: CGPoint(x: pinCenter.x, y: pinCenter.y + 4.4))
        kite.addLine(to: CGPoint(x: pinCenter.x - 3.5, y: pinCenter.y))
        kite.closeSubpath()
        ctx.fill(kite, with: .color(.white))
        ctx.stroke(kite, with: .color(ochre.opacity(0.92)), style: StrokeStyle(lineWidth: 1.0, lineJoin: .round))
        ctx.fill(
            Path(ellipseIn: CGRect(x: pinCenter.x - 1.35, y: pinCenter.y - 1.35, width: 2.7, height: 2.7)),
            with: .color(accent.opacity(0.94))
        )

        // 3. Minimalist Cartographer's Compass Needle (+0.82, -0.74) in open upper-right sky
        let cp = terrainPoint(0.82, -0.74, h: 0.0, extraLift: 6.0)
        var northSpear = Path()
        northSpear.move(to: CGPoint(x: cp.x, y: cp.y - 8.2))
        northSpear.addLine(to: CGPoint(x: cp.x + 2.0, y: cp.y - 1.2))
        northSpear.addLine(to: CGPoint(x: cp.x, y: cp.y))
        northSpear.addLine(to: CGPoint(x: cp.x - 2.0, y: cp.y - 1.2))
        northSpear.closeSubpath()
        ctx.fill(northSpear, with: .color(ochre.opacity(0.80)))

        var compassArms = Path()
        compassArms.segment(CGPoint(x: cp.x, y: cp.y), CGPoint(x: cp.x, y: cp.y + 4.8))
        compassArms.segment(CGPoint(x: cp.x - 4.4, y: cp.y), CGPoint(x: cp.x + 4.4, y: cp.y))
        ctx.stroke(compassArms, with: .color(slate.opacity(0.46)), style: StrokeStyle(lineWidth: 0.74, lineCap: .round))

        let eyeletR: CGFloat = 1.5
        let eyelet = Path(ellipseIn: CGRect(x: cp.x - eyeletR, y: cp.y - eyeletR, width: eyeletR * 2, height: eyeletR * 2))
        ctx.fill(eyelet, with: .color(.white))
        ctx.stroke(eyelet, with: .color(slate.opacity(0.56)), style: StrokeStyle(lineWidth: 0.65))
    }

    // MARK: - User / Agent Custom W3C SVG Skin Layers

    @ViewBuilder
    private var customSVGLayers: some View {
        let parallax = effectiveParallax
        let scale = max(1, stageFrame.width) / 500.0

        ZStack(alignment: .bottom) {
            if let backdropImg = StageSVGCache.image(for: theme.backdropSVGURL) {
                GeometryReader { geo in
                    let travel = 20 * theme.backdropParallax
                    Image(nsImage: backdropImg)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width + 2 * travel, height: geo.size.height + 2 * travel)
                        .opacity(theme.backdropOpacity)
                        .offset(x: -parallax.x * travel, y: -parallax.y * travel)
                        .animation(StageCamera3D.spring, value: parallax)
                        .position(x: geo.size.width * 0.5, y: geo.size.height * 0.5)
                }
                .ignoresSafeArea()
            }

            if let haloImg = StageSVGCache.image(for: theme.haloSVGURL) {
                Image(nsImage: haloImg)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 1200.0 * scale, height: 800.0 * scale)
                    .opacity(theme.haloOpacity)
                    .colorMultiply(gearAccent?.opacity(0.85) ?? Color.white)
                    .stageProjection(
                        parallax: parallax,
                        enabled: enableParallax,
                        z: (theme.haloParallax - 1.0) * 55
                    )
                    .position(x: stageFrame.midX, y: stageFrame.midY)
            }
        }
    }
}
