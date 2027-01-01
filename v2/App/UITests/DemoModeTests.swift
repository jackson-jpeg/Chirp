import XCTest

/// Demo Mode's way in and way out (App Review 2.1(a), approved by Jackson,
/// Inbox chirp-2-0-demo-entry): Welcome's "Try it with pretend friends" link
/// lands on Talk with the demo banner, and the banner's "Leave demo" goes back.
final class DemoModeTests: XCTestCase {
    private static let emDash = "\u{2014}"

    @MainActor
    func testWelcomeLinkEntersDemoAndBannerLeavesIt() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "Welcome"]
        app.launch()

        let link = app.buttons["welcome.demo"]
        XCTAssertTrue(link.waitForExistence(timeout: 10), "Welcome has no demo link")
        XCTAssertEqual(link.label, "Try it with pretend friends")
        XCTAssertFalse(link.label.contains(Self.emDash))
        link.tap()

        let banner = app.staticTexts["Demo birdhouse. Nothing leaves this phone."]
        XCTAssertTrue(banner.waitForExistence(timeout: 10), "Talk shows no demo banner")
        XCTAssertFalse(banner.label.contains(Self.emDash))

        let leave = app.buttons["talk.leaveDemo"]
        XCTAssertTrue(leave.exists, "The demo banner has no way out")
        XCTAssertEqual(leave.label, "Leave demo")
        leave.tap()

        // Came in from Welcome without making a bird, so it is Welcome again.
        XCTAssertTrue(app.buttons["Start a birdhouse"].waitForExistence(timeout: 10), "Leaving the demo did not go back to Welcome")
        XCTAssertFalse(banner.exists)
        app.terminate()
    }

    /// Looking at the demo first must not name you "You" for your real friends (2027-01-01).
    @MainActor
    func testTheDemosNameIsNotKept() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "NO", "-freshTerms", "-you", "{name=\"\";palette=Blue;chirp=0;}"]
        app.launch()
        XCTAssertTrue(app.buttons["welcome.demo"].waitForExistence(timeout: 10)); app.buttons["welcome.demo"].tap()
        XCTAssertTrue(app.buttons["talk.leaveDemo"].waitForExistence(timeout: 10)); app.buttons["talk.leaveDemo"].tap()
        XCTAssertTrue(app.buttons["welcome.start"].waitForExistence(timeout: 10)); app.buttons["welcome.start"].tap()
        XCTAssertTrue(app.buttons["birdhouse.next"].waitForExistence(timeout: 5)); app.buttons["birdhouse.next"].tap()
        app.agreeToTermsIfAsked()
        XCTAssertTrue(app.makeBirdName.waitForExistence(timeout: 5))
        let value = app.makeBirdName.value as? String ?? ""
        XCTAssertTrue(value.isEmpty || value == app.makeBirdName.placeholderValue, "Make your bird arrived filled in with \"\(value)\"")
        app.terminate()
    }

    @MainActor
    func testDemoLaunchArgumentShowsBanner() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "Talk-Listen", "-demo"]
        app.launch()
        XCTAssertTrue(app.buttons["talk.leaveDemo"].waitForExistence(timeout: 10))
        app.buttons["talk.leaveDemo"].tap()
        // Already onboarded: leaving stays on Talk, without the banner.
        XCTAssertTrue(app.buttons["talk.leaveDemo"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["You and settings"].exists, "Leaving the demo left Talk")
        app.terminate()
    }
}
