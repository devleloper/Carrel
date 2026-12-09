import CoreGraphics
import Foundation
import NotebookData
import NotebookDomain
import Testing

@testable import Carrel

@MainActor
struct ImagePlacementGeometryTests {
    private let frame = PageRect(x: 100, y: 100, width: 200, height: 100)
    private let assetID = AssetID(rawValue: String(repeating: "ab", count: 32))

    @Test func aTurnedImageIsHitWhereItLiesOnThePage() {
        // A quarter turn stands the 200 × 100 image upright around its center at (200, 150).
        let quarter = Double.pi / 2

        #expect(ImagePlacementGeometry.contains(CGPoint(x: 200, y: 230), in: frame, rotation: quarter))
        #expect(!ImagePlacementGeometry.contains(CGPoint(x: 290, y: 150), in: frame, rotation: quarter))
        #expect(ImagePlacementGeometry.contains(CGPoint(x: 290, y: 150), in: frame, rotation: 0))
    }

    @Test func theImageOnTopIsTheOneHit() throws {
        let assetID = try #require(assetID)
        let below = ImagePlacement(assetID: assetID, frame: frame)
        let above = ImagePlacement(assetID: assetID, frame: PageRect(x: 150, y: 120, width: 40, height: 40))

        let hit = ImagePlacementGeometry.placement(at: CGPoint(x: 160, y: 130), among: [below, above])

        #expect(hit == above)
        #expect(ImagePlacementGeometry.placement(at: CGPoint(x: 110, y: 110), among: [below, above]) == below)
        #expect(ImagePlacementGeometry.placement(at: CGPoint(x: 10, y: 10), among: [below, above]) == nil)
    }

    @Test func cornersTurnClockwiseWithTheImage() {
        let corners = ImagePlacementGeometry.corners(of: frame, rotation: .pi / 2)

        // The top left corner of the image swings to the top right of where it stands.
        #expect(abs(corners[0].x - 250) < 0.001)
        #expect(abs(corners[0].y - 50) < 0.001)
    }

    @Test func aNewImageFitsInHalfThePageAndKeepsItsProportions() {
        let page = PageSize.a4

        let wide = ImagePlacementGeometry.initialFrame(
            pixelWidth: 4000,
            pixelHeight: 1000,
            pageSize: page,
            center: CGPoint(x: 300, y: 400)
        )
        let tall = ImagePlacementGeometry.initialFrame(
            pixelWidth: 1000,
            pixelHeight: 4000,
            pageSize: page,
            center: CGPoint(x: 300, y: 400)
        )

        #expect(abs(wide.width - page.width / 2) < 0.001)
        #expect(abs(wide.width / wide.height - 4) < 0.001)
        #expect(abs(tall.height - page.height / 2) < 0.001)
        #expect(abs(tall.height / tall.width - 4) < 0.001)
        #expect(wide.center == CGPoint(x: 300, y: 400))
    }

    @Test func aSmallImageIsPlacedAtTheSizeOfItsPixels() {
        let frame = ImagePlacementGeometry.initialFrame(
            pixelWidth: 64,
            pixelHeight: 32,
            pageSize: .a4,
            center: CGPoint(x: 300, y: 400)
        )

        #expect(frame.width == 64)
        #expect(frame.height == 32)
    }

    @Test func anImageKeepsItsCenterOnThePage() {
        let moved = PageRect(x: -500, y: 2000, width: 200, height: 100)

        let clamped = ImagePlacementGeometry.clamped(moved, to: .a4)

        #expect(clamped.center == CGPoint(x: 0, y: PageSize.a4.height))
    }

    @Test func scalingStopsAtTheSmallestSize() {
        let scaled = ImagePlacementGeometry.scaled(frame, by: 0.01, pageSize: .a4)

        #expect(abs(scaled.height - ImagePlacementGeometry.minimumSide) < 0.001)
        #expect(abs(scaled.width - 2 * ImagePlacementGeometry.minimumSide) < 0.001)
        #expect(scaled.center == frame.center)
    }

    @Test func aTurnCloseToAQuarterTurnSnapsToIt() {
        let near = ImagePlacementGeometry.snapped(rotation: .pi / 2 + 0.05)
        let far = ImagePlacementGeometry.snapped(rotation: .pi / 2 + 0.3)

        #expect(near.didSnap)
        #expect(near.rotation == .pi / 2)
        #expect(!far.didSnap)
        #expect(far.rotation == .pi / 2 + 0.3)
    }

    @Test func aDraggedImageSnapsToTheMiddleOfThePage() {
        let page = PageSize(width: 600, height: 800)
        let nearMiddle = PageRect(x: 205, y: 100, width: 200, height: 100)

        let snapped = ImagePlacementGeometry.snapped(nearMiddle, to: page, tolerance: 8)
        let away = ImagePlacementGeometry.snapped(frame, to: page, tolerance: 8)

        #expect(snapped.didSnap)
        #expect(snapped.frame.center.x == 300)
        #expect(snapped.frame.center.y == 150)
        #expect(!away.didSnap)
    }

    @Test func decodedSizesAreRoundedUpToAPowerOfTwo() {
        #expect(DecodedImages.bucket(for: 10, largest: 4096) == 64)
        #expect(DecodedImages.bucket(for: 300, largest: 4096) == 512)
        #expect(DecodedImages.bucket(for: 9000, largest: 4096) == 4096)
    }
}
