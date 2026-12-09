import Foundation
import NotebookData
import NotebookDomain
import PDFKit
import PencilKit
import Testing
import UIKit

@testable import Carrel

@MainActor
struct EditorImageTests {
    private let root = FileManager.default.temporaryDirectory.appending(
        path: "EditorImageTests-\(UUID().uuidString)",
        directoryHint: .isDirectory
    )
    private static let frame = PageRect(x: 72, y: 96, width: 240, height: 180)

    private func openSession() async throws -> (EditorSession, NotebookStore) {
        let library = try LibraryStore(
            layout: LibraryLayout(root: root),
            supportedContentVersion: InkCodec.supportedContentVersion
        )
        let notebook = try await library.createNotebook(
            title: "Biology",
            cover: Cover(preset: .navyCloth),
            paper: .standard,
            pageSize: .a4,
            folderID: nil
        )
        let store = try await library.store(for: notebook.id)
        return (await EditorSession.open(store), store)
    }

    /// A solid image in one color, encoded as a PNG, the way a screenshot arrives.
    private func png(_ color: UIColor, width: CGFloat = 320, height: CGFloat = 240) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image {
            color.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return try #require(image.pngData())
    }

    private func placeImage(
        _ color: UIColor = .red,
        in session: EditorSession,
        frame: PageRect = Self.frame
    ) async throws -> (ImagePlacement, Page.ID) {
        let page = try #require(session.pages.first)
        let image = try #require(await session.importImage(try png(color)))
        let placement = ImagePlacement(assetID: image.assetID, frame: frame)
        session.addImage(placement, to: page.id)
        await session.imageEditsSaved()
        return (placement, page.id)
    }

    private func savedPlacements(of pageID: Page.ID, in store: NotebookStore) async -> [ImagePlacement] {
        await store.manifest.pages.first { $0.id == pageID }?.imagePlacements ?? []
    }

    /// The color of the pixel at `point` of an image, as red, green and blue.
    private func color(of image: CGImage, at point: CGPoint) throws -> [UInt8] {
        var pixel: [UInt8] = [0, 0, 0, 0]
        let context = try #require(
            CGContext(
                data: &pixel,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        let origin = CGPoint(x: -point.x, y: point.y + 1 - CGFloat(image.height))
        context.draw(image, in: CGRect(origin: origin, size: CGSize(width: image.width, height: image.height)))
        return Array(pixel[0..<3])
    }

    /// A thick black line across the page at `y`, in page points.
    private func line(at y: CGFloat) -> PKDrawing {
        let points = [CGPoint(x: 20, y: y), CGPoint(x: 560, y: y)].map {
            PKStrokePoint(
                location: $0,
                timeOffset: 0,
                size: CGSize(width: 16, height: 16),
                opacity: 1,
                force: 1,
                azimuth: 0,
                altitude: .pi / 2
            )
        }
        let stroke = PKStroke(
            ink: PKInk(.monoline, color: .black),
            path: PKStrokePath(controlPoints: points, creationDate: .now),
            transform: .identity,
            mask: nil
        )
        return PKDrawing(strokes: [stroke])
    }

    private func isRed(_ rgb: [UInt8]) -> Bool {
        rgb[0] > 200 && rgb[1] < 60 && rgb[2] < 60
    }

    @Test func anInsertedImageIsShownSelectedAndSaved() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (session, store) = try await openSession()

        let (placement, pageID) = try await placeImage(in: session)

        #expect(session.pages.first?.imagePlacements == [placement])
        #expect(session.selectedImage == ImageSelection(pageID: pageID, placementID: placement.id))
        #expect(await savedPlacements(of: pageID, in: store) == [placement])
    }

    @Test func undoTakesAnInsertedImageAwayAndRedoPutsTheSameOneBack() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (session, store) = try await openSession()
        let (placement, pageID) = try await placeImage(in: session)

        session.undoManager.undo()
        await session.imageEditsSaved()

        #expect(session.pages.first?.imagePlacements.isEmpty == true)
        #expect(session.selectedImage == nil)
        #expect(await savedPlacements(of: pageID, in: store).isEmpty)
        session.undoHistoryDidChange()
        #expect(session.canRedo)

        session.undoManager.redo()
        await session.imageEditsSaved()

        #expect(await savedPlacements(of: pageID, in: store) == [placement])
        #expect(session.selectedImage?.placementID == placement.id)
    }

    @Test func movingAnImageIsOneStepThatUndoTakesBack() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (session, store) = try await openSession()
        let (placement, pageID) = try await placeImage(in: session)
        let selection = ImageSelection(pageID: pageID, placementID: placement.id)
        let moved = PageRect(x: 200, y: 300, width: 360, height: 270)

        session.setFrame(moved, rotation: .pi / 2, of: selection)
        await session.imageEditsSaved()

        #expect(await savedPlacements(of: pageID, in: store).first?.frame == moved)
        #expect(await savedPlacements(of: pageID, in: store).first?.rotation == .pi / 2)

        session.undoManager.undo()
        await session.imageEditsSaved()

        #expect(await savedPlacements(of: pageID, in: store) == [placement])
        #expect(session.pages.first?.imagePlacements == [placement])
    }

    @Test func undoPutsADeletedImageBackInItsPlaceInTheStack() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (session, store) = try await openSession()
        let (below, pageID) = try await placeImage(.red, in: session)
        let (above, _) = try await placeImage(
            .blue,
            in: session,
            frame: PageRect(x: 100, y: 120, width: 80, height: 60)
        )
        session.select(ImageSelection(pageID: pageID, placementID: below.id))

        session.deleteSelectedImage()
        await session.imageEditsSaved()

        #expect(await savedPlacements(of: pageID, in: store) == [above])
        #expect(session.selectedImage == nil)

        session.undoManager.undo()
        await session.imageEditsSaved()

        #expect(await savedPlacements(of: pageID, in: store) == [below, above])
    }

    @Test func anImageThatCannotBeSavedIsTakenBackWithItsHistory() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (session, store) = try await openSession()
        let page = try #require(session.pages.first)
        let image = try #require(await session.importImage(try png(.red)))
        try FileManager.default.removeItem(at: store.package.imageURL(for: image.assetID))

        session.addImage(ImagePlacement(assetID: image.assetID, frame: Self.frame), to: page.id)
        await session.imageEditsSaved()

        #expect(session.errorMessage != nil)
        #expect(session.pages.first?.imagePlacements.isEmpty == true)
        #expect(session.selectedImage == nil)
        #expect(session.undoManager.canUndo == false)
        #expect(await savedPlacements(of: page.id, in: store).isEmpty)
    }

    @Test func anUnreadableImageIsReportedInsteadOfStored() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (session, _) = try await openSession()

        let image = await session.importImage(Data("not an image".utf8))

        #expect(image == nil)
        #expect(session.errorMessage != nil)
    }

    @Test func theExportedPDFShowsImagesUnderTheInk() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (session, _) = try await openSession()
        let (_, pageID) = try await placeImage(.red, in: session)
        session.drawingDidChange(line(at: Self.frame.center.y), on: pageID)

        let url = try await session.exportPDF()

        let page = try #require(PDFDocument(url: url)?.page(at: 0))
        let size = page.bounds(for: .mediaBox).size
        let thumbnail = try #require(page.thumbnail(of: size, for: .mediaBox).cgImage)
        let scale = CGFloat(thumbnail.width) / size.width
        let onInk = CGPoint(x: Self.frame.center.x * scale, y: Self.frame.center.y * scale)
        let onImage = CGPoint(x: Self.frame.center.x * scale, y: (Self.frame.y + 20) * scale)
        let outside = CGPoint(x: 20 * scale, y: 20 * scale)
        #expect(try color(of: thumbnail, at: onInk).allSatisfy { $0 < 80 })
        #expect(isRed(try color(of: thumbnail, at: onImage)))
        #expect(!isRed(try color(of: thumbnail, at: outside)))
    }

    @Test func anotherEditFinishingFirstKeepsAnImageThatIsNotSavedYet() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (session, store) = try await openSession()
        let page = try #require(session.pages.first)
        let image = try #require(await session.importImage(try png(.red)))
        let placement = ImagePlacement(assetID: image.assetID, frame: Self.frame)

        session.addImage(placement, to: page.id)
        await session.setPaper(Paper(style: .grid, tone: .white), forPage: page.id)

        #expect(session.pages.first?.imagePlacements == [placement])
        #expect(session.pages.first?.paper == Paper(style: .grid, tone: .white))
        await session.imageEditsSaved()
        #expect(await savedPlacements(of: page.id, in: store) == [placement])
        #expect(session.selectedImage?.placementID == placement.id)
    }

    @Test func closingWaitsForImageEditsAndStaysOpenWhenOneFails() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (session, store) = try await openSession()
        let page = try #require(session.pages.first)
        let image = try #require(await session.importImage(try png(.red)))
        try FileManager.default.removeItem(at: store.package.imageURL(for: image.assetID))

        session.addImage(ImagePlacement(assetID: image.assetID, frame: Self.frame), to: page.id)

        #expect(await session.saveAll() == false)
        #expect(session.errorMessage != nil)
    }

    @Test func undoReachesAnImageOnAPageInTheTrash() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (session, store) = try await openSession()
        let (placement, pageID) = try await placeImage(in: session)
        _ = try #require(await session.appendPage())
        session.deleteSelectedImage()
        await session.imageEditsSaved()
        await session.moveToTrash(pageID)

        session.undoManager.undo()
        await session.imageEditsSaved()

        #expect(await savedPlacements(of: pageID, in: store) == [placement])
        await session.restore(pageID)
        #expect(session.pages.first { $0.id == pageID }?.imagePlacements == [placement])
    }

    @Test func placementsOfOneAssetShareOneDecodedImage() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (session, _) = try await openSession()
        let image = try #require(await session.importImage(try png(.red)))

        async let first = session.image(of: image.assetID, pixelSize: 300)
        async let second = session.image(of: image.assetID, pixelSize: 300)
        let (a, b) = await (first, second)

        #expect(a != nil)
        #expect(a === b)
    }

    @Test func thumbnailsShowImagesInTheirColorsOnNightPaper() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (session, _) = try await openSession()
        let (_, pageID) = try await placeImage(.red, in: session)
        await session.setPaper(Paper(style: .blank, tone: .night), forPage: pageID)
        let page = try #require(session.pages.first)

        let layer = try #require(await session.imageLayer(for: page, scale: 1)?.cgImage)

        #expect(isRed(try color(of: layer, at: Self.frame.center)))
        #expect(try color(of: layer, at: CGPoint(x: 20, y: 20)) == [0, 0, 0])
    }
}
