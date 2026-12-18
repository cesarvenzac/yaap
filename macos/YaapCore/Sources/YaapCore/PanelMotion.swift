import CoreGraphics
import Foundation

/// The throw's spring (design/README.md, Motion): critically damped, so it
/// never bounces, and starting at your hand's speed, so the panel carries on
/// the way you sent it. Solved exactly, so any frame rate lands the same.
public struct ThrowSpring: Sendable {
    public static let response = 0.32

    /// Where it starts, from its target, and how fast it's going there
    /// (points, points a second).
    public let offset: CGVector
    public let velocity: CGVector
    let omega: Double

    public init(offset: CGVector, velocity: CGVector, response: Double = ThrowSpring.response) {
        let omega = 2 * Double.pi / response
        self.omega = omega
        self.offset = offset
        // Never faster toward the target than lands without overshooting it:
        // a critically damped spring passes its target only if it heads there
        // faster than omega × the distance.
        func capped(_ e: CGFloat, _ v: CGFloat) -> CGFloat {
            let e = Double(e), v = Double(v)
            guard e * v < 0, abs(v) > omega * abs(e) else { return CGFloat(v) }
            return CGFloat(-omega * e)
        }
        self.velocity = CGVector(dx: capped(offset.dx, velocity.dx), dy: capped(offset.dy, velocity.dy))
    }

    /// The offset from the target `time` seconds in.
    public func offset(at time: Double) -> CGVector {
        CGVector(dx: axis(offset.dx, velocity.dx, time).position, dy: axis(offset.dy, velocity.dy, time).position)
    }

    /// The speed `time` seconds in.
    public func velocity(at time: Double) -> CGVector {
        CGVector(dx: axis(offset.dx, velocity.dx, time).velocity, dy: axis(offset.dy, velocity.dy, time).velocity)
    }

    /// Within half a point of its target and nearly still: it has landed.
    public func isSettled(at time: Double) -> Bool {
        let offset = offset(at: time), velocity = velocity(at: time)
        return hypot(offset.dx, offset.dy) < 0.5 && hypot(velocity.dx, velocity.dy) < 10
    }

    /// x(t) = (a + b t) e^(−ωt), with a the starting offset and b = v₀ + ω a.
    private func axis(_ start: CGFloat, _ speed: CGFloat, _ time: Double) -> (position: CGFloat, velocity: CGFloat) {
        let a = Double(start), b = Double(speed) + omega * Double(start)
        let decay = exp(-omega * time)
        return (CGFloat((a + b * time) * decay), CGFloat((b - omega * (a + b * time)) * decay))
    }
}

/// A cubic Bézier timing curve, for motion Yaap drives frame by frame.
public struct MotionCurve: Sendable {
    /// Yaap's one curve, `cubic-bezier(0.23, 1, 0.32, 1)` (design/README.md,
    /// Motion).
    public static let yaap = MotionCurve(0.23, 1, 0.32, 1)

    let x1: Double, y1: Double, x2: Double, y2: Double

    public init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
        (self.x1, self.y1, self.x2, self.y2) = (x1, y1, x2, y2)
    }

    /// How far along the motion is (0 to 1) when `progress` of its time has
    /// passed.
    public func value(at progress: Double) -> Double {
        let x = min(max(progress, 0), 1)
        if x == 0 || x == 1 { return x }
        return Self.point(solve(x), y1, y2)
    }

    /// The curve's parameter where its x is `x`: Newton's method, then halving
    /// if that strays.
    private func solve(_ x: Double) -> Double {
        var t = x
        for _ in 0..<8 {
            let error = Self.point(t, x1, x2) - x
            if abs(error) < 1e-7 { return t }
            let slope = Self.slope(t, x1, x2)
            if abs(slope) < 1e-7 { break }
            t -= error / slope
            if t < 0 || t > 1 { break }
        }
        var low = 0.0, high = 1.0
        t = x
        for _ in 0..<60 {
            if Self.point(t, x1, x2) < x { low = t } else { high = t }
            t = (low + high) / 2
        }
        return t
    }

    private static func point(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t
    }

    private static func slope(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * p1 + 6 * u * t * (p2 - p1) + 3 * t * t * (1 - p2)
    }
}
