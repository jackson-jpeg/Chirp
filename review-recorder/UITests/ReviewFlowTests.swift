import XCTest

/// App Review's screen recording, played on a real iPhone by XCUITest (the studio's App Review
/// rule, part 2). Ported from Crease Cracker's review-recorder (2026-12-07).
///
/// 1. `test1InstallFromTestFlight`: opens TestFlight and installs or updates ChirpChirps to the
///    build named in CHIRP_BUILD (xcodebuild passes TEST_RUNNER_CHIRP_BUILD), e.g. "2.0.0 (12)".
/// 2. `test2ReviewFlow` (recorded): launch on Welcome (`-onboarded NO`, through UserDefaults'
///    argument domain; nothing else is faked), "Try it with pretend friends", Talk while Maya
///    talks, Chat (a text, "Heard by"), Nearby (Maya's Find and Block), Share (the check-in:
///    iOS's location prompt first on a fresh install, allowed, Stop, Share again for our
///    question, "Not now"), Roll call, "Leave demo" back to Welcome, then "Start a birdhouse",
///    Make your bird, a locked color, the Big Birdhouse sheet (price and Restore purchase),
///    "Not now". Nothing is bought: Big Birdhouse has no country availability yet.
///
/// The selectors are AppStoreScreenshotsTests' (v2/App/UITests), proven on iOS 27. Pauses are
/// for a person watching the video. Every step prints "MARK <name> <unix time>" so
/// scripts/review_video.sh can trim the recording.
@MainActor
final class ReviewFlowTests: XCTestCase {
    private static let bundleID = "com.jacksonmsanger.chirpchirp"
    private let app = XCUIApplication(bundleIdentifier: ReviewFlowTests.bundleID)
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 900
    }

    private func mark(_ name: String) {
        print("MARK \(name) \(String(format: "%.2f", Date().timeIntervalSince1970))")
    }

    private func pause(_ s: TimeInterval) { Thread.sleep(forTimeInterval: s) }

    private func screen(_ a: XCUIApplication) -> String { String(a.debugDescription.prefix(4000)) }

    private func any(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// CHIRP_REHEARSAL=1 (`review_video.sh rehearse`): the same flow on a Shared simulator with a
    /// build of this tree. The only difference: a simulator build has no App Store product, so
    /// the sheet's price is not waited for.
    private var rehearsal: Bool { ProcessInfo.processInfo.environment["CHIRP_REHEARSAL"] == "1" }

    // MARK: 1. Install from TestFlight

    func test1InstallFromTestFlight() throws {
        let build = ProcessInfo.processInfo.environment["CHIRP_BUILD"] ?? ""
        let tf = XCUIApplication(bundleIdentifier: "com.apple.TestFlight")
        tf.launch()
        let row = tf.staticTexts["ChirpChirps"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60), "ChirpChirps is not in TestFlight (invite not accepted?): \(screen(tf))")
        row.tap()
        if !build.isEmpty {
            // CHIRP_BUILD is "2.0.0 (12)"; TestFlight may show that or "Build 12". Whole number only, so 12 never matches 120.
            let number = build.split(whereSeparator: { !$0.isNumber }).last.map(String.init) ?? build
            let pattern = "(?s).*(\(NSRegularExpression.escapedPattern(for: build))|Build \(number))(\\D.*)?"
            let shown = tf.staticTexts.matching(NSPredicate(format: "label MATCHES %@", pattern)).firstMatch
            XCTAssertTrue(shown.waitForExistence(timeout: 30), "TestFlight does not show build \(build): \(screen(tf))")
        }
        let end = Date().addingTimeInterval(600)
        while Date() < end {
            for name in ["Install", "Update", "INSTALL", "UPDATE"] {
                let b = tf.buttons[name].firstMatch
                if b.exists, b.isHittable { b.tap(); print("TestFlight: tapped \(name)") }
            }
            for name in ["Install", "Continue", "OK"] {   // a first-install or "Install Anyway" alert
                let b = springboard.buttons[name].firstMatch
                if b.exists, b.isHittable { b.tap(); print("alert: tapped \(name)") }
            }
            if tf.buttons["Open"].firstMatch.exists || tf.buttons["OPEN"].firstMatch.exists {
                print("TestFlight: installed (\(build))")
                return
            }
            pause(2)
        }
        XCTFail("TestFlight did not finish installing: \(screen(tf))")
    }

    // MARK: 2. The recorded flow

    func test2ReviewFlow() throws {
        app.terminate()
        app.launchArguments = ["-onboarded", "NO"]
        if rehearsal { print("REHEARSAL: simulator run, app built from this tree, no App Store product") }
        mark("launch")
        app.launch()

        // Welcome
        let demo = app.buttons["welcome.demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 20), "Welcome has no demo link: \(screen(app))")
        mark("welcome")
        pause(4)
        demo.tap()
        let demoStart = Date()

        // Talk while Maya talks (DemoBirdhouse: her line holds the floor from 4 s to 8 s,
        // then again every minute).
        let leave = app.buttons["talk.leaveDemo"]
        XCTAssertTrue(leave.waitForExistence(timeout: 10), "The demo did not open Talk: \(screen(app))")
        mark("talk")
        let mayaTalking = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS 'Maya is talking' OR label BEGINSWITH 'Live caption. Maya'")).firstMatch
        XCTAssertTrue(mayaTalking.waitForExistence(timeout: 65), "Maya never started talking: \(screen(app))")
        mark("maya-talking")
        _ = mayaTalking.waitForNonExistence(timeout: 8)
        pause(2)

        // Chat once Jon has written (16 s), with my own text heard by the pretend birdhouse.
        let wait = 18 - Date().timeIntervalSince(demoStart)
        if wait > 0 { pause(wait) }
        app.buttons["Chat"].tap()
        mark("chat")
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Chat has no message field: \(screen(app))")
        pause(2)
        type("On my way up. Save me a seat by the fire!", into: field)
        pause(1)
        app.buttons["chat.send"].tap()
        XCTAssertTrue(any(containing: "Heard by").waitForExistence(timeout: 10), "My text got no ticks: \(screen(app))")
        mark("heard-by")
        pause(3)
        // Put the keyboard away (Chat uses .scrollDismissesKeyboard(.interactively): drag the
        // conversation itself down into the keyboard).
        app.scrollViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 5)
        pause(3)

        // Nearby: a person's Find and Block.
        app.buttons["Nearby"].tap()
        mark("nearby")
        let maya = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maya'")).firstMatch
        XCTAssertTrue(maya.waitForExistence(timeout: 10), "Maya is not on Nearby: \(screen(app))")
        pause(3)
        maya.tap()
        let block = app.buttons["Block Maya"]
        XCTAssertTrue(block.waitForExistence(timeout: 5), "No Block on Maya: \(screen(app))")
        XCTAssertTrue(app.buttons["Find Maya"].exists, "No Find on Maya: \(screen(app))")
        mark("find-and-block")
        pause(4)
        // iOS 27 shows this menu with no Cancel button: it closes on a tap outside.
        let cancel = app.buttons["Cancel"]
        if cancel.exists { cancel.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap() }
        XCTAssertTrue(block.waitForNonExistence(timeout: 5), "Maya's menu did not close: \(screen(app))")
        pause(2)

        // Share: the check-in. On a fresh install the first Share is iOS's own location prompt
        // (no message of ours in front of it, 5.1.1(iv)): allow it, stop that check-in, then
        // Share again for our question. Demo Mode sends nothing to any phone.
        let share = app.buttons["Share"]
        XCTAssertTrue(share.waitForExistence(timeout: 5), "No Share on Nearby: \(screen(app))")
        mark("share")
        share.tap()
        let allow = springboard.alerts.buttons["Allow While Using App"]
        if allow.waitForExistence(timeout: 5) {
            mark("location-prompt")
            pause(3)
            allow.tap()
            let stop = app.buttons["Stop"]
            XCTAssertTrue(stop.waitForExistence(timeout: 5), "allowing location did not start the check-in: \(screen(app))")
            mark("check-in-on")
            pause(3)
            stop.tap()
            pause(2)
            XCTAssertTrue(share.waitForExistence(timeout: 5), "No Share after Stop: \(screen(app))")
            share.tap()
        } else {
            print("check-in: no iOS location prompt (location already allowed on this phone)")
        }
        let question = app.alerts.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5),
                      "Share did not ask (if location was denied before: Settings > ChirpChirps > Location > While Using the App): \(screen(app))")
        mark("check-in-question")
        pause(4)
        question.buttons["Not now"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "The check-in question stayed up: \(screen(app))")
        pause(2)

        // Roll call: Talk > the birdhouse's name > "Roll call: everyone OK?".
        app.buttons["Talk"].tap()
        pause(2)
        mark("roll-call")
        app.buttons["talk.birdhouseMenu"].tap()
        let entry = app.buttons["Roll call: everyone OK?"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "Talk's birdhouse menu has no roll call: \(screen(app))")
        pause(2)
        entry.tap()
        let ask = app.buttons["rollCall.primary"]
        XCTAssertTrue(ask.waitForExistence(timeout: 5), "No roll call button: \(screen(app))")
        pause(2)
        ask.tap()
        let mayaOK = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Maya' AND label CONTAINS 'OK'")).firstMatch
        XCTAssertTrue(mayaOK.waitForExistence(timeout: 10), "Maya did not answer the roll call: \(screen(app))")
        mark("roll-call-answered")
        pause(4)
        app.buttons["Close roll call"].tap()
        pause(2)

        // Leave demo: back to Welcome (came in from Welcome without making a bird).
        XCTAssertTrue(leave.waitForExistence(timeout: 5), "No Leave demo on Talk: \(screen(app))")
        mark("leave-demo")
        leave.tap()
        let start = app.buttons["welcome.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "Leaving the demo did not go back to Welcome: \(screen(app))")
        pause(3)

        // Big Birdhouse, the one purchase: Start a birdhouse, Make your bird, a locked color.
        mark("start-birdhouse")
        start.tap()
        let name = app.textFields["birdhouse.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), "No birdhouse name field: \(screen(app))")
        pause(1.5)
        type("Ski trip", into: name)
        pause(1.5)
        app.buttons["birdhouse.next"].tap()
        let teal = app.buttons["Teal, comes with Big Birdhouse"]
        XCTAssertTrue(teal.waitForExistence(timeout: 10), "Make your bird has no locked Teal: \(screen(app))")
        mark("make-bird")
        pause(3)
        teal.tap()
        let notNow = app.buttons["bigBirdhouse.notNow"]
        XCTAssertTrue(notNow.waitForExistence(timeout: 10), "No Big Birdhouse sheet: \(screen(app))")
        XCTAssertTrue(app.buttons["bigBirdhouse.restore"].exists, "No Restore purchase on the sheet: \(screen(app))")
        mark("big-birdhouse")
        // Give the App Store up to 10 s for the price; without country availability it may never come.
        let buy = app.buttons["bigBirdhouse.buy"]
        let priced = { buy.exists && buy.label.contains(" for ") }   // "Get Big Birdhouse for $4.99"
        let end = Date().addingTimeInterval(rehearsal ? 3 : 10)
        while Date() < end, !priced() { pause(0.5) }
        print("big-birdhouse: buy button reads \"\(buy.exists ? buy.label : "none")\"")
        pause(5)
        notNow.tap()
        XCTAssertTrue(notNow.waitForNonExistence(timeout: 5), "The Big Birdhouse sheet did not close: \(screen(app))")
        XCTAssertTrue(teal.waitForExistence(timeout: 5), "Not back on Make your bird: \(screen(app))")
        mark("not-now")
        pause(3)
        mark("end")
    }

    /// Taps a field and types once it has the keyboard, then checks the text landed (one retry).
    /// From v2/App/UITests/MakeBirdSupport.swift (Xcode Cloud run 7: typing straight after the
    /// tap went nowhere).
    private func type(_ text: String, into field: XCUIElement) {
        for attempt in 1...2 {
            field.tap()
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
            field.typeText(text)
            let value = field.value as? String ?? ""
            if value.contains(text.suffix(8)) { return }
            if attempt == 2 { XCTFail("Typing into the field did not land (it holds \"\(value)\")") }
        }
    }
}
