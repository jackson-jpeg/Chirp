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
        let app = open("land", ["-window", "390x844"])
        shot("alone")
        XCTAssertTrue(app.descendants(matching: .any)["flock.bird.Maya"].firstMatch.waitForExistence(timeout: 12), "Maya never landed")
        for i in 0..<6 { shot("land \(i)") }
        XCTAssertTrue(bird(app, "Maya, strong signal"))
        sleep(3); shot("landed")
    }

    @MainActor func test2TheFullBranch() {
        let app = open("eight", ["-window", "390x844"])
        XCTAssertTrue(bird(app, "Sam is asleep. Their phone is locked", 15))
        XCTAssertTrue(bird(app, "Theo left the app and can't hear you"))
        XCTAssertTrue(bird(app, "Priya, heard through Maya's phone"))
        XCTAssertTrue(bird(app, "Maya is singing", 12))
        shot("eight")
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'flock.bird.'")).count, 7)
    }

    @MainActor func test3DriftsOffAndComesBack() {
        let app = open("drift", ["-window", "390x844"])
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
        app.swipeUp(); shot("largest text words")
        for _ in 0..<8 where !app.buttons["Hold to talk"].isHittable { app.swipeUp() }
        XCTAssertTrue(app.buttons["Hold to talk"].isHittable, "The button can't be reached at the largest text")
        shot("largest text button")
    }

    @MainActor func test5SmallPhoneAndDusk() {
        var app = open("eight", ["-seWindow"])
        XCTAssertTrue(bird(app, "Sam is asleep. Their phone is locked", 15)); shot("small phone")
        XCTAssertTrue(app.buttons["Hold to talk"].isHittable)
        app = open("sleep", ["-dark", "-window", "390x844"])
        XCTAssertTrue(bird(app, "Jon is asleep. Their phone is locked", 20)); shot("dusk")
    }
}
