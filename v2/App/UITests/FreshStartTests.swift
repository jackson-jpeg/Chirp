import XCTest

/// The simulators are shared, and a birdhouse outlives deleting the app (it is in the Keychain). `-freshStart`
/// must forget both the name and the birdhouse an earlier run left (the two failed films of 2027-01-01).
final class FreshStartTests: XCTestCase {
    @MainActor func testAFreshStartForgetsTheOldNameAndBirdhouse() throws {
        continueAfterFailure = false
        // An earlier run: a birdhouse and a bird.
        XCTAssertEqual(XCUIApplication.whatChirpKept(fresh: true), XCUIApplication.nothingKept)
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "NO", "-freshTerms"]
        app.launch()
        XCTAssertTrue(app.buttons["welcome.start"].waitForExistence(timeout: 20)); app.buttons["welcome.start"].tap()
        let camp = app.textFields["birdhouse.name"]
        XCTAssertTrue(camp.waitForExistence(timeout: 5)); app.type("Old camp", into: camp)
        app.buttons["birdhouse.next"].tap()
        app.agreeToTermsIfAsked()
        XCTAssertTrue(app.makeBirdName.waitForExistence(timeout: 10)); app.type("Old bird", into: app.makeBirdName); app.doneTyping()
        let hop = app.buttons["Hop on the line"]
        XCTAssertTrue(hop.waitForExistence(timeout: 5)); hop.tap()
        XCTAssertTrue(app.buttons["Hold to talk"].waitForExistence(timeout: 10))
        app.terminate()
        XCTAssertEqual(XCUIApplication.whatChirpKept(fresh: false), "name=Old bird birdhouse=Old camp others=0 back=", "Nothing was left to forget")

        // A friend's link on Welcome: joined without a question, and the forgotten one is one tap away.
        app.launch()
        app.open(URL(string: "https://chirpchirps.com/join/#k=4hTf0FiDRtqgq7cYCbBjVRESUDG7x6wBP7vPb1qOErY&n=Field%20day")!)
        app.agreeToTermsIfAsked()
        XCTAssertTrue(app.makeBirdName.waitForExistence(timeout: 10), "Something stood between the link and Make your bird")
        XCTAssertFalse(app.alerts.firstMatch.exists, "Asked about a birdhouse they have forgotten")
        XCTAssertTrue(hop.waitForExistence(timeout: 5)); hop.tap()
        XCTAssertTrue(app.buttons["Hold to talk"].waitForExistence(timeout: 10)); XCUIApplication.allowPrompts()
        let menu = app.buttons["talk.birdhouseMenu"]
        XCTAssertTrue(menu.label.contains("Field day"), menu.label)
        app.buttons["You and settings"].tap()
        let back = app.buttons["settings.goBack"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), "No way back to Old camp")
        XCTAssertEqual(back.label, "Go back to Old camp")
        if !back.isHittable { app.swipeUp() }
        let picture = XCTAttachment(screenshot: app.screenshot()); picture.name = "go back"; picture.lifetime = .keepAlways; add(picture)
        back.tap()
        expectation(for: NSPredicate(format: "label CONTAINS 'Old camp'"), evaluatedWith: menu)
        waitForExpectations(timeout: 10)
        app.terminate()
        XCTAssertEqual(XCUIApplication.whatChirpKept(fresh: false), "name=Old bird birdhouse=Old camp others=0 back=Field day")

        // The clean start, and that it stays clean.
        XCTAssertEqual(XCUIApplication.whatChirpKept(fresh: true), XCUIApplication.nothingKept)
        XCTAssertEqual(XCUIApplication.whatChirpKept(fresh: false), XCUIApplication.nothingKept)
    }
}

extension XCUIApplication {
    static let nothingKept = "name= birdhouse= others=0 back="

    /// Launches Chirp once, by itself, and reads which name and birdhouse it found kept on this phone.
    @MainActor static func whatChirpKept(fresh: Bool) -> String {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("kept-\(UUID().uuidString).txt")
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "NO", "-KeptReport", file.path] + (fresh ? ["-freshStart"] : [])
        app.launch()
        let end = Date().addingTimeInterval(15)
        var found = "no report"
        while Date() < end {
            if let s = try? String(contentsOf: file, encoding: .utf8) { found = s; break }
            Thread.sleep(forTimeInterval: 0.2)
        }
        app.terminate()
        try? FileManager.default.removeItem(at: file)
        return found
    }

    /// Notifications, the microphone, the local network: allowed, one after the other.
    @MainActor static func allowPrompts() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        while alert.waitForExistence(timeout: 2) {
            let allow = ["Allow", "Allow While Using App", "OK"].map { alert.buttons[$0] }.first { $0.exists }
            (allow ?? alert.buttons.element(boundBy: alert.buttons.count - 1)).tap()
        }
    }
}
