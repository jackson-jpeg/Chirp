import XCTest

/// Report's fallback (2.0.1, Reporting.swift): when Mail cannot send, the alert
/// offers Copy report, Copy address and Open email app, and the person stays
/// blocked. A simulator has no Mail account, so this is the path it takes; the
/// in-app composer needs an iPhone with Mail set up.
///
/// Walks Demo Mode the way App Review does: Welcome's demo link, Nearby, Maya,
/// Report, a reason.
/// `ios test chirp --only ChirpUITests/ReportFallbackTests`
final class ReportFallbackTests: XCTestCase {
    private static let emDash = "\u{2014}"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testReportWithNoMailShowsCopyReportCopyAddressAndOpenEmailApp() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "NO", "-light"]
        app.launch()

        let link = app.buttons["welcome.demo"]
        XCTAssertTrue(link.waitForExistence(timeout: 15), "Welcome has no demo link")
        link.tap()
        XCTAssertTrue(app.buttons["talk.leaveDemo"].waitForExistence(timeout: 10), "The demo did not open Talk")

        app.buttons["Nearby"].tap()
        let maya = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maya'")).firstMatch
        XCTAssertTrue(maya.waitForExistence(timeout: 10), "Maya is not on Nearby")
        maya.tap()
        let report = app.buttons["Report Maya"]
        XCTAssertTrue(report.waitForExistence(timeout: 5), "No Report on Maya")
        report.tap()

        // The reason dialog, then the block and the email step.
        let spam = app.buttons["Spam"]
        XCTAssertTrue(spam.waitForExistence(timeout: 5), "The Report dialog has no reasons")
        spam.tap()

        let alert = app.alerts["Send your report by email"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5),
                      "No fallback alert (a simulator cannot send Mail, so the composer must not show)")
        for title in ["Copy report", "Copy address", "Open email app", "OK"] {
            XCTAssertTrue(alert.buttons[title].exists, "The alert has no \(title)")
        }
        let words = alert.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ")
        XCTAssertTrue(words.contains("The person is blocked"), "The alert does not say the block stands: \(words)")
        XCTAssertTrue(words.contains("@"), "The alert does not show the address: \(words)")
        XCTAssertFalse(words.contains(Self.emDash), "An em dash in the alert: \(words)")

        alert.buttons["Copy report"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5), "The alert stayed up after Copy report")

        // Blocked: Maya is gone from Nearby, or shown as blocked.
        let stillThere = app.buttons.matching(NSPredicate(
            format: "label BEGINSWITH 'Maya' AND NOT (label CONTAINS[c] 'blocked')")).firstMatch
        XCTAssertTrue(stillThere.waitForNonExistence(timeout: 5), "Maya is still on Nearby after the report")
    }
}
