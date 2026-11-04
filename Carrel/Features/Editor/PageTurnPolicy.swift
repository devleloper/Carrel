import CoreGraphics

/// A turn to a neighboring page, asked for by the View menu, a swipe under Reduce Motion or VoiceOver.
enum PageTurn: Equatable {
    case next
    case previous
}

/// When a finger may turn the page of a notebook that turns pages. Pure, so it is tested without UIKit.
///
/// Apple Pencil always writes and never turns a page: its touches never reach the turning gestures, and no page turns
/// while a stroke is in progress. A finger turns the page while fingers do not draw. When they do, a swipe could not be
/// told apart from a stroke, so only a swipe that starts in a narrow zone along the left and right edges turns the
/// page, and a finger there does not draw.
struct PageTurnPolicy: Equatable {
    /// Width of the zones along the outer edges where a finger turns the page while fingers draw. About as wide as a
    /// fingertip, so it takes little of the page away from writing by finger.
    static let edgeZoneWidth: CGFloat = 24

    var fingersDraw: Bool
    /// Zoom of the page on screen relative to fitting its width, including a pinch in progress.
    var zoom: CGFloat
    /// Whether a tool is on the page, from the first point of a stroke to its last.
    var isDrawing: Bool

    /// Swipes turn the page only while it is at or below fit width; zoomed in, a drag pans the page instead.
    var allowsSwipes: Bool {
        !isDrawing && zoom <= 1.001
    }

    /// Whether a swipe that starts `x` points from the left edge of a surface `width` points wide may turn the page.
    func allowsSwipe(startingAt x: CGFloat, width: CGFloat) -> Bool {
        guard allowsSwipes else {
            return false
        }
        return !fingersDraw || Self.isInEdgeZone(x, width: width)
    }

    static func isInEdgeZone(_ x: CGFloat, width: CGFloat) -> Bool {
        x <= edgeZoneWidth || x >= width - edgeZoneWidth
    }

    /// A drag that moves more sideways than up or down turns the page; any other drag scrolls the page.
    static func isTurn(translation: CGPoint) -> Bool {
        abs(translation.x) > abs(translation.y)
    }

    /// The turn a finished swipe asks for when pages cross-fade instead of curling: a swipe that would carry the page
    /// across at least a quarter of the surface, counting its momentum. A swipe to the left goes to the next page.
    static func turn(forSwipe translation: CGPoint, velocity: CGPoint, width: CGFloat) -> PageTurn? {
        let projected = translation.x + velocity.x * 0.2
        guard isTurn(translation: translation), abs(projected) >= width / 4 else {
            return nil
        }
        return projected < 0 ? .next : .previous
    }
}
