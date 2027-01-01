import XCTest

/// Roll call in Demo Mode, the way App Review sees it with one phone: Talk's
/// birdhouse menu opens it, "Ask everyone" goes to the pretend birdhouse, and Maya
/// and Jon answer OK while Priya (out of range, as on the design) does not.
final class RollCallTests: XCTestCase {
    private static let emDash = "\u{2014}"

    @MainActor
    func testAskEveryoneInTheDemoGetsAnswers() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "Welcome"]
        app.launch()

        let link = app.buttons["welcome.demo"]
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        XCTAssertTrue(app.buttons["talk.leaveDemo"].waitForExistence(timeout: 10))

        // Wait until the pretend friends have been heard (presence every 3 s).
        sleep(4)
        app.buttons["talk.birdhouseMenu"].tap()
        let entry = app.buttons["Roll call: everyone OK?"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "Talk's birdhouse menu has no roll call")
        entry.tap()

        // The simulator sometimes drops a tap on an open menu and leaves it open: once in 20 on a bare
        // menu on an empty screen, 8 in 51 on Talk around a talker (probe, 2027-01-01). Whether Talk
        // makes it likelier is not proven, nor checked on a real phone. Tap again only while the menu
        // is still open, and say so, so the rate can be read in the log.
        let ask = app.buttons["rollCall.primary"]
        for again in 1...3 where !ask.waitForExistence(timeout: 3) && entry.exists {
            print("ROLLCALL menu tap lost, tapping again (\(again))")
            entry.tap()
        }
        XCTAssertTrue(ask.waitForExistence(timeout: 5))
        ask.tap()

        let mayaOK = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Maya' AND label CONTAINS 'OK'")).firstMatch
        XCTAssertTrue(mayaOK.waitForExistence(timeout: 5), "Maya did not answer the roll call")
        let priya = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Priya' AND label CONTAINS 'No answer yet'")).firstMatch
        XCTAssertTrue(priya.exists, "Priya should not have answered")

        let help = app.buttons["rollCall.help"]
        XCTAssertEqual(help.label, "I need help")
        help.tap()
        XCTAssertEqual(help.label, "Help asked. Tap to cancel")
        XCTAssertFalse(help.label.contains(Self.emDash))
        help.tap()
        XCTAssertEqual(help.label, "I need help")
        app.terminate()
    }
}
