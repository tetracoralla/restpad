import CoreGraphics
import Foundation

public enum StickKinematics {
    /// Converts DualSense analog stick coordinates (`x` right+, `y` up+) into CoreGraphics
    /// screen-space cursor deltas (`dx` right+, `dy` down+) using a dual-zone non-linear curve
    /// and click-stabilization jitter lock.
    public static func computeCursorDelta(
        x: Double,
        y: Double,
        deadzone: Double,
        maxPxPerTick: Double,
        stabilizing: Bool
    ) -> (dx: Double, dy: Double) {
        let clampedDeadzone = min(max(deadzone, 0.01), 0.45)
        let r = hypot(x, y)
        guard r > clampedDeadzone else {
            return (0, 0)
        }

        // Freeze involuntary thumb tremor during click press while preserving deliberate drags.
        if stabilizing && r < 0.35 {
            return (0, 0)
        }

        let t = min(1.0, (r - clampedDeadzone) / max(0.01, 1.0 - clampedDeadzone))
        // Dual-zone curve: fine pixel micro-aim at low deflection, brisk cross-screen sweep near rim.
        let gain = 0.20 * t + 0.80 * pow(t, 2.35)

        let magnitude = gain * maxPxPerTick
        let ux = x / r
        let uy = -y / r // GCController +Y is up; CoreGraphics screen +Y is down.
        return (ux * magnitude, uy * magnitude)
    }

    /// Computes continuous pixel-unit scroll deltas from the right thumbstick.
    public static func computeScrollDelta(
        x: Double,
        y: Double,
        deadzone: Double,
        maxPxPerTick: Double,
        invert: Bool
    ) -> (dx: Double, dy: Double) {
        let clampedDeadzone = min(max(deadzone, 0.02), 0.45)
        let r = hypot(x, y)
        guard r > clampedDeadzone else {
            return (0, 0)
        }
        let t = min(1.0, (r - clampedDeadzone) / max(0.01, 1.0 - clampedDeadzone))
        let gain = 0.25 * t + 0.75 * pow(t, 2.1)
        let sign = invert ? -1.0 : 1.0
        let mag = gain * maxPxPerTick
        // On macOS pixel scroll events (with default Natural Scrolling active in WindowServer),
        // wheel1 > 0 shifts content up (panning down) and wheel2 < 0 shifts content right (panning left).
        // Because stick +Y is UP while stick +X is RIGHT, dy = -y and dx = +x align both axes to unified
        // 2D natural panning: stick DOWN -> canvas UP, stick LEFT -> canvas RIGHT, and invert flips both.
        let dy = -(y / r) * mag * sign
        let dx = (x / r) * mag * sign
        return (dx, dy)
    }

    /// Computes continuous trackpad-magnify deltas from the scroll stick Y-axis.
    /// Pushing UP (`+Y`) always zooms in (`+`), pulling DOWN (`-Y`) always zooms out (`-`),
    /// independent of `invertScroll`.
    public static func computeStickZoomDelta(
        y: Double,
        deadzone: Double,
        scrollSpeed: Double
    ) -> Double {
        let clampedDZ = min(max(deadzone, 0.10), 0.45)
        guard abs(y) > clampedDZ else {
            return 0
        }
        let t = min(1.0, (abs(y) - clampedDZ) / max(0.01, 1.0 - clampedDZ))
        let gain = 0.20 * t + 0.80 * pow(t, 2.2)
        let maxStep = 0.016 * (0.55 + 0.90 * scrollSpeed)
        return (y > 0 ? 1.0 : -1.0) * gain * maxStep
    }

    /// Computes vertical `⌘` + scroll-wheel deltas from the scroll stick Y-axis.
    /// Pushing UP (`+Y`) produces positive `wheel1` (zoom in) and pulling DOWN (`-Y`) produces negative `wheel1` (zoom out),
    /// independent of `invertScroll`.
    public static func computeCommandWheelDelta(
        y: Double,
        deadzone: Double,
        maxPxPerTick: Double
    ) -> Double {
        let clampedDZ = min(max(deadzone, 0.10), 0.45)
        guard abs(y) > clampedDZ else {
            return 0
        }
        let t = min(1.0, (abs(y) - clampedDZ) / max(0.01, 1.0 - clampedDZ))
        let gain = 0.25 * t + 0.75 * pow(t, 2.1)
        return (y > 0 ? 1.0 : -1.0) * gain * maxPxPerTick
    }
}

/// Accumulates sub-pixel deltas across high-frequency 120Hz ticks so slow micro-aim never stalls.
public struct SubpixelAccumulator: Sendable, Equatable {
    private var remX: Double = 0
    private var remY: Double = 0

    public init() {}

    public mutating func step(dx: Double, dy: Double) -> (ix: Int32, iy: Int32) {
        remX += dx
        remY += dy
        let ix = Int32(remX.rounded(.towardZero))
        let iy = Int32(remY.rounded(.towardZero))
        remX -= Double(ix)
        remY -= Double(iy)
        return (ix, iy)
    }

    public mutating func reset() {
        remX = 0
        remY = 0
    }
}

/// Converts absolute DualSense touchpad samples into smooth relative cursor deltas while
/// suppressing any initial jump on touch-down.
public struct TouchpadTracker: Sendable, Equatable {
    private var wasTouching: Bool = false
    private var lastX: Double = 0
    private var lastY: Double = 0

    public init() {}

    public mutating func update(
        isTouching: Bool,
        x: Double,
        y: Double,
        gainPx: Double
    ) -> (dx: Double, dy: Double) {
        guard isTouching else {
            wasTouching = false
            return (0, 0)
        }
        if !wasTouching {
            wasTouching = true
            lastX = x
            lastY = y
            return (0, 0)
        }

        let rawDX = x - lastX
        let rawDY = y - lastY
        lastX = x
        lastY = y

        // Guard against single-frame touch swap spikes when a second finger lands.
        if hypot(rawDX, rawDY) > 0.45 {
            return (0, 0)
        }
        return (rawDX * gainPx, -rawDY * gainPx)
    }

    public mutating func reset() {
        wasTouching = false
        lastX = 0
        lastY = 0
    }
}
