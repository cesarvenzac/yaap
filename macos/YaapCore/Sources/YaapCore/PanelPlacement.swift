import CoreGraphics
import Foundation

/// A corner of a screen, where the panel sits (design/README.md, "Where the
/// panel sits").
public enum PanelCorner: String, CaseIterable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight

    public var isTop: Bool { self == .topLeft || self == .topRight }
    public var isLeft: Bool { self == .topLeft || self == .bottomLeft }

    /// "Top right", for the settings window and VoiceOver.
    public var name: String {
        switch self {
        case .topLeft: "Top left"
        case .topRight: "Top right"
        case .bottomLeft: "Bottom left"
        case .bottomRight: "Bottom right"
        }
    }

    public static let standard = PanelCorner.topRight
}

/// A side of a screen the panel can tuck into.
public enum PanelEdge: String, Sendable {
    case left, right
}

/// Where the panel goes when you let go of it.
public enum PanelRelease: Equatable, Sendable {
    /// To this corner of `screens[screen]`.
    case corner(PanelCorner, screen: Int)
    /// Tucked into this edge of `screens[screen]`, its tab's middle at
    /// `centerY`.
    case tuck(PanelEdge, screen: Int, centerY: CGFloat)
}

/// Where the panel's window goes, in AppKit screen coordinates (y up).
public enum PanelPlacement {
    /// The gap between the panel and the screen's edges.
    public static let margin: CGFloat = 16

    /// How far a throw carries: your hand's speed over this many seconds.
    /// iOS's normal deceleration, 0.998 a millisecond, projects
    /// 0.998 / (1 − 0.998) / 1000 = 0.499 s ahead.
    public static let carry: CGFloat = 0.5
    /// What shows of a tucked panel: its tab.
    public static let tabWidth: CGFloat = 22
    public static let tabHeight: CGFloat = 64

    /// The panel's height for content of `height`: never taller than the
    /// screen allows.
    public static func height(_ height: CGFloat, within visible: CGRect, margin: CGFloat = margin) -> CGFloat {
        min(height, max(0, visible.height - 2 * margin))
    }

    /// The panel's frame in `corner` of `visible` (a screen's visible frame).
    public static func frame(size: CGSize, corner: PanelCorner, in visible: CGRect, margin: CGFloat = margin) -> CGRect {
        let height = Self.height(size.height, within: visible, margin: margin)
        let x = corner.isLeft ? visible.minX + margin : visible.maxX - margin - size.width
        let y = corner.isTop ? visible.maxY - margin - height : visible.minY + margin
        return CGRect(x: x, y: y, width: size.width, height: height)
    }

    /// The corner nearest the panel's centre.
    public static func nearestCorner(to frame: CGRect, in visible: CGRect) -> PanelCorner {
        nearestCorner(to: CGPoint(x: frame.midX, y: frame.midY), in: visible)
    }

    /// The corner of `visible` nearest `point`.
    public static func nearestCorner(to point: CGPoint, in visible: CGRect) -> PanelCorner {
        let left = point.x < visible.midX
        let top = point.y >= visible.midY
        switch (top, left) {
        case (true, true): return .topLeft
        case (true, false): return .topRight
        case (false, true): return .bottomLeft
        case (false, false): return .bottomRight
        }
    }

    /// The frame for a new content height: it grows away from its corner. At
    /// the top the top edge stays put; at the bottom, the bottom edge. Never
    /// taller than the screen allows.
    public static func resized(_ frame: CGRect, toHeight height: CGFloat, corner: PanelCorner, within visible: CGRect, margin: CGFloat = margin) -> CGRect {
        let height = Self.height(height, within: visible, margin: margin)
        let y = corner.isTop ? frame.maxY - height : frame.minY
        return CGRect(x: frame.minX, y: y, width: frame.width, height: height)
    }

    /// Where the panel goes when you let go of it at `frame`, moving at
    /// `velocity` (points a second), among `screens` (their visible frames)
    /// (design/README.md, "Where the panel sits"):
    /// - It carries on for `carry` seconds; the corner nearest where it would
    ///   come to rest wins, on whichever screen that is.
    /// - Past the left or right edge of its screen, with no screen beside it
    ///   there, it tucks into that edge.
    public static func release(_ frame: CGRect, velocity: CGVector, screens: [CGRect]) -> PanelRelease {
        precondition(!screens.isEmpty, "no screen to put the panel on")
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let rest = CGPoint(x: center.x + velocity.dx * carry, y: center.y + velocity.dy * carry)
        if let index = screens.firstIndex(where: { $0.contains(rest) }) {
            return .corner(nearestCorner(to: rest, in: screens[index]), screen: index)
        }
        let home = nearest(to: center, among: screens)
        let visible = screens[home]
        guard rest.x > visible.maxX || rest.x < visible.minX else {
            return .corner(nearestCorner(to: rest, in: visible), screen: home)
        }
        // Past a side: onto a screen beyond it, if there is one; it tucks
        // only into an edge with nothing beyond.
        let right = rest.x > visible.maxX
        let beside = screens.indices.filter { index in
            let screen = screens[index]
            let beyond = right ? screen.minX >= visible.maxX - 1 : screen.maxX <= visible.minX + 1
            return index != home && beyond && screen.maxY > visible.minY && screen.minY < visible.maxY
        }
        if let next = beside.min(by: { distance(rest, screens[$0]) < distance(rest, screens[$1]) }) {
            return .corner(nearestCorner(to: rest, in: screens[next]), screen: next)
        }
        let half = tabHeight / 2 + margin
        let y = min(max(rest.y, visible.minY + half), visible.maxY - half)
        return .tuck(right ? .right : .left, screen: home, centerY: y)
    }

    /// The panel tucked into `edge` of `visible`: only its tab's width shows,
    /// the tab's middle (the panel's) at `centerY`.
    public static func tucked(size: CGSize, edge: PanelEdge, centerY: CGFloat, in visible: CGRect) -> CGRect {
        let x = edge == .right ? visible.maxX - tabWidth : visible.minX + tabWidth - size.width
        return CGRect(x: x, y: centerY - size.height / 2, width: size.width, height: size.height)
    }

    /// The screen containing `point`, or the closest one.
    static func nearest(to point: CGPoint, among screens: [CGRect]) -> Int {
        screens.indices.min { distance(point, screens[$0]) < distance(point, screens[$1]) } ?? 0
    }

    /// 0 inside `rect`.
    static func distance(_ point: CGPoint, _ rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }
}
