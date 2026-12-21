import XCTest

/// App Store screenshots from real use (HARD RULE part 3, docs/NEXT.md).
///
/// A plain launch, never `-screen`: screenshot runs show the design's fixture
/// birdhouse and captions, which would make these mockups. Instead it walks Demo
/// Mode the way App Review does, in by Welcome's "Try it with pretend friends",
/// and keeps whatever the build really shows: Maya talking (DemoBirdhouse's line
/// at 4 s), Chat with your own text heard by the birdhouse, Nearby's Find and Block
/// on a person, the check-in question, roll call answered, and Find's honest
/// fallback (a simulator has no UWB).
///
/// Only runs when APPSTORE_SCREENSHOT_DIR is set, on the 6.9" "Shared iPhone
/// Pro Max A" (1320 x 2868):
/// `ios test chirp --only ChirpUITests/AppStoreScreenshotsTests --env APPSTORE_SCREENSHOT_DIR=<Mac path>`.
/// Each shot is written there as `NN-<name>.png` and attached to the result bundle.
final class AppStoreScreenshotsTests: XCTestCase {
    private static let emDash = "\u{2014}"
    private var dir: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        guard let path = ProcessInfo.processInfo.environment["APPSTORE_SCREENSHOT_DIR"], !path.isEmpty else {
            throw XCTSkip("Set APPSTORE_SCREENSHOT_DIR to take the App Store screenshots")
        }
        dir = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        continueAfterFailure = false
    }

    @MainActor
    private func any(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    private func shot(_ name: String, settle: TimeInterval = 1.5) throws {
        // Let transitions and the scene's first-frame animations settle.
        Thread.sleep(forTimeInterval: settle)
        let image = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        try image.pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    @MainActor
    func testDemoModeWalkthrough() throws {
        app = XCUIApplication()
        // A real launch on Welcome: `-onboarded NO` overrides the saved flag
        // through UserDefaults' argument domain; nothing else is faked.
        app.launchArguments = ["-onboarded", "NO", "-light"]
        app.launch()

        let link = app.buttons["welcome.demo"]
        XCTAssertTrue(link.waitForExistence(timeout: 15), "Welcome has no demo link")
        try shot("01-Welcome")
        link.tap()
        let demoStart = Date()
        XCTAssertTrue(app.buttons["talk.leaveDemo"].waitForExistence(timeout: 10), "The demo did not open Talk")

        // 02: Talk while Maya talks (her line holds the floor from 4 s to 8 s).
        XCTAssertTrue(any(containing: "Maya").waitForExistence(timeout: 10))
        let mayaTalking = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS 'Maya is talking' OR label BEGINSWITH 'Live caption. Maya'")).firstMatch
        // Her line lasts only 4 s, so shoot the moment it shows (a 1.5 s settle
        // once landed after she stopped: "Quiet"), then make sure she was still
        // talking. A slow simulator can miss the window; the demo loops every
        // minute, so try the next round rather than keep a quiet shot.
        var caught = false
        for _ in 0..<3 where !caught {
            XCTAssertTrue(mayaTalking.waitForExistence(timeout: 65), "Maya never started talking")
            try shot("02-Talk-Maya-talking", settle: 0.3)
            caught = mayaTalking.exists
            if !caught { XCTAssertTrue(mayaTalking.waitForNonExistence(timeout: 10)) }
        }
        XCTAssertTrue(caught, "Maya had stopped talking in every 02 shot")

        // 03: Chat once Jon and Priya have written (16 s, 28 s), with my own
        // text heard by the pretend birdhouse (real acks through the receive path).
        let wait = 30 - Date().timeIntervalSince(demoStart)
        if wait > 0 { Thread.sleep(forTimeInterval: wait) }
        app.buttons["Chat"].tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Chat has no message field")
        field.tap()
        field.typeText("On my way up. Save me a seat by the fire!")
        app.buttons["chat.send"].tap()
        XCTAssertTrue(any(containing: "Heard by").waitForExistence(timeout: 10), "My text got no ticks")
        // Put the keyboard away so the conversation fills the shot. Chat uses
        // .scrollDismissesKeyboard(.interactively): the drag must be on the
        // conversation itself and carry on down into the keyboard (a swipe on
        // the window, or a quick swipe on the list, left it up).
        let list = app.scrollViews.firstMatch
        list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The keyboard stayed up")
        XCTAssertTrue(any(containing: "Heard by").isHittable, "My ticks are off screen")
        try shot("03-Chat-heard-by")

        // 04: Nearby, a person's Find and Block.
        app.buttons["Nearby"].tap()
        let maya = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maya'")).firstMatch
        XCTAssertTrue(maya.waitForExistence(timeout: 10), "Maya is not on Nearby")
        maya.tap()
        let block = app.buttons["Block Maya"]
        XCTAssertTrue(block.waitForExistence(timeout: 5), "No Block on Maya")
        XCTAssertTrue(app.buttons["Find Maya"].exists)
        XCTAssertTrue(app.buttons["Report Maya"].exists, "No Report on Maya")
        try shot("04-Nearby-Find-and-Block")
        // iOS 27 shows this menu with no Cancel button: it closes on a tap on its dismiss
        // region. With Report added (2.0.0 review fixes) one tap at 6% left it open on the
        // simulator (2026-12-14), so up to three spots, each checked (as ReviewRecordingTests).
        let cancel = app.buttons["Cancel"]
        if cancel.exists {
            cancel.tap()
        } else {
            for y in [0.12, 0.25, 0.4] where block.exists {
                let outside = app.otherElements["PopoverDismissRegion"]
                (outside.exists ? outside : app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y)).tap()
                _ = block.waitForNonExistence(timeout: 2)
            }
        }
        XCTAssertTrue(block.waitForNonExistence(timeout: 5), "Maya's menu did not close")

        // 05: The check-in question, asked every time once location is allowed.
        // On a fresh install the first Share is iOS's own prompt (no message of
        // ours in front of it, 5.1.1(iv)): allow it, stop that check-in, then
        // Share again for our question. Demo Mode sends nothing to any phone.
        let share = app.buttons["Share"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow While Using App"]
        if allow.waitForExistence(timeout: 5) {
            allow.tap()
            let stop = app.buttons["Stop"]
            XCTAssertTrue(stop.waitForExistence(timeout: 5), "allowing location did not start the check-in")
            stop.tap()
            XCTAssertTrue(share.waitForExistence(timeout: 5))
            share.tap()
        }
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Share did not ask first")
        for text in alert.staticTexts.allElementsBoundByIndex.map(\.label) {
            XCTAssertFalse(text.contains(Self.emDash), "Em dash in: \(text)")
        }
        try shot("05-Check-in-asks")
        alert.buttons["Not now"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))

        // 06: Roll call. By now Jon has asked (the demo script, 50 s); the primary
        // button answers it, and Maya answers too.
        app.buttons["Talk"].tap()
        app.buttons["talk.birdhouseMenu"].tap()
        let entry = app.buttons["Roll call: everyone OK?"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "Talk's birdhouse menu has no roll call")
        // Tap the item's words: on iOS 27 a tap on the menu button itself can land
        // while the menu is still opening and do nothing (2026-12-21, the menu stayed open).
        let words = app.staticTexts["Roll call: everyone OK?"].firstMatch
        (words.waitForExistence(timeout: 2) ? words : entry).tap()
        let ask = app.buttons["rollCall.primary"]
        if !ask.waitForExistence(timeout: 3), words.exists { words.tap() }
        XCTAssertTrue(ask.waitForExistence(timeout: 5), "Roll call did not open from the menu")
        ask.tap()
        let mayaOK = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Maya' AND label CONTAINS 'OK'")).firstMatch
        XCTAssertTrue(mayaOK.waitForExistence(timeout: 5), "Maya did not answer the roll call")
        try shot("06-Roll-call")
        app.buttons["Close roll call"].tap()

        // 07: Find, as a simulator really shows it (no UWB: the fallback).
        app.buttons["Nearby"].tap()
        XCTAssertTrue(maya.waitForExistence(timeout: 10))
        maya.tap()
        let find = app.buttons["Find Maya"]
        XCTAssertTrue(find.waitForExistence(timeout: 5))
        find.tap()
        XCTAssertTrue(app.buttons["Stop finding"].waitForExistence(timeout: 10), "Find did not open")
        try shot("07-Find")
        app.buttons["Stop finding"].tap()

        app.terminate()
    }
}
