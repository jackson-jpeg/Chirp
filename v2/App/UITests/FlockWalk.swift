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

    private func log(_ s: String) { print(String(format: "FLOCKWALK %@ %.3f %@", role, Date().timeIntervalSince1970, s)) }
    private func put(_ name: String, _ text: String = "") {
        try? text.write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }
    private func wait(for name: String, _ timeout: TimeInterval = 240) -> String? {
        let url = dir.appendingPathComponent(name), end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if let s = try? String(contentsOf: url, encoding: .utf8) { return s }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail("Waited \(Int(timeout)) s for \(name)")
        return nil
    }
    @MainActor private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = "FLOCKWALK \(role) \(name)"; a.lifetime = .keepAlways; add(a)
    }
    @MainActor private func answerPrompts() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        while alert.waitForExistence(timeout: 2) {
            let allow = ["Allow", "Allow While Using App", "OK"].map { alert.buttons[$0] }.first { $0.exists }
            (allow ?? alert.buttons.element(boundBy: alert.buttons.count - 1)).tap()
        }
    }

    @MainActor func testTwoPhonesInAField() throws {
        guard let r = env["WALK_ROLE"], let d = env["WALK_DIR"] else { throw XCTSkip("WALK_ROLE and WALK_DIR not set") }
        continueAfterFailure = false
        role = r; dir = URL(fileURLWithPath: d)
        let maya = role == "A", me = maya ? "Maya" : "Jon", them = maya ? "Jon" : "Maya", other = maya ? "B" : "A"
        put("air-\(role)", "-52")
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
            app.open(url)
        }
        app.agreeToTermsIfAsked(); app.nameBirdIfEmpty(me)
        // Different birds, so they are told apart in the pictures.
        let color = app.buttons[maya ? "Yellow" : "Green"]
        if color.exists, color.isHittable { color.tap() }
        let hop = app.buttons["Hop on the line"]
        XCTAssertTrue(hop.waitForExistence(timeout: 5)); hop.tap()
        let talk = app.buttons["Hold to talk"]
        XCTAssertTrue(talk.waitForExistence(timeout: 10)); answerPrompts()
        if maya {
            let link = app.staticTexts["talk.inviteLinkDebug"]
            XCTAssertTrue(link.waitForExistence(timeout: 10)); put("link", link.label)
        }
        let bird = app.descendants(matching: .any)["flock.bird.\(them)"].firstMatch
        XCTAssertTrue(bird.waitForExistence(timeout: 240), "\(them) never landed"); log("first landing")
        // One press each first, so iOS's microphone prompt is not in the film.
        talk.press(forDuration: 1); answerPrompts()
        put("set-\(role)"); _ = wait(for: "set-\(other)")

        // 1. Jon is out of reach; then he walks up.
        if !maya { put("air-B", "gone") }
        XCTAssertTrue(bird.waitForNonExistence(timeout: 60), "\(them) never flew off"); Thread.sleep(forTimeInterval: 4)
        shot("1 alone"); put("alone-\(role)"); _ = wait(for: "alone-\(other)")
        log("MARK return")
        if !maya { put("air-B", "-52") }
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
        if !maya { put("air-B", "gone") }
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
