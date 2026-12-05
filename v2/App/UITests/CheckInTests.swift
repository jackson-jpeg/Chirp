import XCTest

/// Check-in's consent (App Review 5.1.1(iv) and 5.1.2(i); site/privacy
/// "Location sharing"): nothing is asked until Share is tapped. The first
/// Share goes straight to the iOS prompt (no custom message in front of it);
/// once location is allowed, our own question comes every time and can be
/// declined. Outside a locked birdhouse there is nobody to share with.
final class CheckInTests: XCTestCase {
    private static let emDash = "\u{2014}"

    @MainActor
    private func element(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    func testShareAsksEveryTimeAndCanBeDeclined() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "Nearby", "-demo"]   // the demo birdhouse is a locked birdhouse
        app.launch()
        let tab = app.buttons["Nearby"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()

        let share = app.buttons["Share"]
        XCTAssertTrue(share.waitForExistence(timeout: 10), "Nearby has no Share button")
        XCTAssertTrue(element(app, containing: "Off · asks every time").exists)

        // A fresh install: the first Share brings up iOS's prompt and nothing of
        // ours. Allowing it starts the check-in; Stop ends it.
        share.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow While Using App"]
        if allow.waitForExistence(timeout: 5) {
            XCTAssertFalse(app.alerts.firstMatch.exists, "a custom message stood in front of the iOS prompt")
            allow.tap()
            let stop = app.buttons["Stop"]
            XCTAssertTrue(stop.waitForExistence(timeout: 5), "allowing location did not start the check-in")
            stop.tap()
        } else {
            // Location was allowed by an earlier run on this simulator: our question shows.
            let alert = app.alerts.firstMatch
            XCTAssertTrue(alert.waitForExistence(timeout: 5), "Share asked nothing")
            alert.buttons["Not now"].tap()
        }
        XCTAssertTrue(share.waitForExistence(timeout: 5))

        // Allowed: our own question every time, declinable, and no iOS prompt after it.
        for _ in 0..<2 {
            share.tap()
            let alert = app.alerts.firstMatch
            XCTAssertTrue(alert.waitForExistence(timeout: 5), "Share did not ask first")
            XCTAssertTrue(alert.label.hasPrefix("Share where you are with"))
            XCTAssertTrue(alert.buttons["Share for 15 minutes"].exists)
            for text in alert.staticTexts.allElementsBoundByIndex.map(\.label) {
                XCTAssertFalse(text.contains(Self.emDash), "Em dash in: \(text)")
            }
            alert.buttons["Not now"].tap()
            XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
            // Declined: still off, and the next tap asks again.
            XCTAssertTrue(element(app, containing: "Off · asks every time").exists)
        }
        app.terminate()
    }

    @MainActor
    func testWithoutALockedBirdhouseNothingIsAsked() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "Nearby"]
        app.launch()
        let share = app.buttons["Share"]
        XCTAssertTrue(share.waitForExistence(timeout: 10))
        share.tap()
        let alert = app.alerts["Share with a locked birdhouse"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Share with no locked birdhouse should explain, not ask")
        XCTAssertFalse(alert.buttons["Share for 15 minutes"].exists)
        alert.buttons["OK"].tap()
        app.terminate()
    }
}
