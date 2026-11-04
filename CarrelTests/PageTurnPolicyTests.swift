import CoreGraphics
import Testing

@testable import Carrel

@MainActor
struct PageTurnPolicyTests {
    private let width: CGFloat = 1032

    @Test func withPencilOnlyDrawingAFingerTurnsThePageFromAnywhere() {
        let policy = PageTurnPolicy(fingersDraw: false, zoom: 1, isDrawing: false)

        #expect(policy.allowsSwipe(startingAt: width / 2, width: width))
        #expect(policy.allowsSwipe(startingAt: 4, width: width))
    }

    @Test func whileFingersDrawOnlyTheOuterEdgesTurnThePage() {
        let policy = PageTurnPolicy(fingersDraw: true, zoom: 1, isDrawing: false)

        #expect(policy.allowsSwipe(startingAt: 10, width: width))
        #expect(policy.allowsSwipe(startingAt: width - 10, width: width))
        #expect(!policy.allowsSwipe(startingAt: PageTurnPolicy.edgeZoneWidth + 1, width: width))
        #expect(!policy.allowsSwipe(startingAt: width / 2, width: width))
    }

    @Test func aZoomedInPagePansInsteadOfTurning() {
        #expect(!PageTurnPolicy(fingersDraw: false, zoom: 1.5, isDrawing: false).allowsSwipes)
        #expect(!PageTurnPolicy(fingersDraw: false, zoom: 1.02, isDrawing: false).allowsSwipes)
        #expect(PageTurnPolicy(fingersDraw: false, zoom: 1, isDrawing: false).allowsSwipes)
        #expect(PageTurnPolicy(fingersDraw: false, zoom: 0.5, isDrawing: false).allowsSwipes)
    }

    @Test func noPageTurnsWhileAStrokeIsInProgress() {
        let policy = PageTurnPolicy(fingersDraw: false, zoom: 1, isDrawing: true)

        #expect(!policy.allowsSwipes)
        #expect(!policy.allowsSwipe(startingAt: 4, width: width))
    }

    @Test func aDragUpOrDownScrollsThePageAndASidewaysOneTurnsIt() {
        #expect(PageTurnPolicy.isTurn(translation: CGPoint(x: -40, y: 12)))
        #expect(!PageTurnPolicy.isTurn(translation: CGPoint(x: 12, y: -40)))
        #expect(!PageTurnPolicy.isTurn(translation: CGPoint(x: 20, y: 20)))
    }

    @Test func aCrossFadingSwipeGoesForwardToTheLeftAndBackToTheRight() {
        let zero = CGPoint.zero

        #expect(PageTurnPolicy.turn(forSwipe: CGPoint(x: -300, y: 10), velocity: zero, width: width) == .next)
        #expect(PageTurnPolicy.turn(forSwipe: CGPoint(x: 300, y: 10), velocity: zero, width: width) == .previous)
        #expect(PageTurnPolicy.turn(forSwipe: CGPoint(x: -60, y: 0), velocity: zero, width: width) == nil)
        #expect(
            PageTurnPolicy.turn(forSwipe: CGPoint(x: -60, y: 0), velocity: CGPoint(x: -1500, y: 0), width: width)
                == .next
        )
        #expect(PageTurnPolicy.turn(forSwipe: CGPoint(x: -300, y: 400), velocity: zero, width: width) == nil)
    }
}
