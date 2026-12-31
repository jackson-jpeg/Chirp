import XCTest

/// The flock on Talk, with pretend friends through the real receive path (`-demo
/// -FlockCast <name>`, ChirpCore `FlockCast`). Pictures are kept with `--keep-attachments`.
final class FlockTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func open(_ cast: String, _ more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-FlockCast", cast] + (more.contains("-dark") ? [] : ["-light"]) + more
        app.launch()
        XCTAssertTrue(app.buttons["Hold to talk"].waitForExistence(timeout: 15), "Never reached Talk")
        return app
    }

    @MainActor private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = "FLOCK \(name)"; a.lifetime = .keepAlways; add(a)
    }

    @MainActor private func bird(_ app: XCUIApplication, _ words: String, _ seconds: TimeInterval = 10) -> Bool {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", words)).firstMatch.waitForExistence(timeout: seconds)
    }

    @MainActor func test1AFriendLands() {
        let app = open("land")
        shot("alone")
        XCTAssertTrue(app.descendants(matching: .any)["flock.bird.Maya"].firstMatch.waitForExistence(timeout: 12), "Maya never landed")
        for i in 0..<6 { shot("land \(i)") }
        XCTAssertTrue(bird(app, "Maya, strong signal"))
        sleep(3); shot("landed")
    }

    @MainActor func test2TheFullBranch() {
        let app = open("eight")
        XCTAssertTrue(bird(app, "Sam is asleep. Their phone is locked", 15))
        XCTAssertTrue(bird(app, "Theo left the app and can't hear you"))
        XCTAssertTrue(bird(app, "Priya, heard through Maya's phone"))
        XCTAssertTrue(bird(app, "Maya is singing", 12))
        XCTAssertEqual(app.buttons["Hold to talk"].value as? String, "Maya is talking", "The button looks free while Maya talks")
        shot("eight")
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'flock.bird.'")).count, 7)
    }

    @MainActor func test3DriftsOffAndComesBack() {
        let app = open("drift")
        XCTAssertTrue(bird(app, "Jon, strong signal", 12)); shot("drift near")
        XCTAssertTrue(bird(app, "Jon, faint signal", 25)); sleep(1); shot("drift faint")
        let jon = app.descendants(matching: .any)["flock.bird.Jon"].firstMatch
        XCTAssertTrue(jon.waitForNonExistence(timeout: 30), "Jon never flew off")
        for i in 0..<5 { shot("leaving \(i)") }
        XCTAssertTrue(jon.waitForExistence(timeout: 30), "Jon never came back")
        sleep(3); shot("back")
    }

    @MainActor func test4LargestTextOnASmallPhone() {
        let app = open("eight", ["-seWindow", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(bird(app, "Sam is asleep. Their phone is locked", 15))
        shot("largest text top")
        for _ in 0..<3 where !app.buttons["Hold to talk"].isHittable { app.swipeUp() }
        XCTAssertTrue(app.buttons["Hold to talk"].isHittable, "The button can't be reached at the largest text")
        shot("largest text button"); app.swipeUp(); shot("largest text words")
    }

    @MainActor func test5SmallPhoneAndDusk() {
        var app = open("eight", ["-seWindow"])
        XCTAssertTrue(bird(app, "Sam is asleep. Their phone is locked", 15)); shot("small phone")
        // The words sit in the 45 points under the button; they end above the tab bar.
        XCTAssertLessThanOrEqual(app.buttons["Hold to talk"].frame.maxY + 45, app.buttons["Chat"].frame.minY, "Hold to talk is off the screen")
        let b = app.buttons["Hold to talk"].frame
        XCTAssertGreaterThanOrEqual(min(b.width, b.height) * 144 / 176, 88, "The talk button is too small to press without looking")
        // An SE's own room: its status bar is 20 points, this simulator's 62, so 42 taller. Crop from 42.
        app = open("eight", ["-window", "375x709"])
        XCTAssertTrue(bird(app, "Sam is asleep. Their phone is locked", 15)); shot("small phone real")
        XCTAssertLessThanOrEqual(app.buttons["Hold to talk"].frame.maxY + 58, app.buttons["Chat"].frame.minY, "The line under Hold to talk is cut off")
        app = open("sleep", ["-dark"])
        XCTAssertTrue(bird(app, "Jon is asleep. Their phone is locked", 20)); shot("dusk")
    }

    /// Nothing is drawn wider than the phone, at the two common widths (the lead, 2026-12-31).
    /// The simulator is 440 points wide and keeps its own status bar at any window size, so
    /// a battery cut off in a cropped picture is the crop, not the app.
    @MainActor func test6NothingWiderThanThePhone() {
        for (w, h) in [(375, 812), (390, 844)] {
            let app = open("eight", ["-window", "\(w)x\(h)"]), width = CGFloat(w)
            XCTAssertTrue(bird(app, "Theo left the app and can't hear you", 15))
            let scene = app.descendants(matching: .any)["talk.flock"].firstMatch.frame
            print("FLOCKWIDTH \(w): scene \(scene)")
            XCTAssertEqual(scene.minX, 0, accuracy: 0.5); XCTAssertEqual(scene.maxX, width, accuracy: 0.5)
            var seen = 0
            for q in [app.buttons, app.staticTexts, app.images, app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'flock.bird.'"))] {
                for e in q.allElementsBoundByIndex where e.exists && !e.frame.isEmpty {
                    seen += 1
                    XCTAssertGreaterThanOrEqual(e.frame.minX, -0.5, "\(e.label) starts left of \(w)")
                    XCTAssertLessThanOrEqual(e.frame.maxX, width + 0.5, "\(e.label) runs past \(w)")
                }
            }
            XCTAssertGreaterThan(seen, 12)
            shot("width \(w)")
        }
    }

    /// Captions left the screen for the birdhouse menu: someone who can't hear must find them there.
    @MainActor func test7CaptionsAreInTheMenu() {
        let app = open("eight")
        app.buttons["talk.birdhouseMenu"].tap()
        XCTAssertTrue(app.buttons["Turn on captions"].waitForExistence(timeout: 5), "No way to turn captions on from Talk")
        shot("menu")
    }
}
