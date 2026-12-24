import XCTest

/// The first five minutes, as two people who have never seen the app (the lead, 2026-12-24):
/// Priya and Sam in a parking lot, no signal, from opening it to hearing each other.
///
/// Two simulators at once, one job: `scripts/walk/two-newcomers.sh` takes both of the mini's
/// simulator lanes and starts this test on Shared iPhone Pro Max A (`WALK_ROLE=A`, Priya) and
/// on B (`WALK_ROLE=B`, Sam). The two runners meet through files in `WALK_DIR` on the Mac:
/// the invite link goes from A to B there (AirDrop's stand-in), and each step waits for the
/// other's. Skipped without `WALK_ROLE`, so the Tests run never plays it.
///
/// It measures and does not fake: fresh onboarding (`-onboarded NO -freshTerms`), every iOS
/// prompt answered as it comes and counted, the sine microphone as the voice
/// (`-ChirpSineMic`). Every line it prints starts "WALK <role> <seconds> " for the report,
/// with a screenshot at each step. It fails only where a person would give up: the other
/// never shows up, or a voice never arrives.
///
/// What it cannot show: Bluetooth (the locked phone) and peer-to-peer Wi-Fi with no router.
/// These two simulators find each other over the Mac's own network.
final class TwoNewcomersWalk: XCTestCase {
    private let env = ProcessInfo.processInfo.environment
    private var role = "A"
    private var dir = URL(fileURLWithPath: "/tmp")
    private var t0 = Date()
    private var prompts: [String] = []
    @MainActor private var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }

    private func log(_ s: String) { print(String(format: "WALK %@ %6.1f %@", role, Date().timeIntervalSince(t0), s)) }

    @MainActor private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = "\(role) \(String(format: "%05.1f", Date().timeIntervalSince(t0))) \(name)"
        a.lifetime = .keepAlways
        add(a)
    }

    private func put(_ name: String, _ text: String = "") {
        try? text.write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    private func wait(for name: String, timeout: TimeInterval) -> String? {
        let url = dir.appendingPathComponent(name), end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if let s = try? String(contentsOf: url, encoding: .utf8) { return s }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return nil
    }

    /// Answers iOS's prompts as a newcomer would (Allow), and remembers each one.
    @MainActor private func answerPrompts(_ seconds: TimeInterval) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            let alert = springboard.alerts.firstMatch
            guard alert.waitForExistence(timeout: 1.5) else { return }
            let title = alert.label
            let allow = ["Allow", "Allow While Using App", "OK"].map { alert.buttons[$0] }.first { $0.exists }
            (allow ?? alert.buttons.element(boundBy: alert.buttons.count - 1)).tap()
            prompts.append(title)
            log("PROMPT \(title)")
        }
    }

    @MainActor private func labels(_ app: XCUIApplication, containing s: String) -> [String] {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).allElementsBoundByIndex.map { $0.label }
    }

    /// Talk's status line, as the person reads it.
    @MainActor private func status(_ app: XCUIApplication) -> String {
        for key in ["on the line", "hearing you", "the line", "Local Network"] { if let s = labels(app, containing: key).first { return s } }
        return "(no status line)"
    }

    /// Watches the status for `seconds`, logging each change; true once it says `want`.
    @discardableResult
    @MainActor private func watch(_ app: XCUIApplication, _ seconds: TimeInterval, until want: String? = nil) -> Bool {
        var last = ""
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            let s = status(app)
            if s != last { log("STATUS \(s)"); last = s }
            if let want, s.contains(want) { return true }
            Thread.sleep(forTimeInterval: 1)
        }
        return false
    }

    @MainActor private func hold(_ app: XCUIApplication, seconds: TimeInterval) {
        let talk = app.buttons["Hold to talk"]
        guard talk.waitForExistence(timeout: 5) else { log("NO Hold to talk button"); return }
        log("HOLD start")
        talk.press(forDuration: seconds)
        log("HOLD end")
    }

    @MainActor
    func testFirstFiveMinutes() throws {
        guard let r = env["WALK_ROLE"], let d = env["WALK_DIR"] else { throw XCTSkip("WALK_ROLE and WALK_DIR not set") }
        role = r; dir = URL(fileURLWithPath: d)
        let me = role == "A" ? "Priya" : "Sam", them = role == "A" ? "Sam" : "Priya"
        // Meet the other runner first, so both phones open together.
        put("ready-\(role)")
        XCTAssertNotNil(wait(for: role == "A" ? "ready-B" : "ready-A", timeout: 900), "The other simulator never started")

        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "NO", "-freshTerms", "-ChirpSineMic", "YES", "-ChirpShowInviteLink", "YES"]
        t0 = Date()
        app.launch()
        log("OPEN")

        if role == "A" {
            let start = app.buttons["welcome.start"]
            XCTAssertTrue(start.waitForExistence(timeout: 15), "No Welcome")
            shot(app, "Welcome"); log("SEE Welcome")
            start.tap(); log("TAP Start a birdhouse")
            let name = app.textFields["birdhouse.name"]
            XCTAssertTrue(name.waitForExistence(timeout: 5))
            app.type("Parking lot", into: name); log("TYPE birdhouse name")
            app.buttons["birdhouse.next"].tap(); log("TAP Next")
        } else {
            XCTAssertTrue(app.buttons["welcome.join"].waitForExistence(timeout: 15), "No Welcome")
            shot(app, "Welcome"); log("SEE Welcome, waiting for Priya's invite")
            guard let link = wait(for: "link", timeout: 240), let url = URL(string: link) else {
                XCTFail("No invite from Priya"); return
            }
            log("GOT invite (AirDrop stand-in), opening it")
            app.open(url)
        }
        app.agreeToTermsIfAsked(); log("TAP Agree (Terms)")
        app.nameBirdIfEmpty(me); log("TYPE bird name \(me)")
        let hop = app.buttons["Hop on the line"]
        XCTAssertTrue(hop.waitForExistence(timeout: 5))
        shot(app, "Make your bird")
        hop.tap(); log("TAP Hop on the line")
        XCTAssertTrue(app.buttons["Hold to talk"].waitForExistence(timeout: 10), "Never reached Talk")
        shot(app, "Talk, first look"); log("SEE Talk")

        if role == "A" {
            let link = app.staticTexts["talk.inviteLinkDebug"]
            XCTAssertTrue(link.waitForExistence(timeout: 5), "No invite link on the card")
            put("link", link.label); log("SEND invite to Sam")
        }
        // Both on Talk, nobody has pressed anything yet: what a newcomer sees while waiting.
        put("on-\(role)")
        _ = wait(for: role == "A" ? "on-B" : "on-A", timeout: 300)
        log("BOTH on Talk; watching 30 s without pressing")
        let foundEarly = watch(app, 30, until: "+ 1")
        shot(app, foundEarly ? "Found each other before anyone talked" : "30 s on Talk, nobody pressed")
        log(foundEarly ? "FOUND before any press" : "IS IT WORKING? 30 s and still alone, nobody has pressed")
        put("watched-\(role)")
        _ = wait(for: role == "A" ? "watched-B" : "watched-A", timeout: 120)

        // Priya talks first, then Sam answers.
        let talker = role == "A"
        if talker {
            hold(app, seconds: 4); answerPrompts(25)
            if !prompts.isEmpty { log("HOLD again after \(prompts.count) prompt(s)"); hold(app, seconds: 4) }
            put("a-talked"); shot(app, "After Priya's first talk")
            watch(app, 10, until: "+ 1")
        } else {
            _ = wait(for: "a-talked", timeout: 120)
            let heard = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "\(them) is talking"))
                .firstMatch.waitForExistence(timeout: 15)
            log(heard ? "HEARD \(them)" : "IS IT WORKING? \(them) talked and \(me) heard nothing")
            shot(app, heard ? "Sam hears Priya" : "Sam heard nothing")
            watch(app, 5)
        }
        put("turn1-\(role)")
        _ = wait(for: role == "A" ? "turn1-B" : "turn1-A", timeout: 120)

        if !talker {
            hold(app, seconds: 4); answerPrompts(25)
            if !prompts.isEmpty { log("HOLD again after \(prompts.count) prompt(s)"); hold(app, seconds: 4) }
            put("b-talked"); shot(app, "After Sam's first talk")
        } else {
            _ = wait(for: "b-talked", timeout: 150)
            let heard = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "\(them) is talking"))
                .firstMatch.waitForExistence(timeout: 15)
            log(heard ? "HEARD \(them)" : "IS IT WORKING? \(them) talked and \(me) heard nothing")
            shot(app, heard ? "Priya hears Sam" : "Priya heard nothing")
        }
        watch(app, 8)
        log("END prompts=\(prompts.count) [\(prompts.joined(separator: " | "))] status=\(status(app))")
        shot(app, "End")
        put("done-\(role)")
    }

    /// One newcomer alone (the lead, 2026-12-24): what most people see first, with nobody else
    /// there yet. `WALK_SOLO=1` on one lane; no other runner, no files. Every iOS prompt is
    /// answered and logged where it appears, with a screenshot at each step.
    @MainActor
    func testOneNewcomerAlone() throws {
        guard env["WALK_SOLO"] == "1" else { throw XCTSkip("WALK_SOLO not set") }
        role = "S"
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "NO", "-freshTerms", "-ChirpSineMic", "YES"]
        // WALK_AX5=1: the same walk at the largest text size.
        if env["WALK_AX5"] == "1" { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        t0 = Date()
        app.launch()
        log("OPEN")
        let start = app.buttons["welcome.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 15), "No Welcome")
        shot(app, "Welcome"); log("SEE Welcome")
        start.tap(); log("TAP Start a birdhouse")
        let name = app.textFields["birdhouse.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        shot(app, "Name your birdhouse")
        log("SEE birdhouse name already \(name.value as? String ?? "")")
        app.buttons["birdhouse.next"].tap(); log("TAP Next (no typing)")
        answerPrompts(2)
        shot(app, "Terms"); app.agreeToTermsIfAsked(); log("TAP Agree (Terms)")
        answerPrompts(2)
        let bird = app.makeBirdName
        XCTAssertTrue(bird.waitForExistence(timeout: 5))
        log("SEE Make your bird")
        app.type("Priya", into: bird); log("TYPE bird name Priya")
        shot(app, "Make your bird, typing")
        app.doneTyping(); log("TAP Done (keyboard)")
        let hop = app.buttons["Hop on the line"]
        XCTAssertTrue(hop.waitForExistence(timeout: 5))
        shot(app, "Make your bird")
        hop.tap(); log("TAP Hop on the line")
        XCTAssertTrue(app.buttons["Hold to talk"].waitForExistence(timeout: 10), "Never reached Talk")
        log("SEE Talk")
        shot(app, "Talk, first second")
        answerPrompts(8)
        if !prompts.isEmpty { log("PROMPTS on arriving at Talk: \(prompts.count)"); shot(app, "Talk after the prompts") }
        log("WATCH 45 s alone, nothing pressed")
        _ = watch(app, 45)
        shot(app, "Talk, 45 s alone")
        log("IS IT WORKING? alone 45 s, status=\(status(app))")
        let before = prompts.count
        hold(app, seconds: 4); answerPrompts(20)
        if prompts.count > before { log("HOLD again after \(prompts.count - before) prompt(s) on the first hold"); shot(app, "After the first-hold prompts"); hold(app, seconds: 4) }
        shot(app, "After the first talk, alone")
        // The mini's simulator has no microphone, so its alert covers the card; close it to see what a real phone shows.
        let micAlert = app.alerts["The microphone isn't working"]
        if micAlert.exists {
            micAlert.buttons["OK"].tap(); log("TAP OK (simulator has no microphone)")
            shot(app, "After the first talk, alert closed")
            let card = app.staticTexts["talk.spokeToNobody"]
            log("SEE warm line \(card.exists ? card.label : "missing"), invite=\(app.buttons["talk.inviteAfterTalk"].exists)")
        }
        _ = watch(app, 10)
        log("END prompts=\(prompts.count) [\(prompts.joined(separator: " | "))] status=\(status(app))")
        shot(app, "End")
    }
}
