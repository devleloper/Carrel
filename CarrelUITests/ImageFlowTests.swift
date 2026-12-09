import XCTest

final class ImageFlowTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// An image pasted from the Insert menu lands on the page and is saved. Undo and redo take it away and bring it
    /// back, a tap on the selected image deletes it, and an image is still on its page when the notebook opens again.
    @MainActor
    func testPastingUndoingAndDeletingAnImage() throws {
        let app = XCUIApplication.launchedForUITesting(arguments: ["-ui-testing-pasteboard-image"])
        app.createNotebook(titled: "Botany")
        let page = app.otherElements["Page 1 of 1"]
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        let status = app.staticTexts["saveStatus"]

        app.buttons["insertMenu"].firstMatch.tap()
        let paste = app.buttons["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5), "Insert should offer Paste")
        XCTAssertTrue(wait(for: paste, toBeEnabled: true), "Paste should be on while the pasteboard holds an image")
        paste.tap()
        XCTAssertTrue(wait(for: page, toShowImages: 1), "Paste should put the image on the page")
        XCTAssertTrue(wait(for: status, toEndWith: "Saved"), "The image should be saved")

        app.buttons["Undo"].tap()
        XCTAssertTrue(wait(for: page, toShowImages: 0), "Undo should take the image away")
        app.buttons["Redo"].tap()
        XCTAssertTrue(wait(for: page, toShowImages: 1), "Redo should bring the image back, selected")

        // Fingers draw in the simulator, so a finger reaches images with the lasso. The image lies in the middle of
        // the page area, selected; a tap on it shows what can be done with it.
        app.buttons["Lasso"].firstMatch.tap()
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)).tap()
        let delete = app.menuItems["Delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "A tap on the selected image should offer Delete")
        delete.tap()
        XCTAssertTrue(wait(for: page, toShowImages: 0), "Delete should remove the selected image")

        app.buttons["Undo"].tap()
        XCTAssertTrue(wait(for: page, toShowImages: 1), "Undo should put the deleted image back")
        XCTAssertTrue(wait(for: status, toEndWith: "Saved"))

        // A reopened notebook gets a new session from the store, which shows only what was written.
        app.buttons["closeEditor"].tap()
        let notebook = app.buttons["Botany"]
        XCTAssertTrue(notebook.waitForExistence(timeout: 5))
        notebook.tap()
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        XCTAssertTrue(wait(for: page, toShowImages: 1), "The image should still be on the page")
    }

    /// When pages turn, an image pasted on the outline of the next page makes that outline a page, which stays in
    /// view with the image on it.
    @MainActor
    func testAnImagePastedOnTheNextPageOutlineMakesAPage() throws {
        let app = XCUIApplication.launchedForUITesting(arguments: ["-ui-testing-pasteboard-image"])
        app.createNotebook(titled: "Geology")
        let window = app.windows.firstMatch
        XCTAssertTrue(app.otherElements["Page 1 of 1"].waitForExistence(timeout: 5), "A new notebook should turn pages")
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.995, dy: 0.55))
            .press(
                forDuration: 0.05,
                thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)),
                withVelocity: .fast,
                thenHoldForDuration: 0
            )
        XCTAssertTrue(app.otherElements["New Page"].waitForExistence(timeout: 5), "The swipe should turn to a new page")

        app.buttons["insertMenu"].firstMatch.tap()
        let paste = app.buttons["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        XCTAssertTrue(wait(for: paste, toBeEnabled: true))
        paste.tap()

        let page = app.otherElements["Page 2 of 2"]
        XCTAssertTrue(page.waitForExistence(timeout: 10), "The outline should become the second page, in view")
        XCTAssertTrue(wait(for: page, toShowImages: 1), "The image should be on the new page")
        XCTAssertTrue(wait(for: app.staticTexts["saveStatus"], toEndWith: "Saved"))
    }

    /// While fingers draw, a finger on the selected image with the lasso moves the image instead of drawing a lasso
    /// path. In a notebook that scrolls, each image is an element of its own, so its frame shows where it is.
    @MainActor
    func testTheLassoMovesTheSelectedImage() throws {
        let app = XCUIApplication.launchedForUITesting(arguments: ["-ui-testing-pasteboard-image"])
        app.createNotebook(titled: "Zoology")
        app.buttons["More"].firstMatch.tap()
        let verticalScroll = app.buttons["Vertical Scroll"]
        XCTAssertTrue(verticalScroll.waitForExistence(timeout: 5))
        verticalScroll.tap()
        XCTAssertTrue(app.scrollViews["pages"].waitForExistence(timeout: 5))

        app.buttons["insertMenu"].firstMatch.tap()
        let paste = app.buttons["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        XCTAssertTrue(wait(for: paste, toBeEnabled: true))
        paste.tap()
        let image = app.images["pageImage"].firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 10), "Paste should put the image on the page")
        XCTAssertTrue(wait(for: app.staticTexts["saveStatus"], toEndWith: "Saved"))
        let before = image.frame

        app.buttons["Lasso"].firstMatch.tap()
        let start = image.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 150, dy: 0)))

        let moved = NSPredicate { _, _ in image.frame.midX > before.midX + 100 }
        let expectation = XCTNSPredicateExpectation(predicate: moved, object: nil)
        XCTAssertEqual(
            XCTWaiter().wait(for: [expectation], timeout: 10),
            .completed,
            "The image should follow the finger"
        )
        XCTAssertEqual(image.frame.size.width, before.size.width, accuracy: 1, "Moving should not scale the image")
    }

    /// Waits until the page tells VoiceOver how many images it holds: "1 image", or nothing for none.
    @MainActor
    private func wait(for page: XCUIElement, toShowImages count: Int, timeout: TimeInterval = 10) -> Bool {
        let predicate =
            count == 0
            ? NSPredicate(format: "NOT (value CONTAINS[c] %@)", "image")
            : NSPredicate(format: "value == %@", count == 1 ? "1 image" : "\(count) images")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: page)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    @MainActor
    private func wait(for button: XCUIElement, toBeEnabled isEnabled: Bool, timeout: TimeInterval = 10) -> Bool {
        let predicate = NSPredicate(format: "enabled == %@", NSNumber(value: isEnabled))
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: button)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Waits until the save status, "Page 1 of 1 · Saved" and the like, ends with `word`.
    @MainActor
    private func wait(for status: XCUIElement, toEndWith word: String, timeout: TimeInterval = 10) -> Bool {
        let predicate = NSPredicate(format: "label ENDSWITH %@", "· \(word)")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: status)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
