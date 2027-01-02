import XCTest

/// Two phones in a field, for real between two simulators (`scripts/walk/two-flock.sh`):
/// Maya on Shared iPhone Pro Max A, Jon on B, one birdhouse joined by invite. Skipped without `WALK_ROLE`.
///
/// Real: the joining, finding each other, the voice (a spoken file as Jon's microphone,
/// through Opus and the air to Maya), the bird going when nothing is heard any more, and it
/// coming back. Stood in for, because a simulator has no Bluetooth and never moves: the signal
/// reading (`-FlockAir`, a file this test writes), "gone" turning Jon's radio off, and the lock.
final class FlockWalk: XCTestCase {
    private let env = ProcessInfo.processInfo.environment
    private var role = "A", dir = URL(fileURLWithPath: "/tmp")

    private var marks: [String] = []
    /// Kept in a file too: `ios test` drops a test's own prints from its log.
    private func log(_ s: String) {
        let line = String(format: "FLOCKWALK %@ %.3f %@", role, Date().timeIntervalSince1970, s)
        print(line); marks.append(line); put("marks-\(role).txt", marks.joined(separator: "\n") + "\n")
    }
    private func put(_ name: String, _ text: String = "") {
        try? text.write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }
    private func wait(for name: String, _ longest: TimeInterval = 240) -> String? {
        let timeout = landed ? min(longest, 75) : longest
        let url = dir.appendingPathComponent(name), end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if let s = try? String(contentsOf: url, encoding: .utf8) { return s }
            // The other phone broke off: end now, so this phone's recording is kept whole.
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("broke-\(role == "A" ? "B" : "A")").path) { XCTFail("The other phone broke off before \(name)"); return nil }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail("Waited \(Int(timeout)) s for \(name)")
        return nil
    }
    /// The birds have met: from here a step that fails is written down and the walk goes on, so one turn shows all of it.
    private var landed = false
    /// What was reached stays: marks and pictures are written as they happen, and a break before the landing tells
    /// the other phone. A warning (iOS notes one about the sound session) is not a break.
    override func record(_ issue: XCTIssue) {
        if env["WALK_DIR"] != nil {
            if !issue.isFailure { log("NOTE \(issue.compactDescription.prefix(60))") }
            else if landed { log("MISSED \(issue.compactDescription)") }
            else { log("BROKE \(issue.compactDescription)"); put("broke-\(role)") }
        }
        super.record(issue)
    }
    @MainActor private func shot(_ name: String) {
        let picture = XCUIScreen.main.screenshot()
        try? picture.pngRepresentation.write(to: dir.appendingPathComponent("\(role) \(name).png".replacingOccurrences(of: " ", with: "-")))
        let a = XCTAttachment(screenshot: picture); a.name = "FLOCKWALK \(role) \(name)"; a.lifetime = .keepAlways; add(a)
    }
    @MainActor private func answerPrompts() {
        XCUIApplication.allowPrompts()
    }

    @MainActor func testTwoPhonesInAField() throws {
        guard let r = env["WALK_ROLE"], let d = env["WALK_DIR"] else { throw XCTSkip("WALK_ROLE and WALK_DIR not set") }
        continueAfterFailure = false
        role = r; dir = URL(fileURLWithPath: d)
        let maya = role == "A", me = maya ? "Maya" : "Jon", them = maya ? "Jon" : "Maya", other = maya ? "B" : "A"
        // Before anything else: this phone remembers no name and no birdhouse, or the walk ends here.
        let kept = XCUIApplication.whatChirpKept(fresh: true)
        log("START \(kept)")
        XCTAssertEqual(kept, XCUIApplication.nothingKept, "This phone was not clean")
        put("ready-\(role)"); _ = wait(for: "ready-\(other)", 900)
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "NO", "-freshTerms", "-ChirpShowInviteLink", "YES", "-light", "-FlockPretendLock", "YES",
                               "-FlockAir", dir.appendingPathComponent("air-\(role)").path, "-FilmLog", dir.appendingPathComponent("sounds-\(role).txt").path,
                               "-FilmVoice", dir.appendingPathComponent("voice-\(role).pcm").path, "-ChirpMicFile", dir.appendingPathComponent("jon.wav").path]
        app.launch()
        if maya {
            XCTAssertTrue(app.buttons["welcome.start"].waitForExistence(timeout: 20)); app.buttons["welcome.start"].tap()
            let name = app.textFields["birdhouse.name"]
            XCTAssertTrue(name.waitForExistence(timeout: 5)); app.type("Field day", into: name)
            app.buttons["birdhouse.next"].tap()
        } else {
            XCTAssertTrue(app.buttons["welcome.join"].waitForExistence(timeout: 20))
            guard let link = wait(for: "link"), let url = URL(string: link) else { return }
            app.open(url); answerPrompts()
        }
        app.agreeToTermsIfAsked()
        // Always typed: a shared simulator keeps the name an earlier run left (2027-01-01, "S").
        XCTAssertTrue(app.makeBirdName.waitForExistence(timeout: 10)); app.type(me, into: app.makeBirdName); app.doneTyping()
        // Different birds, so they are told apart in the pictures.
        let color = app.buttons[maya ? "Yellow" : "Green"]
        if color.exists, color.isHittable { color.tap() }
        let hop = app.buttons["Hop on the line"]
        XCTAssertTrue(hop.waitForExistence(timeout: 5)); hop.tap()
        let talk = app.buttons["Hold to talk"]
        XCTAssertTrue(talk.waitForExistence(timeout: 10)); answerPrompts()
        // Only now: the air turns the stand-in radio on, and on Welcome the phones would already have met.
        put("air-\(role)", "-52")
        if maya {
            let link = app.staticTexts["talk.inviteLinkDebug"]
            XCTAssertTrue(link.waitForExistence(timeout: 10)); put("link", link.label)
        }
        let bird = app.descendants(matching: .any)["flock.bird.\(them)"].firstMatch
        if env["WALK_REHEARSE"] != nil {   // everything one phone can do alone
            record(XCTIssue(type: .system, compactDescription: "rehearsed warning", severity: .warning))
            XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("broke-\(role)").path), "A warning counted as a break")
            talk.press(forDuration: 1); answerPrompts(); talk.press(forDuration: 3.4); Thread.sleep(forTimeInterval: 1); shot("rehearsed talk")
            XCTAssertFalse(app.alerts.firstMatch.exists, "Talking ended in: \(app.alerts.firstMatch.label)")
            XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 2); app.activate()
            XCTAssertTrue(talk.waitForExistence(timeout: 10), "Talk did not come back"); shot("rehearsed back")
            log("REHEARSED up to the landing, talking, leaving and coming back"); return
        }
        let landBy = Date().addingTimeInterval(240), broke = dir.appendingPathComponent("broke-\(other)").path
        while !bird.waitForExistence(timeout: 5), Date() < landBy {
            if FileManager.default.fileExists(atPath: broke) { XCTFail("The other phone broke off before the landing"); return }
        }
        XCTAssertTrue(bird.exists, "\(them) never landed"); log("first landing"); shot("0 first landing")
        landed = true; continueAfterFailure = true
        // One press each first, so iOS's microphone prompt is not in the film.
        talk.press(forDuration: 1); answerPrompts()
        put("set-\(role)"); _ = wait(for: "set-\(other)")

        // 1. Jon is out of reach; then he walks up.
        // Maya's phone must stop reading him too: the app keeps anyone Bluetooth still reads ("quiet" is no reading).
        put("air-\(role)", maya ? "quiet" : "gone")
        XCTAssertTrue(bird.waitForNonExistence(timeout: 60), "\(them) never flew off"); Thread.sleep(forTimeInterval: 4)
        shot("1 alone"); put("alone-\(role)"); _ = wait(for: "alone-\(other)")
        log("MARK return")
        put("air-\(role)", "-52")
        XCTAssertTrue(bird.waitForExistence(timeout: 60), "\(them) never came back"); log("MARK landed")
        for i in 0..<3 { shot("2 landing \(i)") }
        Thread.sleep(forTimeInterval: 4); shot("3 here"); put("here-\(role)"); _ = wait(for: "here-\(other)")

        // 2. Jon holds to talk; Maya's Jon sings.
        if !maya { log("MARK hold"); talk.press(forDuration: 3.4); put("talked") } else {
            let sings = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Jon is singing'")).firstMatch
            XCTAssertTrue(sings.waitForExistence(timeout: 15), "Maya never heard Jon"); log("MARK singing"); shot("4 Jon sings")
            _ = wait(for: "talked")
        }
        put("turn-\(role)"); _ = wait(for: "turn-\(other)"); Thread.sleep(forTimeInterval: 2)

        // 3. He drifts: weaker, weaker, gone, with one last chirp.
        log("MARK drift")
        for v in ["-66", "-78", "-92"] { put("air-\(role)", v); Thread.sleep(forTimeInterval: 7); shot("5 drift \(v)") }
        put("faint-\(role)"); _ = wait(for: "faint-\(other)")
        // Maya's phone must stop reading him too: the app keeps anyone Bluetooth still reads ("quiet" is no reading).
        put("air-\(role)", maya ? "quiet" : "gone")
        XCTAssertTrue(bird.waitForNonExistence(timeout: 60)); log("MARK flew"); shot("6 flying off")
        Thread.sleep(forTimeInterval: 4); put("gone-\(role)"); _ = wait(for: "gone-\(other)")

        // 4. And back.
        put("air-\(role)", "-52"); log("MARK return2")
        XCTAssertTrue(bird.waitForExistence(timeout: 60)); log("MARK back"); Thread.sleep(forTimeInterval: 5); shot("7 back")
        put("back-\(role)"); _ = wait(for: "back-\(other)")

        // 5. Jon's phone goes away (the lock is stood in for): his bird sleeps on Maya's branch, then wakes.
        if !maya {
            XCUIDevice.shared.press(.home); _ = wait(for: "slept", 60); app.activate()
        } else {
            let asleep = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Jon is asleep. Their phone is locked'")).firstMatch
            XCTAssertTrue(asleep.waitForExistence(timeout: 30), "Jon's bird never fell asleep"); Thread.sleep(forTimeInterval: 3); shot("8 asleep"); log("MARK asleep")
            put("slept")
            XCTAssertTrue(asleep.waitForNonExistence(timeout: 30), "Jon's bird never woke"); shot("9 awake")
        }
        put("end-\(role)"); _ = wait(for: "end-\(other)"); log("MARK end")
    }
}
