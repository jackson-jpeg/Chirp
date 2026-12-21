import XCTest

/// Meet-up (feature/meetup, not in 2.0.x): Chat's strip opens it; a friend's
/// spot can be answered; your own can be set and changed. Demo Mode, as App
/// Review would use it: Jon sets "Bottom of the blue gondola" 38 s in and Maya
/// says she is on her way.
/// `ios test chirp --only ChirpUITests/MeetupTests`
final class MeetupTests: XCTestCase {
    private static let emDash = "\u{2014}"
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Demo Mode, then Chat.
    @MainActor
    private func openDemoChat() {
        app = XCUIApplication()
        app.launchArguments = ["-onboarded", "NO", "-light"]
        app.launch()
        let link = app.buttons["welcome.demo"]
        XCTAssertTrue(link.waitForExistence(timeout: 15), "Welcome has no demo link")
        link.tap()
        XCTAssertTrue(app.buttons["talk.leaveDemo"].waitForExistence(timeout: 10), "The demo did not open Talk")
        app.buttons["Chat"].tap()
    }

    @MainActor
    private func text(_ s: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch
    }

    /// A Who's coming row: its name and status are one accessibility element.
    @MainActor
    private func row(_ name: String, _ status: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH %@ AND label CONTAINS %@", name, status)).firstMatch
    }

    @MainActor
    func testAFriendsMeetupCanBeAnswered() throws {
        openDemoChat()
        let strip = app.buttons["chat.meetup"]
        XCTAssertTrue(strip.waitForExistence(timeout: 5), "Chat has no meet-up strip")
        let set = NSPredicate(format: "label CONTAINS 'Bottom of the blue gondola'")
        expectation(for: set, evaluatedWith: strip)
        waitForExpectations(timeout: 60)   // Jon sets it 38 s into the demo
        strip.tap()

        XCTAssertTrue(text("Who's coming").waitForExistence(timeout: 5), "The meet-up did not open")
        XCTAssertTrue(text("SET BY JON").exists, "Not shown as Jon's")
        XCTAssertFalse(app.buttons["meetup.edit"].exists, "Edit on someone else's meet-up")
        XCTAssertTrue(row("Maya", "On my way").exists, "Maya's answer is not shown")

        let late = app.buttons["meetup.answer.2"]
        XCTAssertTrue(late.exists, "No Running late button")
        late.tap()
        XCTAssertTrue(late.isSelected, "Running late was not taken")
        XCTAssertTrue(row("You", "Running late").waitForExistence(timeout: 3), "My answer is not in Who's coming")
        XCTAssertFalse(app.staticTexts.allElementsBoundByIndex.contains { $0.label.contains(Self.emDash) })
    }

    @MainActor
    func testISetAMeetupAndCanChangeIt() throws {
        openDemoChat()
        let strip = app.buttons["chat.meetup"]
        XCTAssertTrue(strip.waitForExistence(timeout: 5), "Chat has no meet-up strip")
        strip.tap()
        let setButton = app.buttons["meetup.set"]
        XCTAssertTrue(setButton.waitForExistence(timeout: 5), "No Set a meet-up (did Jon's arrive first?)")
        setButton.tap()

        let place = app.textFields["meetup.place"]
        XCTAssertTrue(place.waitForExistence(timeout: 5), "The composer has no place field")
        XCTAssertFalse(app.buttons["meetup.save"].isEnabled, "Set works with no place")
        place.tap()
        place.typeText("Lift 4")
        app.buttons["meetup.save"].tap()

        XCTAssertTrue(text("Lift 4").waitForExistence(timeout: 5), "My meet-up is not shown")
        XCTAssertTrue(text("SET BY YOU").exists)
        XCTAssertFalse(app.buttons["meetup.answer.1"].exists, "The setter is asked to answer")
        let edit = app.buttons["meetup.edit"]
        XCTAssertTrue(edit.exists, "No Edit on my meet-up")
        edit.tap()
        let field = app.textFields["meetup.place"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "Lift 4", "Edit did not start from my place")
        field.tap()
        field.typeText(" top")
        app.buttons["meetup.save"].tap()
        XCTAssertTrue(text("Lift 4 top").waitForExistence(timeout: 5), "The change did not show")
    }
}
