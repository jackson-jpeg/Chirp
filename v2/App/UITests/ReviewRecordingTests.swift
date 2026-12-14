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
/// demo" back to Welcome, then "Start a birdhouse", the Terms (agreed), Make your bird, a locked
/// color, the Big Birdhouse sheet (price and Restore purchase), "Not now". Nothing is bought.
///
/// Built to pass in one take (2026-12-14, after four takes on the iPhone):
/// - Every tap waits for its element to exist and be hittable (`ready`). The only fixed waits
///   are `hold`s: time on screen for the person watching, after the element is confirmed.
/// - Every failure attaches a screenshot and the screen's tree (`record(_:)`).
/// - What can pop up, and how each is met:
///   - iOS's location prompt (first Share on a fresh install): answered explicitly, on camera.
///   - iOS's notification, Local Network and Bluetooth prompts (the first Send starts the
///     radio) and Speech Recognition (Maya's live caption): the interruption monitor allows
///     them, and `allowSystemPrompts()` clears any still up at points where no alert of ours
///     can be showing.
///   - Our check-in question: waited for in the app only. Take 4 failed while the test was
///     polling SpringBoard for iOS's prompt: our question was answered "Share for 15 minutes"
///     by something other than the test. So SpringBoard is never queried while our question
///     can be up.
///   - Maya's Find / Block / Report menu: closed by its dismiss region.
///   - The Captions notice (speech unavailable): OK.
///   - The keyboard: typing checks the text landed; Send waits for the composer to stop
///     moving and checks the field emptied (takes 1 and 2).
///   - Jon's meet-up (38 s) and roll call (50 s) are banners, never modal: nothing to answer.
/// Every step prints "MARK <name> <unix time>" to trim the video by.
@MainActor
final class ReviewRecordingTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    /// iOS's own permission buttons, in the order to prefer them.
    private static let allowButtons = ["Allow While Using App", "Allow", "OK", "Continue"]

    override func setUpWithError() throws {
        guard ProcessInfo.processInfo.environment["REVIEW_RECORDING"] == "1" else {
            throw XCTSkip("Set REVIEW_RECORDING=1 to play the App Review recording")
        }
        continueAfterFailure = false
        executionTimeAllowance = 900
        // System prompts only (SpringBoard's); ours are left to the steps that expect them.
        // XCTest calls the monitor on the main thread.
        addUIInterruptionMonitor(withDescription: "iOS permission prompts") { alert in
            MainActor.assumeIsolated {
                let title = alert.label
                if title.hasPrefix("Share where you are") || title == "Captions" { return false }
                for b in Self.allowButtons where alert.buttons[b].exists {
                    print("interruption: \"\(title)\" answered \(b)")
                    alert.buttons[b].tap()
                    return true
                }
                return false
            }
        }
    }

    /// A screenshot and the screen's tree with every failure.
    /// (XCTest records issues on the main thread, where the test body runs.)
    override func record(_ issue: XCTIssue) {
        var issue = issue
        MainActor.assumeIsolated {
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "Failure screen"
            shot.lifetime = .keepAlways
            issue.add(shot)
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "Failure screen tree"
            tree.lifetime = .keepAlways
            issue.add(tree)
        }
        super.record(issue)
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

    /// Time on screen for the person watching the video (never to wait for the app).
    private func hold(_ s: TimeInterval) { Thread.sleep(forTimeInterval: s) }

    private func screen(_ a: XCUIApplication) -> String { String(a.debugDescription.prefix(4000)) }

    private func any(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Waits until the element exists and can be tapped; fails with `why` otherwise.
    @discardableResult
    private func ready(_ e: XCUIElement, _ why: String, timeout: TimeInterval = 10,
                       file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let p = NSPredicate(format: "exists == true AND hittable == true")
        let ok = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: p, object: e)], timeout: timeout) == .completed
        if !ok { XCTFail("\(why): \(screen(app))", file: file, line: line) }
        return e
    }

    private func tap(_ e: XCUIElement, _ why: String, timeout: TimeInterval = 10,
                     file: StaticString = #filePath, line: UInt = #line) {
        ready(e, why, timeout: timeout, file: file, line: line).tap()
    }

    private func gone(_ e: XCUIElement, _ why: String, timeout: TimeInterval = 5,
                      file: StaticString = #filePath, line: UInt = #line) {
        if !e.waitForNonExistence(timeout: timeout) { XCTFail("\(why): \(screen(app))", file: file, line: line) }
    }

    /// Answers any iOS permission prompt still up. Called only where no alert of ours can be up.
    private func allowSystemPrompts() {
        for _ in 0..<3 {
            let alert = springboard.alerts.firstMatch
            guard alert.exists else { return }
            guard let b = Self.allowButtons.first(where: { alert.buttons[$0].exists }) else { return }
            print("system prompt: \"\(alert.label)\" answered \(b)")
            alert.buttons[b].tap()
            _ = alert.waitForNonExistence(timeout: 3)
        }
    }

    /// Closes Maya's menu. iOS 27 shows it with no Cancel button: it closes on a tap on its
    /// dismiss region (a tap at 6% from the top landed in the status bar on the 2026-12-07
    /// take). On the simulator's dry run (2026-12-14) one tap at 12% did not close it, so up to
    /// three spots on the region, each checked, all clear of the menu at the bottom.
    private func closeMenu(_ item: XCUIElement) {
        let cancel = app.buttons["Cancel"]
        if cancel.exists { cancel.tap(); gone(item, "Maya's menu did not close on Cancel"); return }
        for y in [0.12, 0.25, 0.4] {
            let outside = app.otherElements["PopoverDismissRegion"]
            let target = outside.exists ? outside : app
            target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y)).tap()
            if item.waitForNonExistence(timeout: 2) { return }
            print("menu: a tap at \(y) did not close it")
        }
        XCTFail("Maya's menu did not close: \(screen(app))")
    }

    /// Our Captions notice, if speech recognition is unavailable on this phone.
    private func closeCaptionsNotice() {
        let notice = app.alerts["Captions"]
        if notice.exists { notice.buttons["OK"].tap(); _ = notice.waitForNonExistence(timeout: 3) }
    }

    /// Taps Send once the composer has stopped moving, and checks the text left the field.
    /// On the iPhone takes 1 and 2 (2026-12-14) the keyboard went down mid-typing and came back
    /// up, and the tap landed while the composer slid with it, so nothing was sent.
    private func sendDraft(_ field: XCUIElement) {
        let send = app.buttons["chat.send"]
        for attempt in 1...2 {
            ready(send, "No Send button")
            var last = send.frame
            let settle = Date().addingTimeInterval(5)
            repeat {
                Thread.sleep(forTimeInterval: 0.3)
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
        let demo = ready(app.buttons["welcome.demo"], "Welcome has no demo link", timeout: 20)
        mark("welcome")
        hold(4)
        demo.tap()

        // Talk while Maya talks (DemoBirdhouse: her line holds the floor from 4 s to 8 s).
        let leave = ready(app.buttons["talk.leaveDemo"], "The demo did not open Talk")
        mark("talk")
        let mayaTalking = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS 'Maya is talking' OR label BEGINSWITH 'Live caption. Maya'")).firstMatch
        XCTAssertTrue(mayaTalking.waitForExistence(timeout: 65), "Maya never started talking: \(screen(app))")
        mark("maya-talking")
        _ = mayaTalking.waitForNonExistence(timeout: 10)
        allowSystemPrompts()      // Speech Recognition, on a fresh install
        closeCaptionsNotice()
        hold(2)

        // The Live Activity (App Review's 2.1 question about widgets): the Home Screen for a
        // moment, where the demo birdhouse's card shows in the Dynamic Island, then back.
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(springboard.wait(for: .runningForeground, timeout: 5), "The Home Screen did not come up")
        mark("live-activity")
        hold(5)
        app.activate()
        ready(leave, "Did not come back to Talk")
        hold(1)

        // Chat, once Jon has written (16 s into the demo), with my own text heard by the
        // pretend birdhouse.
        tap(app.buttons["Chat"], "No Chat tab")
        ready(any(containing: "Lift 4 in 10?"), "Jon's text never came", timeout: 30)
        mark("chat")
        let field = ready(app.textFields.firstMatch, "Chat has no message field")
        hold(2)
        app.type("On my way up. Save me a seat by the fire!", into: field)
        hold(1)
        sendDraft(field)
        XCTAssertTrue(any(containing: "Heard by").waitForExistence(timeout: 10), "My text got no ticks: \(screen(app))")
        mark("heard-by")
        allowSystemPrompts()      // notifications, Local Network, Bluetooth: the first Send starts the radio
        hold(3)
        // Put the keyboard away (Chat uses .scrollDismissesKeyboard(.interactively): drag the
        // conversation itself down into the keyboard).
        if app.keyboards.firstMatch.exists {
            app.scrollViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
            _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 5)
        }
        hold(2)

        // Nearby: a person's Find, Block and Report (Guideline 1.2).
        tap(app.buttons["Nearby"], "No Nearby tab")
        let maya = ready(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maya'")).firstMatch,
                         "Maya is not on Nearby")
        mark("nearby")
        hold(3)
        maya.tap()
        let block = ready(app.buttons["Block Maya"], "No Block on Maya")
        XCTAssertTrue(app.buttons["Find Maya"].exists, "No Find on Maya: \(screen(app))")
        XCTAssertTrue(app.buttons["Report Maya"].exists, "No Report on Maya: \(screen(app))")
        mark("find-block-report")
        hold(4)
        closeMenu(block)
        hold(2)

        // Share: the check-in. On a fresh install the first Share is iOS's own location prompt
        // (no message of ours in front of it, 5.1.1(iv)): allow it, stop that check-in, then
        // Share again for our question. Where location is already allowed (Jackson's iPhone),
        // the first Share is our question. Our question is waited for in the app only.
        let share = app.buttons["Share"]
        let question = app.alerts.matching(NSPredicate(format: "label BEGINSWITH 'Share where you are'")).firstMatch
        let stop = app.buttons["Stop"]
        tap(share, "No Share on Nearby")
        mark("share")
        if !question.waitForExistence(timeout: 6) {
            // Not ours, so iOS's location prompt (or the check-in already on, if something
            // answered it). Our question cannot come up until Share is tapped again.
            let allow = springboard.alerts.buttons["Allow While Using App"]
            if allow.exists {
                mark("location-prompt")
                hold(3)
                allow.tap()
            }
            ready(stop, "Neither our question nor iOS's location prompt came after Share")
            mark("check-in-on")
            hold(3)
            stop.tap()
            tap(share, "No Share after Stop")
            XCTAssertTrue(question.waitForExistence(timeout: 10),
                          "Share did not ask (if location was denied: Settings > ChirpChirps > Location > While Using the App): \(screen(app))")
        }
        mark("check-in-question")
        hold(4)
        let notNow = question.buttons["Not now"]
        XCTAssertTrue(notNow.waitForExistence(timeout: 3), "Our question has no Not now: \(screen(app))")
        notNow.tap()
        gone(question, "The check-in question stayed up")
        XCTAssertFalse(stop.exists, "Not now started a check-in: \(screen(app))")
        hold(2)

        // Roll call: Talk > the birdhouse's name > "Roll call: everyone OK?".
        tap(app.buttons["Talk"], "No Talk tab")
        hold(2)
        mark("roll-call")
        tap(app.buttons["talk.birdhouseMenu"], "No birdhouse menu on Talk")
        let entry = ready(app.buttons["Roll call: everyone OK?"], "Talk's birdhouse menu has no roll call")
        hold(2)
        entry.tap()
        let ask = ready(app.buttons["rollCall.primary"], "No roll call button")
        hold(2)
        ask.tap()
        let mayaOK = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Maya' AND label CONTAINS 'OK'")).firstMatch
        XCTAssertTrue(mayaOK.waitForExistence(timeout: 10), "Maya did not answer the roll call: \(screen(app))")
        mark("roll-call-answered")
        hold(4)
        tap(app.buttons["Close roll call"], "No Close on roll call")
        hold(2)

        // Leave demo: back to Welcome (came in from Welcome without making a bird).
        tap(leave, "No Leave demo on Talk")
        mark("leave-demo")
        let start = ready(app.buttons["welcome.start"], "Leaving the demo did not go back to Welcome")
        hold(3)

        // Start a birdhouse, the Terms, Make your bird, a locked color: Big Birdhouse.
        mark("start-birdhouse")
        start.tap()
        let name = ready(app.textFields["birdhouse.name"], "No birdhouse name field")
        hold(1.5)
        app.type("Ski trip", into: name)
        hold(1.5)
        tap(app.buttons["birdhouse.next"], "No Next on Name your birdhouse")
        // The Terms (Guideline 1.2), before the first birdhouse; `-freshTerms` shows them on a
        // phone that agreed long ago, as on a reviewer's fresh install.
        let agree = ready(app.buttons["terms.agree"], "No Terms before the first birdhouse")
        mark("terms")
        hold(5)
        agree.tap()
        let teal = ready(app.buttons["Teal, comes with Big Birdhouse"], "Make your bird has no locked Teal")
        mark("make-bird")
        hold(3)
        teal.tap()
        let notNowSheet = ready(app.buttons["bigBirdhouse.notNow"], "No Big Birdhouse sheet")
        XCTAssertTrue(app.buttons["bigBirdhouse.restore"].exists, "No Restore purchase on the sheet: \(screen(app))")
        mark("big-birdhouse")
        // Give the App Store up to 10 s for the price.
        let buy = app.buttons["bigBirdhouse.buy"]
        let priced = NSPredicate(format: "exists == true AND label CONTAINS ' for '")   // "Get Big Birdhouse for $4.99"
        _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: priced, object: buy)], timeout: onSimulator ? 3 : 10)
        print("big-birdhouse: buy button reads \"\(buy.exists ? buy.label : "none")\"")
        hold(5)
        notNowSheet.tap()
        gone(notNowSheet, "The Big Birdhouse sheet did not close")
        ready(teal, "Not back on Make your bird")
        mark("not-now")
        hold(3)
        mark("end")
    }
}
