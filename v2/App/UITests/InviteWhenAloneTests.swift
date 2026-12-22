import XCTest

/// Getting a second person onto a birdhouse (the lead, 2026-12-22): a new user
/// who starts a birdhouse lands on Talk alone, and the invite used to be only in
/// the menu under the name. Talk now shows the invite while nobody else is in it.
///
/// Two simulators, run one after the other:
/// - test1 on the first: start "Ski trip", see the card, open the share sheet,
///   and attach the invite link (shown by the debug-only `-ChirpShowInviteLink`).
/// - test2 on the second, with `INVITE_LINK` set to that link: a fresh phone
///   opens it, agrees to the Terms, makes a bird and lands on Talk in Ski trip.
///   Skipped without `INVITE_LINK`.
/// Bluetooth doesn't run in the simulator, so the two phones never hear each
/// other here; that part needs two iPhones.
final class InviteWhenAloneTests: XCTestCase {
    private static let emDash = "\u{2014}"

    override func setUp() { continueAfterFailure = false }

    @MainActor
    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    @MainActor
    private func texts(_ app: XCUIApplication, _ id: String) -> String {
        app.descendants(matching: .any)[id].staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ")
    }

    @MainActor
    func test1StartingAloneShowsTheInvite() throws {
        let app = XCUIApplication()
        // A real launch: `-screen` runs always show the demo birdhouse's people.
        app.launchArguments = ["-onboarded", "NO", "-freshTerms", "-ChirpShowInviteLink", "YES"]
        app.launch()
        let start = app.buttons["welcome.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "No Welcome")
        start.tap()
        let name = app.textFields["birdhouse.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), "No Name your birdhouse")
        app.type("Ski trip", into: name)
        app.buttons["birdhouse.next"].tap()
        app.agreeToTermsIfAsked()
        app.nameBirdIfEmpty("Sam")
        // No return: Hop on the line turns on as the name is typed (test4 holds that).
        let hop = app.buttons["Hop on the line"]
        let on = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: hop)
        wait(for: [on], timeout: 3)
        shot(app, "0 Make your bird after typing")
        hop.tap()

        let card = app.descendants(matching: .any)["talk.inviteCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 5), "Talk shows no invite while you are alone")
        let words = texts(app, "talk.inviteCard")
        XCTAssertTrue(words.contains("Nobody else is here yet"), "Card says: \(words)")
        XCTAssertFalse(words.contains(Self.emDash), "Em dash on the invite card: \(words)")
        let any = app.descendants(matching: .any)
        XCTAssertTrue(any.matching(NSPredicate(format: "label CONTAINS 'Just you on the line'")).firstMatch.exists,
                      "Talk's status line does not say 'Just you on the line'")
        XCTAssertFalse(any.matching(NSPredicate(format: "label CONTAINS 'You + 0'")).firstMatch.exists,
                       "Talk still says 'You + 0 on the line'")
        shot(app, "1 Talk alone with the invite")

        let link = app.staticTexts["talk.inviteLinkDebug"]
        XCTAssertTrue(link.waitForExistence(timeout: 2), "No debug link on the card")
        XCTAssertTrue(link.label.hasPrefix("https://chirpchirps.com/join/#"), "Not an invite link: \(link.label)")
        let a = XCTAttachment(string: link.label)
        a.name = "invite link"
        a.lifetime = .keepAlways
        add(a)

        app.buttons["talk.invite"].tap()
        // The share sheet: its Close button, or iOS's activity list.
        let sheet = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == 'ActivityListView' OR label == 'Close' OR label == 'Copy'")).firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 8), "Invite friends did not open the share sheet")
        sleep(1)
        shot(app, "2 Share sheet from the card")
    }

    /// The card at 390 x 844 (iPhone 16 and 17's size), without the debug link,
    /// for Jackson's Inbox item: light and dark.
    @MainActor
    func test3CardAt390() throws {
        for scheme in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["-onboarded", "NO", "-\(scheme)", "-window", "390x844"]
            app.launch()
            let start = app.buttons["welcome.start"]
            XCTAssertTrue(start.waitForExistence(timeout: 10), "No Welcome")
            start.tap()
            let name = app.textFields["birdhouse.name"]
            XCTAssertTrue(name.waitForExistence(timeout: 5))
            app.type("Ski trip", into: name)
            app.buttons["birdhouse.next"].tap()
            app.agreeToTermsIfAsked()
            app.nameBirdIfEmpty("Sam")
            if app.keyboards.firstMatch.exists { app.makeBirdName.typeText("\n") }
            let hop = app.buttons["Hop on the line"]
            XCTAssertTrue(hop.waitForExistence(timeout: 3) && hop.isEnabled)
            hop.tap()
            XCTAssertTrue(app.descendants(matching: .any)["talk.inviteCard"].waitForExistence(timeout: 5), "No card at 390")
            sleep(1)
            shot(app, "390 \(scheme) Talk alone")
            app.buttons["talk.invite"].tap()
            sleep(2)
            shot(app, "390 \(scheme) share sheet")
            app.terminate()
        }
    }

    /// The open question from test1 (its "typed" reading came the instant typing
    /// ended, with no wait): does Hop on the line turn on while the keyboard is
    /// still up, with no return? Empty field: off. One letter: on within 3 s.
    @MainActor
    func test4HopEnablesWhileTyping() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "NO", "-freshTerms"]
        app.launch()
        let start = app.buttons["welcome.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "No Welcome")
        start.tap()
        let house = app.textFields["birdhouse.name"]
        XCTAssertTrue(house.waitForExistence(timeout: 5))
        app.type("Ski trip", into: house)
        app.buttons["birdhouse.next"].tap()
        app.agreeToTermsIfAsked()
        let field = app.makeBirdName
        XCTAssertTrue(field.waitForExistence(timeout: 5), "No name field")
        field.tap()
        let current = field.value as? String ?? ""
        if !current.isEmpty && current != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        let hop = app.buttons["Hop on the line"]
        XCTAssertTrue(hop.waitForExistence(timeout: 3))
        let off = expectation(for: NSPredicate(format: "isEnabled == false"), evaluatedWith: hop)
        wait(for: [off], timeout: 3)
        field.typeText("S")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "The keyboard went away; this must test with it up")
        let on = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: hop)
        let result = XCTWaiter().wait(for: [on], timeout: 3)
        shot(app, "4 one letter typed, keyboard up")
        XCTAssertEqual(result, .completed, "Hop on the line stayed off for 3 s after typing 'S' with the keyboard up")
    }

    @MainActor
    func test2SecondPhoneOpensTheInvite() throws {
        guard let raw = ProcessInfo.processInfo.environment["INVITE_LINK"], let url = URL(string: raw) else {
            throw XCTSkip("INVITE_LINK not set: run test1 on another simulator first")
        }
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "NO", "-freshTerms"]
        app.launch()
        XCTAssertTrue(app.buttons["welcome.start"].waitForExistence(timeout: 10), "No Welcome on a fresh phone")
        app.open(url)
        // A simulator that kept an old birdhouse asks before switching.
        let ask = app.alerts.firstMatch
        if ask.waitForExistence(timeout: 2), ask.buttons["Join"].exists { ask.buttons["Join"].tap() }

        app.agreeToTermsIfAsked()
        let joining = app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] 'Joining Ski trip'")).firstMatch
        XCTAssertTrue(joining.waitForExistence(timeout: 8), "The invite did not open Make your bird for Ski trip")
        shot(app, "3 Second phone: Make your bird, joining Ski trip")
        app.nameBirdIfEmpty("Maya")
        app.buttons["Hop on the line"].tap()

        let menu = app.buttons["talk.birdhouseMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "Did not land on Talk")
        XCTAssertTrue(menu.label.contains("Ski trip"), "Talk is not on Ski trip: \(menu.label)")
        let card = app.descendants(matching: .any)["talk.inviteCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 5), "No card on the joiner's Talk")
        let words = texts(app, "talk.inviteCard")
        XCTAssertTrue(words.contains("You're in Ski trip"), "Joiner's card says: \(words)")
        XCTAssertFalse(words.contains("Nobody else is here yet"), "A joiner is told nobody else is here")
        XCTAssertFalse(words.contains(Self.emDash))
        shot(app, "4 Second phone: Talk in Ski trip")
    }
}
