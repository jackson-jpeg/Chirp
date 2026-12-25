import XCTest

/// Find 2.1's films, on one simulator with the scripted friend (the lead's
/// ruling (b), 2026-12-25): Demo Mode's Maya walks the same readings a real
/// Nearby Interaction session would give, noise and gaps included, through
/// the app's own code (FindCenter.ingest, FindSmoother, FindLine).
///
/// Run with `--env FIND_FILM=1` (and `--record-screen` for the films). Every
/// test also checks what it films, so a passing run is the proof, and a
/// keep-attachments run leaves a picture of each moment.
final class FindFilmTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["FIND_FILM"] == "1" else { throw XCTSkip("FIND_FILM not set") }
    }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "NO", "-light"] + extra
        app.launch()
        let link = app.buttons["welcome.demo"]
        XCTAssertTrue(link.waitForExistence(timeout: 15), "Welcome has no demo link")
        link.tap()
        XCTAssertTrue(app.buttons["talk.leaveDemo"].waitForExistence(timeout: 10))
        sleep(4)   // the pretend friends' first presence
        return app
    }

    private func openFind(_ app: XCUIApplication, on name: String) {
        app.buttons["Nearby"].firstMatch.tap()
        let friend = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(friend.waitForExistence(timeout: 10), "\(name) is not on Nearby")
        friend.tap()
        let find = app.buttons["Find \(name)"]
        XCTAssertTrue(find.waitForExistence(timeout: 5), "No Find on \(name)")
        find.tap()
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = "FIND \(name)"
        a.lifetime = .keepAlways
        add(a)
    }

    private func text(_ app: XCUIApplication, _ id: String) -> String {
        let e = app.descendants(matching: .any)[id].firstMatch
        return e.exists ? e.label : ""
    }

    /// Film 1: ask, Maya accepts, the bird flies toward her, both land.
    func testFilm1AskAcceptFlyAndLand() {
        let app = launch(["-FindTier", "points", "-FindScript", "walk"])
        openFind(app, on: "Maya")
        XCTAssertTrue(app.descendants(matching: .any)["find.asking"].waitForExistence(timeout: 5), "No asking state")
        XCTAssertTrue(app.staticTexts["find.promise"].exists, "The promise is not on screen")
        XCTAssertTrue(app.buttons["find.stopAsking"].exists, "No Stop asking while asking")
        XCTAssertFalse(app.buttons["find.sing"].exists, "A sing button before she accepts")
        shot(app, "1 asking")
        let on = app.descendants(matching: .any)["find.on"]
        XCTAssertTrue(on.waitForExistence(timeout: 6), "Maya did not accept")
        XCTAssertTrue(app.descendants(matching: .any)["find.onForBoth"].firstMatch.label.contains("On for you both"))
        sleep(3)
        shot(app, "2 far, to the right")
        // No numbers until asked: a tap on the bird shows the metres.
        XCTAssertFalse(app.staticTexts["find.meters"].exists)
        app.descendants(matching: .any)["find.bird"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["find.meters"].waitForExistence(timeout: 2))
        shot(app, "3 metres on a tap")
        sleep(10)
        shot(app, "4 closer")
        let landed = app.descendants(matching: .any)["find.landed"]
        XCTAssertTrue(landed.waitForExistence(timeout: 30), "They never landed")
        shot(app, "5 landed")
        // Off on both: no banner once Find is closed.
        app.buttons["find.done"].tap()
        XCTAssertFalse(app.buttons["find.banner"].waitForExistence(timeout: 2))
        app.terminate()
    }

    /// Film 2: near or far, on a phone that cannot range.
    func testFilm2NearOrFar() {
        let app = launch(["-FindTier", "nearFar"])
        openFind(app, on: "Maya")
        let on = app.descendants(matching: .any)["find.on"]
        XCTAssertTrue(on.waitForExistence(timeout: 8), "Maya did not accept")
        sleep(2)
        let words = text(app, "find.words")
        XCTAssertEqual(words, "Close by", "near or far said \(words)")
        XCTAssertFalse(app.staticTexts["find.meters"].exists)
        shot(app, "6 near or far")
        sleep(6)
        // Talk keeps it on; the banner says so on every tab.
        app.buttons["Talk to Maya, Find stays on"].tap()
        XCTAssertTrue(app.buttons["find.banner"].waitForExistence(timeout: 3), "No banner while on")
        shot(app, "7 banner on Talk")
        app.buttons["find.bannerStop"].tap()
        XCTAssertFalse(app.buttons["find.banner"].waitForExistence(timeout: 2))
        app.terminate()
    }

    /// Film 3: the refusal. Priya taps Not now; nothing ever ran.
    func testFilm3Refusal() {
        let app = launch(["-FindTier", "points"])
        openFind(app, on: "Priya")
        XCTAssertTrue(app.descendants(matching: .any)["find.asking"].waitForExistence(timeout: 5))
        let ending = app.staticTexts["find.ending"]
        XCTAssertTrue(ending.waitForExistence(timeout: 6), "No answer from Priya")
        XCTAssertEqual(ending.label, "Priya said not now.")
        XCTAssertFalse(app.descendants(matching: .any)["find.on"].exists)
        shot(app, "8 not now")
        sleep(3)
        app.buttons["find.done"].tap()
        app.terminate()
    }

    /// Film 4: three on one line. Jon asks while you find Maya and is told you are busy.
    func testFilm4ThreeOnTheLine() {
        let app = launch(["-FindTier", "points", "-FindScript", "behind", "-FindJonAsks", "YES"])
        openFind(app, on: "Maya")
        XCTAssertTrue(app.descendants(matching: .any)["find.on"].waitForExistence(timeout: 8))
        let busy = app.staticTexts["find.toldBusy"]
        XCTAssertTrue(busy.waitForExistence(timeout: 15), "Jon was not told")
        XCTAssertTrue(busy.label.contains("Jon"))
        // Behind you: distance, no direction, and the bird says so.
        XCTAssertTrue(app.staticTexts["Turn slowly"].waitForExistence(timeout: 10), "Behind you never showed")
        shot(app, "9 behind you, Jon told")
        XCTAssertTrue(app.descendants(matching: .any)["find.landed"].waitForExistence(timeout: 30))
        app.terminate()
    }

    /// The hard cases, as pictures: a lost line, a pocket, face down.
    func testFilm5LostPocketFaceDown() {
        for (script, word, file) in [("lost", "Listening", "10 lost line"), ("pocket", "Paused", "11 pocket"),
                                     ("facedown", "Turn slowly", "12 face down")] {
            let app = launch(["-FindTier", "points", "-FindScript", script])
            openFind(app, on: "Maya")
            XCTAssertTrue(app.descendants(matching: .any)["find.on"].waitForExistence(timeout: 8))
            XCTAssertTrue(app.staticTexts[word].waitForExistence(timeout: 15), "\(script): never said \(word)")
            shot(app, file)
            XCTAssertTrue(app.descendants(matching: .any)["find.landed"].waitForExistence(timeout: 30), "\(script) never landed")
            app.terminate()
        }
    }

    /// Warmer, the version most iPhones get: the same friend standing at 20,
    /// 10, 5 and 2 meters, one still each (the lead: four stills).
    func testFilm6WarmerAtTwentyTenFiveTwo() {
        let want = [("at20", "On the way"), ("at10", "Close"), ("at5", "Very close"), ("at2", "Almost there")]
        for (script, word) in want {
            let app = launch(["-FindTier", "warmer", "-FindScript", script])
            openFind(app, on: "Maya")
            XCTAssertTrue(app.descendants(matching: .any)["find.on"].firstMatch.waitForExistence(timeout: 8), "\(script): Maya did not accept")
            XCTAssertTrue(app.staticTexts[word].waitForExistence(timeout: 10), "\(script): never said \(word)")
            sleep(2)   // the sky's one-second change, done
            shot(app, "W \(script)")
            app.terminate()
        }
    }
}
