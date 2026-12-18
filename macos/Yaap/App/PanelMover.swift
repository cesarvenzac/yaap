import AppKit
import YaapCore

/// Moves and fades the panel's window frame by frame (design/README.md,
/// Motion), instead of the system's window animations:
/// - It owns where the panel's edge at its corner is: its left edge, and its
///   top edge (a top corner) or bottom edge. `resize` changes only the
///   height, so a card arriving mid-move never undoes the move.
/// - It runs on a timer on the main queue, so it behaves the same in the
///   tests, where the system's window animations never finish.
@MainActor
final class PanelMover {
    private let window: NSWindow
    /// The panel's left edge, and its top or bottom edge.
    private(set) var anchor: CGPoint
    /// Whether `anchor.y` is the panel's top edge.
    private(set) var fromTop: Bool

    private enum Motion {
        case curve(from: CGPoint, to: CGPoint, start: TimeInterval, duration: TimeInterval)
        case spring(ThrowSpring, to: CGPoint, start: TimeInterval)
    }

    private struct Fade {
        let from: CGFloat
        let to: CGFloat
        let start: TimeInterval
        let duration: TimeInterval
        let then: (() -> Void)?
    }

    private var motion: Motion?
    private var landed: (() -> Void)?
    private var fade: Fade?
    private var timer: DispatchSourceTimer?

    init(window: NSWindow, fromTop: Bool) {
        self.window = window
        self.fromTop = fromTop
        anchor = Self.anchor(of: window.frame, fromTop: fromTop)
    }

    var isMoving: Bool { motion != nil }

    /// Puts the panel at `frame` at once, ending any move.
    func place(_ frame: NSRect, fromTop: Bool) {
        motion = nil
        landed = nil
        self.fromTop = fromTop
        anchor = Self.anchor(of: frame, fromTop: fromTop)
        window.setFrame(frame, display: true)
        stopIfIdle()
    }

    /// A new height for the content, keeping the edge at its corner (and the
    /// move, if one is under way).
    func resize(toHeight height: CGFloat) {
        var frame = window.frame
        frame.size.height = height
        frame.origin = origin(for: anchor, height: height)
        window.setFrame(frame, display: true)
        window.invalidateShadow()
    }

    /// Slides to `frame` along Yaap's curve.
    func slide(to frame: NSRect, fromTop: Bool, duration: TimeInterval = 0.22, then: (() -> Void)? = nil) {
        rebase(fromTop: fromTop)
        motion = .curve(from: anchor, to: Self.anchor(of: frame, fromTop: fromTop), start: CACurrentMediaTime(), duration: duration)
        landed = then
        run()
    }

    /// Throws it to `frame`, starting at `velocity` (points a second).
    func throwTo(_ frame: NSRect, fromTop: Bool, velocity: CGVector, then: (() -> Void)? = nil) {
        rebase(fromTop: fromTop)
        let target = Self.anchor(of: frame, fromTop: fromTop)
        let spring = ThrowSpring(offset: CGVector(dx: anchor.x - target.x, dy: anchor.y - target.y), velocity: velocity)
        motion = .spring(spring, to: target, start: CACurrentMediaTime())
        landed = then
        run()
    }

    /// Stops where it is: you grabbed it mid-flight.
    func stop() {
        motion = nil
        landed = nil
        stopIfIdle()
    }

    /// Fades the window to `alpha` along Yaap's curve. A new fade replaces
    /// the one under way, which then never calls its `then`.
    func fade(to alpha: CGFloat, duration: TimeInterval, then: (() -> Void)? = nil) {
        fade = Fade(from: window.alphaValue, to: alpha, start: CACurrentMediaTime(), duration: duration, then: then)
        run()
    }

    /// Ends any fade at once, without calling its `then`.
    func stopFading() {
        fade = nil
        stopIfIdle()
    }

    // MARK: Frames

    private func run() {
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(8), leeway: .milliseconds(1))
        // Holds on to the mover until it's idle: a fade or move that has
        // started always finishes.
        timer.setEventHandler {
            MainActor.assumeIsolated { self.step() }
        }
        self.timer = timer
        timer.resume()
    }

    private func stopIfIdle() {
        guard motion == nil, fade == nil else { return }
        timer?.cancel()
        timer = nil
    }

    private func step() {
        let now = CACurrentMediaTime()
        if let motion {
            switch motion {
            case let .curve(from, to, start, duration):
                let progress = duration > 0 ? (now - start) / duration : 1
                let eased = CGFloat(MotionCurve.yaap.value(at: progress))
                anchor = CGPoint(x: from.x + (to.x - from.x) * eased, y: from.y + (to.y - from.y) * eased)
                if progress >= 1 { finishMotion(at: to) }
            case let .spring(spring, to, start):
                let offset = spring.offset(at: now - start)
                anchor = CGPoint(x: to.x + offset.dx, y: to.y + offset.dy)
                if spring.isSettled(at: now - start) { finishMotion(at: to) }
            }
            window.setFrameOrigin(origin(for: anchor, height: window.frame.height))
        }
        if let fade {
            let progress = fade.duration > 0 ? (now - fade.start) / fade.duration : 1
            window.alphaValue = fade.from + (fade.to - fade.from) * CGFloat(MotionCurve.yaap.value(at: progress))
            if progress >= 1 {
                self.fade = nil
                fade.then?()
            }
        }
        stopIfIdle()
    }

    private func finishMotion(at target: CGPoint) {
        anchor = target
        motion = nil
        let landed = self.landed
        self.landed = nil
        // After this frame's position is set.
        DispatchQueue.main.async { MainActor.assumeIsolated { landed?() } }
    }

    /// Measures the anchor from the top or the bottom edge from now on.
    private func rebase(fromTop: Bool) {
        guard fromTop != self.fromTop else { return }
        self.fromTop = fromTop
        anchor = Self.anchor(of: window.frame, fromTop: fromTop)
    }

    private func origin(for anchor: CGPoint, height: CGFloat) -> CGPoint {
        CGPoint(x: anchor.x, y: fromTop ? anchor.y - height : anchor.y)
    }

    static func anchor(of frame: NSRect, fromTop: Bool) -> CGPoint {
        CGPoint(x: frame.minX, y: fromTop ? frame.maxY : frame.minY)
    }
}
