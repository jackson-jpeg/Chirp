import XCTest

/// App Review's screen recording (the studio's App Review rule, part 2), played by XCUITest on
/// Jackson's plugged-in iPhone and recorded by `ios test --record-screen`:
///
///     ios test chirp --device --record-screen --only ChirpUITests/ReviewRecordingTests --env REVIEW_RECORDING=1
///
/// Rehearsal: the same line without `--device` (Shared iPhone Pro Max A). Skipped unless
/// REVIEW_RECORDING=1, so the Xcode Cloud Tests run never plays it.
///
/// The flow: launch on Welcome (`-onboarded NO`, through UserDefaults' argument domain, and the
/// debug-only `-freshTerms`; nothing else is faked), "Try it with pretend friends", Talk while
/// Maya talks, the Home Screen for 5 s (the Live Activity), Chat (a text, "Heard by"), Nearby
/// (Maya's Find, Block and Report), Share (the check-in: iOS's location prompt first on a
/// fresh install, allowed, Stop, Share again for our question, "Not now"), Roll call, "Leave
/// demo" back to Welcome, then "Start a birdhouse", the Terms (agreed), Make your bird, a locked color, the Big
/// Birdhouse sheet (price and Restore purchase), "Not now". Nothing is bought: Big Birdhouse has
/// no country availability yet. Selectors are AppStoreScreenshotsTests'. Pauses are for a person
/// watching; every step prints "MARK <name> <unix time>" to trim the video by.
@MainActor
final class ReviewRecordingTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUpWithError() throws {
        guard ProcessInfo.processInfo.environment["REVIEW_RECORDING"] == "1" else {
            throw XCTSkip("Set REVIEW_RECORDING=1 to play the App Review recording")
        }
        continueAfterFailure = false
        executionTimeAllowance = 900
    }

    private var onSimulator: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }

    private func mark(_ name: String) {
        print("MARK \(name) \(String(format: "%.2f", Date().timeIntervalSince1970))")
    }

    private func pause(_ s: TimeInterval) { Thread.sleep(forTimeInterval: s) }

    private func screen(_ a: XCUIApplication) -> String { String(a.debugDescription.prefix(4000)) }

    private func any(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Taps Send once the composer has stopped moving, and checks the text left the field.
    /// On the iPhone take of 2026-12-14 the keyboard went down mid-typing and came back up
    /// (on master's simulator run of 2026-12-10 the field also lost focus here), and the tap
    /// landed while the composer slid with it, so nothing was sent. One retry, then a failure.
    private func sendDraft(_ field: XCUIElement) {
        let send = app.buttons["chat.send"]
        for attempt in 1...2 {
            var last = send.frame
            let settle = Date().addingTimeInterval(5)
            repeat {
                pause(0.3)
                let now = send.frame
                if now == last { break }
                last = now
            } while Date() < settle
            send.tap()
            let cleared = NSPredicate(format: "NOT (value CONTAINS %@)", "seat by the fire")
            let wait = XCTNSPredicateExpectation(predicate: cleared, object: field)
            if XCTWaiter().wait(for: [wait], timeout: 3) == .completed { return }
            print("chat: Send did not take on attempt \(attempt)")
        }
        XCTFail("Send left the text in the field: \(screen(app))")
    }

    func testReviewFlow() throws {
        app.terminate()
        app.launchArguments = ["-onboarded", "NO", "-freshTerms"]   // Terms as on a fresh install (debug only)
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

        // The Live Activity (App Review's 2.1 question about widgets): to the Home Screen for a
        // moment, where the demo birdhouse's card shows in the Dynamic Island, then back.
        XCUIDevice.shared.press(.home)
        mark("live-activity")
        pause(5)
        app.activate()
        XCTAssertTrue(leave.waitForExistence(timeout: 10), "Did not come back to Talk: \(screen(app))")
        pause(1)

        // Chat once Jon has written (16 s), with my own text heard by the pretend birdhouse.
        let wait = 18 - Date().timeIntervalSince(demoStart)
        if wait > 0 { pause(wait) }
        app.buttons["Chat"].tap()
        mark("chat")
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Chat has no message field: \(screen(app))")
        pause(2)
        app.type("On my way up. Save me a seat by the fire!", into: field)
        pause(1)
        sendDraft(field)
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
        // iOS 27 shows this menu with no Cancel button: it closes on a tap outside, on its
        // "dismiss popup" region. On the iPhone a tap at 6% from the top landed in the status
        // bar and closed nothing (2026-12-07 take), so tap the region itself, by the title.
        let cancel = app.buttons["Cancel"]
        let outside = app.otherElements["PopoverDismissRegion"]
        if cancel.exists {
            cancel.tap()
        } else if outside.exists {
            outside.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        }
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
        app.type("Ski trip", into: name)
        pause(1.5)
        app.buttons["birdhouse.next"].tap()
        let teal = app.buttons["Teal, comes with Big Birdhouse"]
        // The Terms (Guideline 1.2), before the first birdhouse; `-freshTerms` shows them on a
        // phone that agreed long ago, as on a reviewer's fresh install.
        let agree = app.buttons["terms.agree"]
        XCTAssertTrue(agree.waitForExistence(timeout: 10), "No Terms before the first birdhouse: \(screen(app))")
        mark("terms")
        pause(5)
        agree.tap()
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
        let end = Date().addingTimeInterval(onSimulator ? 3 : 10)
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
}
