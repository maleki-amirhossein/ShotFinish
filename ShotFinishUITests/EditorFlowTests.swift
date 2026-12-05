import XCTest

final class EditorFlowTests: XCTestCase {
    @MainActor
    func testArrowAndEditableText() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-editors"]
        app.launch()
        let editor = app.windows["ShotFinish 2"]
        let image = editor.images["Styled screenshot"]
        XCTAssertTrue(image.waitForExistence(timeout: 10))
        editor.radioButtons["Arrow"].click()
        let start = image.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.35))
        let end = image.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5))
        start.click(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(editor.buttons["Delete"].exists)
        editor.radioButtons["Text"].click()
        image.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7)).click()
        let field = app.sheets.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        field.typeText("Original")
        app.sheets.buttons["Add"].click()
        editor.buttons["Edit Text…"].click()
        XCTAssertEqual(field.value as? String, "Original")
        field.typeKey("a", modifierFlags: .command)
        field.typeText("Revised")
        app.sheets.buttons["Apply"].click()
        editor.buttons["Edit Text…"].click()
        XCTAssertEqual(field.value as? String, "Revised")
        app.sheets.buttons["Cancel"].click()
        editor.buttons["Delete"].click()
        XCTAssertFalse(editor.buttons["Edit Text…"].exists)
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(editor.buttons["Redo"].isEnabled)
    }

    @MainActor
    func testWindowHistoryAndDiscard() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-editors"]
        app.launch()
        let first = app.windows["ShotFinish 1"]
        let second = app.windows["ShotFinish 2"]
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        XCTAssertTrue(first.exists)
        second.buttons["Paper"].click()
        XCTAssertTrue(second.buttons["Undo"].isEnabled)
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(second.buttons["Redo"].isEnabled)
        app.typeKey("z", modifierFlags: [.command, .shift])
        app.typeKey("w", modifierFlags: .command)
        app.dialogs.buttons["Keep Editing"].click()
        XCTAssertTrue(second.exists)
        app.typeKey("w", modifierFlags: .command)
        app.dialogs.buttons["Discard"].click()
        XCTAssertTrue(second.waitForNonExistence(timeout: 4))
        XCTAssertFalse(first.buttons["Undo"].isEnabled)
        XCTAssertFalse(first.buttons["Redo"].isEnabled)
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(first.waitForNonExistence(timeout: 4))
    }

    @MainActor
    func testCancelSaveKeepsEdits() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-editors"]
        app.launch()
        let editor = app.windows["ShotFinish 2"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.buttons["Graphite"].click()
        app.typeKey("s", modifierFlags: .command)
        XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 4))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.sheets.firstMatch.waitForNonExistence(timeout: 4))
        XCTAssertTrue(editor.buttons["Undo"].isEnabled)
        app.typeKey("z", modifierFlags: .command)
        XCTAssertFalse(editor.buttons["Undo"].isEnabled)
    }
}
