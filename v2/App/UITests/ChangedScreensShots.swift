import XCTest

/// 2.0.1's changed screens for Jackson's Approve item: at 375 x 667 (SE),
/// 390 x 844 and 430 x 932 points, light and dark, at the default text size
/// and the largest (AX5). Every shot is kept as an attachment named
/// "<width> <scheme> <size> <screen>". It checks only that each screen came up;
/// the pictures are for people to look at. SmallScreenTests holds the layout.
final class ChangedScreensShots: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = true }

    private static let windows = [("375", "375x667"), ("390", "390x844"), ("430", "430x932")]
    private static let schemes = ["light", "dark"]
    private static let sizes = [("default", "UICTContentSizeCategoryL"),
                                ("AX5", "UICTContentSizeCategoryAccessibilityXXXL")]

    @MainActor
    private func launch(_ args: [String], window: String, scheme: String, size: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = args + ["-\(scheme)", "-window", window,
                                      "-UIPreferredContentSizeCategoryName", size]
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15), "No window")
        return app
    }

    @MainActor
    private func shot(_ app: XCUIApplication, _ name: String) {
        Thread.sleep(forTimeInterval: 0.9)
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// Tab bar, Talk, Chat's header, Nearby's cards (and the darker link), Find.
    @MainActor
    func test1ChangedScreens() throws {
        for (w, window) in Self.windows {
            for scheme in Self.schemes {
                for (sizeName, size) in Self.sizes {
                    for screen in ["Talk-Listen", "Chat", "Nearby", "Find"] {
                        let app = launch(["-screen", screen], window: window, scheme: scheme, size: size)
                        shot(app, "\(w) \(scheme) \(sizeName) \(screen)")
                        app.terminate()
                    }
                }
            }
        }
    }

    /// The two new alerts at the default text size: Report with no Mail, and
    /// holding Talk with no microphone.
    @MainActor
    func test2NewAlerts() throws {
        for (w, window) in Self.windows {
            for scheme in Self.schemes {
                var app = launch(["-onboarded", "NO"], window: window, scheme: scheme, size: "UICTContentSizeCategoryL")
                guard app.buttons["welcome.demo"].waitForExistence(timeout: 15) else { XCTFail("No demo link"); return }
                app.buttons["welcome.demo"].tap()
                _ = app.buttons["talk.leaveDemo"].waitForExistence(timeout: 10)
                let nearby = app.buttons.matching(NSPredicate(format: "label == 'Nearby'"))
                nearby.element(boundBy: nearby.count - 1).tap()
                let maya = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maya'")).firstMatch
                if maya.waitForExistence(timeout: 10) {
                    maya.tap()
                    let report = app.buttons["Report Maya"]
                    if report.waitForExistence(timeout: 5) {
                        report.tap()
                        let spam = app.buttons["Spam"]
                        if spam.waitForExistence(timeout: 5) {
                            spam.tap()
                            if app.alerts["Send your report by email"].waitForExistence(timeout: 5) {
                                shot(app, "\(w) \(scheme) default Report email alert")
                            } else { XCTFail("No Report email alert at \(w) \(scheme)") }
                        }
                    }
                }
                app.terminate()

                app = launch(["-onboarded", "NO", "-ChirpNoMic", "YES"], window: window, scheme: scheme,
                             size: "UICTContentSizeCategoryL")
                guard app.buttons["welcome.demo"].waitForExistence(timeout: 15) else { XCTFail("No demo link"); return }
                app.buttons["welcome.demo"].tap()
                _ = app.buttons["talk.leaveDemo"].waitForExistence(timeout: 10)
                let hold = app.descendants(matching: .any)["Hold to talk"]
                let alert = app.alerts["The microphone isn't working"]
                for _ in 0..<3 where !alert.exists {
                    if hold.waitForExistence(timeout: 5) { hold.press(forDuration: 1.5) }
                    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
                    while springboard.alerts.firstMatch.waitForExistence(timeout: 2) {
                        let sb = springboard.alerts.firstMatch
                        let allow = ["Allow", "OK", "Allow While Using App"].map { sb.buttons[$0] }.first { $0.exists }
                        (allow ?? sb.buttons.element(boundBy: sb.buttons.count - 1)).tap()
                    }
                    if !alert.waitForExistence(timeout: 4) { Thread.sleep(forTimeInterval: 6); app.activate() }
                }
                if alert.exists { shot(app, "\(w) \(scheme) default No microphone alert") }
                else { XCTFail("No microphone alert at \(w) \(scheme)") }
                app.terminate()
            }
        }
    }
}
