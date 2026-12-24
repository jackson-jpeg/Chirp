import XCTest

/// The lead's three changes after the first-five walk (2026-12-24), on a fresh install:
/// the birdhouse arrives named (Next live at once), Make your bird keeps every colour above the
/// keyboard and Hop on the line off it, and a hold with nobody there says so with Invite someone.
final class FirstFiveUITests: XCTestCase {
    @MainActor
    private func answerPrompts(_ seconds: TimeInterval) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            let alert = springboard.alerts.firstMatch
            guard alert.waitForExistence(timeout: 1.5) else { return }
            let allow = ["Allow", "Allow While Using App", "OK"].map { alert.buttons[$0] }.first { $0.exists }
            (allow ?? alert.buttons.element(boundBy: alert.buttons.count - 1)).tap()
        }
    }

    @MainActor
    func testNamedBirdhouseColoursAboveKeyboardAndTalkingAlone() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "NO", "-freshTerms", "-ChirpSineMic", "YES"]
        app.launch()
        let start = app.buttons["welcome.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()

        // 1. Named already: Next is live without typing a letter.
        let name = app.textFields["birdhouse.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Our birdhouse")
        let next = app.buttons["birdhouse.next"]
        XCTAssertTrue(next.isEnabled, "Next should work at once")
        next.tap()
        app.agreeToTermsIfAsked()

        // 2. Make your bird with the keyboard up: every colour above it, Hop on the line not on it.
        let field = app.textFields["makeBird.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        app.type("Priya", into: field)
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let kbTop = keyboard.frame.minY
        let swatches = app.buttons.matching(identifier: "makeBird.swatch").allElementsBoundByIndex
        XCTAssertFalse(swatches.isEmpty, "No colours on Make your bird")
        for s in swatches { XCTAssertLessThanOrEqual(s.frame.maxY, kbTop, "A colour is under the keyboard: \(s.label)") }
        let hop = app.buttons["Hop on the line"]
        XCTAssertGreaterThanOrEqual(hop.frame.minY, kbTop - 1, "Hop on the line rides on the keyboard")
        // Done on the keyboard brings Hop on the line back.
        let done = keyboard.buttons.matching(NSPredicate(format: "label ==[c] 'done'")).firstMatch
        if done.exists { done.tap() } else { app.typeText("\n") }
        XCTAssertTrue(hop.waitForExistence(timeout: 3))
        XCTAssertTrue(hop.isHittable, "Hop on the line is not in view after Done")
        hop.tap()

        // 3. Hold with nobody there: one warm line and Invite someone, right under the button.
        let talk = app.buttons["Hold to talk"]
        XCTAssertTrue(talk.waitForExistence(timeout: 10))
        answerPrompts(6)
        XCTAssertFalse(app.staticTexts["talk.spokeToNobody"].exists, "Said before anyone talked")
        talk.press(forDuration: 2)
        answerPrompts(6)
        if !app.staticTexts["talk.spokeToNobody"].waitForExistence(timeout: 3) { talk.press(forDuration: 2) }
        let line = app.staticTexts["talk.spokeToNobody"]
        XCTAssertTrue(line.waitForExistence(timeout: 5), "No line after talking to nobody")
        XCTAssertEqual(line.label, "Nobody heard that one yet. Invite a friend and say it again.")
        XCTAssertTrue(app.buttons["talk.inviteAfterTalk"].exists || app.descendants(matching: .any)["talk.inviteAfterTalk"].exists,
                      "No Invite someone beside it")
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = "Talked to nobody"; a.lifetime = .keepAlways; add(a)
    }
}
