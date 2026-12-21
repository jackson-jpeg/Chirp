import XCTest

/// Friends' battery (feature/battery, not in 2.0.x): in Demo Mode the pretend
/// friends send theirs 5 s in. Priya's is 15%, so Nearby says "Low battery";
/// Maya's 80% shows on her Find screen.
/// `ios test chirp --only ChirpUITests/BatteryTests`
final class BatteryTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testNearbyShowsALowBatteryAndFindShowsTheLevel() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "NO", "-light"]
        app.launch()
        let link = app.buttons["welcome.demo"]
        XCTAssertTrue(link.waitForExistence(timeout: 15), "Welcome has no demo link")
        link.tap()
        XCTAssertTrue(app.buttons["talk.leaveDemo"].waitForExistence(timeout: 10), "The demo did not open Talk")
        app.buttons["Nearby"].tap()

        let priyaLow = app.buttons.matching(NSPredicate(
            format: "label BEGINSWITH 'Priya' AND label CONTAINS 'low battery'")).firstMatch
        XCTAssertTrue(priyaLow.waitForExistence(timeout: 20), "Priya is not shown with a low battery")
        let mayaLow = app.buttons.matching(NSPredicate(
            format: "label BEGINSWITH 'Maya' AND label CONTAINS 'low battery'")).firstMatch
        XCTAssertFalse(mayaLow.exists, "Maya (80%) is shown as low")

        let maya = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maya'")).firstMatch
        maya.tap()
        let find = app.buttons["Find Maya"]
        XCTAssertTrue(find.waitForExistence(timeout: 5), "No Find on Maya")
        find.tap()
        let level = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Battery 80%'")).firstMatch
        XCTAssertTrue(level.waitForExistence(timeout: 5), "Find does not show Maya's battery")
    }
}
