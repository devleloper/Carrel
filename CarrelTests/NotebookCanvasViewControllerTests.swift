import Foundation
import NotebookData
import NotebookDomain
import Testing
import UIKit

@testable import Carrel

@MainActor
struct NotebookCanvasViewControllerTests {
    private let root = FileManager.default.temporaryDirectory.appending(
        path: "NotebookCanvasViewControllerTests-\(UUID().uuidString)",
        directoryHint: .isDirectory
    )

    /// The writing surface in a window of the test host, laid out on a new notebook.
    private func showCanvas() async throws -> (NotebookCanvasViewController, UIScrollView, UIWindow) {
        let (controller, scrollView, window, _) = try await showCanvasWithSession()
        return (controller, scrollView, window)
    }

    private func showCanvasWithSession() async throws -> (
        NotebookCanvasViewController, UIScrollView, UIWindow, EditorSession
    ) {
        let library = try LibraryStore(
            layout: LibraryLayout(root: root),
            supportedContentVersion: InkCodec.supportedContentVersion
        )
        let notebook = try await library.createNotebook(
            title: "Physics",
            cover: Cover(preset: .navyCloth),
            paper: .standard,
            pageSize: .a4,
            folderID: nil
        )
        let session = await EditorSession.open(try await library.store(for: notebook.id))
        let defaults = try #require(UserDefaults(suiteName: "NotebookCanvasViewControllerTests-\(UUID().uuidString)"))
        let controller = NotebookCanvasViewController(session: session, palette: ToolPaletteModel(defaults: defaults))

        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 820, height: 1180)
        window.rootViewController = controller
        window.isHidden = false
        controller.show(session.pages)
        window.layoutIfNeeded()
        let scrollView = try #require(controller.view.subviews.compactMap { $0 as? UIScrollView }.first)
        return (controller, scrollView, window, session)
    }

    @Test func theFirstPageStartsBelowTheTopBarOnceItsHeightArrives() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (controller, scrollView, window) = try await showCanvas()
        defer { window.isHidden = true }
        let safeAreaTop = scrollView.safeAreaInsets.top

        controller.topBarHeight = 56

        #expect(scrollView.adjustedContentInset.top == safeAreaTop + 56)
        #expect(scrollView.contentOffset.y == -scrollView.adjustedContentInset.top)
    }

    @Test func aScrolledNotebookStaysPutWhenTheTopBarChangesHeight() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (controller, scrollView, window) = try await showCanvas()
        defer { window.isHidden = true }
        controller.topBarHeight = 56

        scrollView.contentOffset.y = 300
        controller.topBarHeight = 72

        #expect(scrollView.contentOffset.y == 300)
        #expect(scrollView.adjustedContentInset.top == scrollView.safeAreaInsets.top + 72)
    }

    @Test func anInsertedImageLandsSelectedInTheMiddleOfThePageInView() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (controller, scrollView, window, session) = try await showCanvasWithSession()
        defer { window.isHidden = true }
        controller.topBarHeight = 56
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let png = try #require(
            UIGraphicsImageRenderer(size: CGSize(width: 200, height: 100), format: format).image {
                UIColor.red.setFill()
                $0.fill(CGRect(x: 0, y: 0, width: 200, height: 100))
            }
            .pngData()
        )
        let image = try #require(await session.importImage(png))

        controller.place(image)

        let page = try #require(session.pages.first)
        let placement = try #require(page.imagePlacements.first)
        #expect(session.selectedImage == ImageSelection(pageID: page.id, placementID: placement.id))
        #expect(placement.frame.width == 200)
        #expect(placement.frame.height == 100)
        // The visible area starts below the top bar; the image is centered in what is left of the window.
        let visibleTop = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
        let visibleMiddle = (visibleTop + scrollView.contentOffset.y + scrollView.bounds.height) / 2
        let pageView = try #require((scrollView as? PageStackView)?.pageViews.first)
        let expectedY = (visibleMiddle - pageView.frame.minY) / pageView.scale
        #expect(abs(placement.frame.center.y - expectedY) < 1)
        #expect(abs(placement.frame.center.x - page.size.width / 2) < 1)
        await session.imageEditsSaved()
    }
}
