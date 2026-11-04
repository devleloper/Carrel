import XCTest

final class PageTurningFlowTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// A new notebook turns pages. A swipe from the edge turns past the last page to the outline of a new one, which
    /// writing makes a page; the View menu's commands turn back and forth, and switching to vertical scroll keeps the
    /// page in view.
    @MainActor
    func testTurningToANewPageBySwipeAndFromTheViewMenu() throws {
        let app = XCUIApplication.launchedForUITesting()
        app.createNotebook(titled: "Lecture")
        let status = app.staticTexts["saveStatus"]
        let window = app.windows.firstMatch
        XCTAssertTrue(app.otherElements["Page 1 of 1"].waitForExistence(timeout: 5), "A new notebook should turn pages")

        // Fingers draw in the simulator, which has no Apple Pencil setting, so a finger turns the page only from the
        // edge and draws anywhere else.
        write(in: window)
        XCTAssertTrue(wait(for: app.buttons["Undo"], toBeEnabled: true), "The stroke should be undoable")
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.995, dy: 0.55))
            .press(
                forDuration: 0.05,
                thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)),
                withVelocity: .fast,
                thenHoldForDuration: 0
            )
        XCTAssertTrue(app.otherElements["New Page"].waitForExistence(timeout: 5), "The swipe should turn to a new page")
        XCTAssertTrue(wait(for: status, toStartWith: "Page 1 of 1"), "The outline is not a page yet")

        write(in: window)
        XCTAssertTrue(wait(for: status, toStartWith: "Page 2 of 2"), "Writing on the outline should make it a page")

        // In the simulator the first key press after launch does not reach the app's shortcuts, so ⌘0, which
        // changes nothing at the default zoom, goes first.
        app.typeKey("0", modifierFlags: .command)
        app.typeKey(.leftArrow, modifierFlags: .command)
        XCTAssertTrue(wait(for: status, toStartWith: "Page 1 of 2"), "Previous Page should turn back")
        XCTAssertTrue(app.otherElements["Page 1 of 2"].waitForExistence(timeout: 5))
        app.typeKey(.rightArrow, modifierFlags: .command)
        XCTAssertTrue(wait(for: status, toStartWith: "Page 2 of 2"), "Next Page should turn forward")
        XCTAssertTrue(app.otherElements["Page 2 of 2"].waitForExistence(timeout: 5))

        app.buttons["More"].firstMatch.tap()
        let verticalScroll = app.buttons["Vertical Scroll"]
        XCTAssertTrue(verticalScroll.waitForExistence(timeout: 5), "More should offer vertical scroll")
        verticalScroll.tap()
        XCTAssertTrue(
            app.otherElements["Page 2 of 2"].waitForNonExistence(timeout: 5),
            "The notebook should scroll instead of turning pages"
        )
        XCTAssertTrue(app.scrollViews["pages"].waitForExistence(timeout: 5))
        XCTAssertTrue(wait(for: status, toStartWith: "Page 2 of 2"), "Switching should stay on the second page")
    }

    @MainActor
    func testNewNotebooksScrollOnceSettingsSaySo() throws {
        let app = XCUIApplication.launchedForUITesting()
        app.buttons["Settings"].firstMatch.tap()
        let setting = app.buttons["newNotebookPageNavigation"]
        XCTAssertTrue(setting.waitForExistence(timeout: 5), "Settings should offer a choice for new notebooks")
        setting.tap()
        let verticalScroll = app.buttons["Vertical Scroll"]
        XCTAssertTrue(verticalScroll.waitForExistence(timeout: 5))
        verticalScroll.tap()
        app.buttons["Done"].tap()

        app.createNotebook(titled: "Seminar")

        XCTAssertTrue(app.scrollViews["pages"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["Page 1 of 1"].exists, "The new notebook should scroll instead of turning")
    }

    /// Draws a short stroke across the middle of the page.
    @MainActor
    private func write(in window: XCUIElement) {
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.52)))
    }

    @MainActor
    private func wait(for button: XCUIElement, toBeEnabled isEnabled: Bool, timeout: TimeInterval = 10) -> Bool {
        let predicate = NSPredicate(format: "enabled == %@", NSNumber(value: isEnabled))
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: button)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Waits until the status, "Page 1 of 2 · Saved" and the like, starts with `prefix`. The page part does not change
    /// back by itself the way the save status does.
    @MainActor
    private func wait(for status: XCUIElement, toStartWith prefix: String, timeout: TimeInterval = 10) -> Bool {
        let predicate = NSPredicate(format: "label BEGINSWITH %@", "\(prefix) ·")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: status)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
