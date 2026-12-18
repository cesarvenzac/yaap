import CoreGraphics
import Foundation
import Testing
@testable import YaapCore

/// Throwing and tucking the panel, and the motion Yaap drives itself
/// (design/README.md, "Where the panel sits" and Motion).
@Suite("Throwing the panel")
struct PanelThrowTests {
    // A 1440 x 875 visible frame above a 25 pt Dock, as AppKit gives it (y up).
    let visible = CGRect(x: 0, y: 25, width: 1440, height: 875)
    let size = CGSize(width: 420, height: 300)

    /// The panel with its centre at (x, y).
    func panel(_ x: CGFloat, _ y: CGFloat) -> CGRect {
        CGRect(x: x - 210, y: y - 150, width: 420, height: 300)
    }

    @Test("let go gently, and it goes to the nearest corner")
    func gentle() {
        #expect(PanelPlacement.release(panel(1100, 700), velocity: .zero, screens: [visible]) == .corner(.topRight, screen: 0))
        #expect(PanelPlacement.release(panel(300, 300), velocity: CGVector(dx: 20, dy: -20), screens: [visible]) == .corner(.bottomLeft, screen: 0))
    }

    @Test("a flick is enough: it goes where it was heading, not where it was let go")
    func flick() {
        // Let go in the top-right quarter, flicked toward the bottom left.
        #expect(PanelPlacement.release(panel(800, 500), velocity: CGVector(dx: -1200, dy: -900), screens: [visible]) == .corner(.bottomLeft, screen: 0))
        // From the top-left corner, flicked right: the top-right corner.
        #expect(PanelPlacement.release(panel(226, 734), velocity: CGVector(dx: 2000, dy: 0), screens: [visible]) == .corner(.topRight, screen: 0))
    }

    @Test("past a side with no screen beyond it, it tucks in at that height")
    func tucks() {
        // Dragged half off the right edge and let go.
        #expect(PanelPlacement.release(panel(1460, 400), velocity: .zero, screens: [visible]) == .tuck(.right, screen: 0, centerY: 400))
        // Flicked hard to the left from the middle.
        #expect(PanelPlacement.release(panel(700, 500), velocity: CGVector(dx: -3000, dy: 0), screens: [visible]) == .tuck(.left, screen: 0, centerY: 500))
        // The tab stays on screen, below the top and above the Dock.
        #expect(PanelPlacement.release(panel(1460, 2000), velocity: .zero, screens: [visible]) == .tuck(.right, screen: 0, centerY: 900 - 16 - 32))
        #expect(PanelPlacement.release(panel(1460, -500), velocity: .zero, screens: [visible]) == .tuck(.right, screen: 0, centerY: 25 + 16 + 32))
    }

    @Test("past the top or bottom, it doesn't tuck: it goes to that corner")
    func topAndBottom() {
        #expect(PanelPlacement.release(panel(1000, 880), velocity: CGVector(dx: 0, dy: 3000), screens: [visible]) == .corner(.topRight, screen: 0))
        #expect(PanelPlacement.release(panel(300, 200), velocity: CGVector(dx: 0, dy: -3000), screens: [visible]) == .corner(.bottomLeft, screen: 0))
    }

    @Test("with a screen beside it, it goes onto that screen instead of tucking")
    func otherScreen() {
        let right = CGRect(x: 1440, y: 0, width: 1920, height: 1055)
        let screens = [visible, right]
        #expect(PanelPlacement.release(panel(1300, 600), velocity: CGVector(dx: 1000, dy: 0), screens: screens) == .corner(.topLeft, screen: 1))
        #expect(PanelPlacement.release(panel(1300, 600), velocity: CGVector(dx: 6000, dy: 0), screens: screens) == .corner(.topRight, screen: 1))
        // Thrown past the far edge of the second screen: tucked there.
        #expect(PanelPlacement.release(panel(3300, 600), velocity: CGVector(dx: 1000, dy: 0), screens: screens) == .tuck(.right, screen: 1, centerY: 600))
        // The left edge of the first screen has nothing beyond it.
        #expect(PanelPlacement.release(panel(100, 600), velocity: CGVector(dx: -1000, dy: 0), screens: screens) == .tuck(.left, screen: 0, centerY: 600))
    }

    @Test("tucked, only the tab shows")
    func tuckedFrame() {
        let right = PanelPlacement.tucked(size: size, edge: .right, centerY: 400, in: visible)
        #expect(right.minX == visible.maxX - PanelPlacement.tabWidth)
        #expect(right.midY == 400)
        #expect(right.size == size)
        let left = PanelPlacement.tucked(size: size, edge: .left, centerY: 400, in: visible)
        #expect(left.maxX == visible.minX + PanelPlacement.tabWidth)
        #expect(left.midY == 400)
    }
}

@Suite("Motion")
struct MotionTests {
    @Test("the throw's spring starts where and as fast as you let go")
    func springStart() {
        let spring = ThrowSpring(offset: CGVector(dx: -400, dy: 300), velocity: CGVector(dx: 1000, dy: -500))
        #expect(spring.offset(at: 0) == CGVector(dx: -400, dy: 300))
        let v = spring.velocity(at: 0)
        #expect(abs(v.dx - 1000) < 0.001 && abs(v.dy + 500) < 0.001)
    }

    @Test("it lands without passing its target, however hard you throw")
    func noBounce() {
        for speed in [0.0, 800, 3000, 20000] {
            let spring = ThrowSpring(offset: CGVector(dx: -300, dy: 0), velocity: CGVector(dx: speed, dy: 0))
            for step in 0...200 {
                #expect(spring.offset(at: Double(step) / 200).dx <= 0.0001, "speed \(speed), \(step)")
            }
            #expect(spring.isSettled(at: 1))
        }
        // Thrown away from its target, it comes back without passing it either.
        let back = ThrowSpring(offset: CGVector(dx: 0, dy: 100), velocity: CGVector(dx: 0, dy: 2000))
        #expect((0...200).allSatisfy { back.offset(at: Double($0) / 200).dy >= -0.0001 })
        #expect(back.isSettled(at: 1.2))
    }

    @Test("it takes about a third of a second")
    func duration() {
        let spring = ThrowSpring(offset: CGVector(dx: -600, dy: 0), velocity: .zero)
        #expect(!spring.isSettled(at: 0.2))
        #expect(spring.isSettled(at: 0.6))
    }

    @Test("Yaap's curve starts fast and eases out")
    func curve() {
        let curve = MotionCurve.yaap
        #expect(curve.value(at: 0) == 0)
        #expect(curve.value(at: 1) == 1)
        #expect(curve.value(at: -1) == 0)
        #expect(curve.value(at: 0.25) > 0.6)
        var last = 0.0
        for step in 1...100 {
            let value = curve.value(at: Double(step) / 100)
            #expect(value >= last)
            last = value
        }
        // A straight line stays straight.
        #expect(abs(MotionCurve(0.25, 0.25, 0.75, 0.75).value(at: 0.4) - 0.4) < 0.0001)
    }
}
