import XCTest

/// Every 2.0.1 screen, sheet and alert at the worst fit it meets: an
/// SE-height window (`-seWindow`: the app's window is 375 x 667 points on a
/// shared Pro Max; no SE simulator may be made) and the largest accessibility
/// text size (AX5). Each state keeps a screenshot (look at them all:
/// `ios test chirp --only ChirpUITests/SmallScreenTests --keep-attachments`)
/// and fails on clipping found in the accessibility tree:
///
/// - cut off: a text or control reaching past the window, outside any scroll
///   view (so no scrolling ever shows it), or a scroll view that itself
///   reaches past the window;
/// - overlap: two texts or controls covering each other in the same layer
///   (both fixed, or both in the same scroll view), where neither holds the other.
///
/// Truncation ("...") is not in the tree; the screenshots show it.
/// Not reached here: the Captions and Location-off alerts (they need a denied
/// permission), Leave-and-join (needs a real invite key), Mail's composer and
/// the share sheet (Apple's).
final class SmallScreenTests: XCTestCase {
    static let window = CGRect(x: 0, y: 0, width: 375, height: 667)

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    // MARK: The design's screens (`-screen`)

    @MainActor
    func test1DesignScreens() throws {
        for screen in ["Welcome", "MakeBird", "Talk-Listen", "Talk-Hold", "Chat", "Nearby",
                       "Find", "Meetup", "RollCall", "CatchUp"] {
            let app = launch(["-screen", screen])
            check(app, "design \(screen)")
            app.terminate()
        }
    }

    // MARK: Getting started

    @MainActor
    func test2Onboarding() throws {
        var app = launch(["-onboarded", "NO", "-freshTerms"])
        guard step(app.buttons["welcome.start"], "Welcome") else { return }
        check(app, "welcome")
        app.buttons["welcome.start"].tap()
        guard step(app.textFields["birdhouse.name"], "Name your birdhouse") else { return }
        check(app, "name your birdhouse")
        app.textFields["birdhouse.name"].tap()
        app.textFields["birdhouse.name"].typeText("Camp")
        check(app, "name your birdhouse, typing")
        app.buttons["birdhouse.next"].tap()
        guard step(app.buttons["terms.agree"], "Terms") else { return }
        check(app, "terms")
        app.buttons["terms.agree"].tap()
        guard step(app.textFields["makeBird.name"], "Make your bird") else { return }
        check(app, "make your bird")
        app.terminate()

        app = launch(["-onboarded", "NO"])
        guard step(app.buttons["welcome.join"], "Welcome") else { return }
        app.buttons["welcome.join"].tap()
        guard step(app.textFields["birdhouse.invite"], "Join a birdhouse") else { return }
        check(app, "join a birdhouse")
        app.textFields["birdhouse.invite"].tap()
        app.textFields["birdhouse.invite"].typeText("not an invite")
        app.buttons["birdhouse.join"].tap()
        guard step(app.staticTexts["birdhouse.refused"], "the refused invite line") else { return }
        check(app, "join a birdhouse, refused")
    }

    // MARK: Demo Mode: everything with friends around

    @MainActor
    func test3Demo() throws {
        let app = launch(["-onboarded", "NO"])
        guard step(app.buttons["welcome.demo"], "Welcome") else { return }
        app.buttons["welcome.demo"].tap()
        guard step(app.buttons["talk.leaveDemo"], "Talk in the demo") else { return }
        check(app, "demo talk")

        // You and settings: Make your bird as a sheet.
        app.buttons["You and settings"].tap()
        if step(app.textFields["makeBird.name"], "You and settings") {
            check(app, "you and settings")
            app.buttons["Done"].tap()
        }

        // The demo's birdhouse menu (Apple's), and Roll call from it.
        app.buttons["talk.birdhouseMenu"].tap()
        let entry = app.buttons["Roll call: everyone OK?"]
        if step(entry, "the demo's birdhouse menu") {
            check(app, "demo birdhouse menu", tree: false)
            // The item's words: at AX5 Apple's menu hides the icon, and a tap
            // on the item's middle can land on that hidden icon and miss.
            let words = app.staticTexts["Roll call: everyone OK?"].firstMatch
            (words.exists ? words : entry).tap()
            if step(app.buttons["rollCall.primary"], "Roll call") {
                check(app, "roll call")
                app.buttons["rollCall.primary"].tap()
                check(app, "roll call, asked")
                back(app)
            }
        }

        tab(app, "Chat").tap()
        let chat = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'works with no signal'")).firstMatch
        // A menu left open takes the first tap to close.
        if !chat.waitForExistence(timeout: 3) { tab(app, "Chat").tap() }
        guard step(chat, "Chat") else { return }
        check(app, "demo chat")

        tab(app, "Nearby").tap()
        let maya = person(app, "Maya")
        guard step(maya, "Maya on Nearby") else { return }
        check(app, "demo nearby")

        // Find, from Jon's dialog.
        reveal(app, person(app, "Jon"))
        person(app, "Jon").tap()
        if step(app.buttons["Find Jon"], "Jon's dialog") {
            app.buttons["Find Jon"].tap()
            let stop = app.buttons["Stop finding"]
            if step(stop, "Find") {
                check(app, "demo find")
                stop.tap()
            }
        }

        // Maya: the person dialog, Block, then Report (which blocks her).
        guard step(maya, "Maya, back on Nearby") else { return }
        reveal(app, maya)
        maya.tap()
        guard step(app.buttons["Block Maya"], "Maya's dialog") else { return }
        check(app, "person dialog")
        app.buttons["Block Maya"].tap()
        let block = app.alerts["Block Maya?"]
        if step(block, "the Block alert") {
            check(app, "block alert")
            block.buttons["Cancel"].tap()
        }

        // Ping and Share, while Maya is still here.
        let ping = app.buttons["Ping"]
        if step(ping, "Ping") {
            reveal(app, ping)
            ping.tap()
            // A popover on this iOS, with no Cancel: choosing Maya closes it
            // (the demo's Maya hears nothing) and shows the card's pinging line.
            if step(app.staticTexts["Who should hear the chirp?"], "Ping's dialog") {
                check(app, "ping dialog")
                app.buttons["Maya"].firstMatch.tap()
                check(app, "pinging maya")
            }
        }
        let share = app.buttons["Share"]
        if step(share, "Share") {
            reveal(app, share)
            share.tap()
            // A fresh install: iOS asks for location first (Apple's alert);
            // allowing starts the check-in, then Stop, then Share asks ours.
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let allow = springboard.alerts.buttons["Allow While Using App"]
            if allow.waitForExistence(timeout: 5) {
                allow.tap()
                let stop = app.buttons["Stop"]
                if step(stop, "the check-in running") {
                    reveal(app, stop)
                    check(app, "check-in running")
                    stop.tap()
                }
                reveal(app, share)
                share.tap()
            }
            let consent = app.alerts.firstMatch
            if step(consent, "Share's consent alert") {
                check(app, "check-in consent")
                consent.buttons["Not now"].tap()
            }
        }

        reveal(app, maya)
        maya.tap()
        guard step(app.buttons["Report Maya"], "Maya's dialog again") else { return }
        app.buttons["Report Maya"].tap()
        guard step(app.buttons["Spam"], "the Report dialog") else { return }
        check(app, "report dialog")
        app.buttons["Spam"].tap()
        let mail = app.alerts["Send your report by email"]
        if step(mail, "Report's email alert") {
            // The last state: the alert is left up. (At AX5 its OK sits below
            // the alert's own scroll, and XCTest closes an alert it has to reach
            // into as an "interruption", then fails to find it.)
            check(app, "report email alert")
        }
    }

    // MARK: Your own birdhouse, and none

    @MainActor
    func test4OwnBirdhouse() throws {
        let app = launch(["-onboarded", "YES", "-termsAccepted"])
        guard step(app.buttons["talk.birdhouseMenu"], "Talk") else { return }
        // Start one (a test before may have left one: leave it first).
        app.buttons["talk.birdhouseMenu"].tap()
        let leaveOld = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Leave '")).firstMatch
        if leaveOld.waitForExistence(timeout: 3) {
            leaveOld.tap()
            if step(app.alerts.firstMatch, "the Leave alert") { app.alerts.firstMatch.buttons["Leave"].tap() }
            app.buttons["talk.birdhouseMenu"].tap()
        }
        guard step(app.buttons["Start a birdhouse"], "the menu with no birdhouse") else { return }
        check(app, "menu, no birdhouse", tree: false)
        app.buttons["Start a birdhouse"].tap()
        guard step(app.textFields["birdhouse.name"], "the Start sheet") else { return }
        check(app, "start a birdhouse sheet")
        app.textFields["birdhouse.name"].tap()
        app.textFields["birdhouse.name"].typeText("Camp")
        app.buttons["birdhouse.next"].tap()
        guard step(app.buttons["talk.birdhouseMenu"], "Talk in Camp") else { return }
        check(app, "talk in camp")

        tab(app, "Nearby").tap()
        check(app, "nearby in camp")
        tab(app, "Talk").tap()

        // Big Birdhouse, from Camp's menu.
        app.buttons["talk.birdhouseMenu"].tap()
        let big = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Big Bird'")).firstMatch
        if step(big, "Big Birdhouse in Camp's menu") {
            big.tap()
            if step(app.buttons["bigBirdhouse.buy"], "Big Birdhouse") {
                check(app, "big birdhouse")
                app.buttons["bigBirdhouse.notNow"].tap()
            }
        }

        // Leave Camp: the alert.
        app.buttons["talk.birdhouseMenu"].tap()
        guard step(app.buttons["Leave Camp"], "the menu in Camp") else { return }
        check(app, "menu in camp", tree: false)
        app.buttons["Leave Camp"].tap()
        let leave = app.alerts["Leave Camp?"]
        guard step(leave, "the Leave alert") else { return }
        check(app, "leave alert")
        leave.buttons["Leave"].tap()
        check(app, "talk, no birdhouse")

        app.buttons["talk.birdhouseMenu"].tap()
        if step(app.buttons["Join a birdhouse"], "the menu") {
            app.buttons["Join a birdhouse"].tap()
            if step(app.textFields["birdhouse.invite"], "the Join sheet") {
                check(app, "join a birdhouse sheet")
                app.swipeDown(velocity: .fast)
            }
        }

        // Nearby on its own: Share asks for a locked birdhouse.
        tab(app, "Nearby").tap()
        check(app, "nearby, no birdhouse")
        let share = app.buttons["Share"]
        if step(share, "Share") {
            reveal(app, share)
            share.tap()
            let alert = app.alerts["Share with a locked birdhouse"]
            if step(alert, "the locked-birdhouse alert") {
                check(app, "share needs a birdhouse")
                alert.buttons["OK"].tap()
            }
        }

        // A broken invite link.
        app.open(URL(string: "chirpchirps://join")!)
        let refused = app.alerts["This invite link is not complete"]
        if step(refused, "the broken-invite alert") {
            check(app, "invite link not complete")
            refused.buttons["OK"].tap()
        }
    }

    // MARK: Helpers

    @MainActor
    private func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = args + ["-light", "-seWindow",
                                      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let w = app.windows.firstMatch
        XCTAssertTrue(w.waitForExistence(timeout: 15), "No window")
        // The run proves nothing unless the window really is SE-sized.
        let deadline = Date().addingTimeInterval(5)
        while w.frame != Self.window && Date() < deadline { usleep(200_000) }
        XCTAssertEqual(w.frame, Self.window, "The window is not SE-sized (-seWindow did not take)")
        return app
    }

    /// Waits for `e`; a missing step fails and ends that path.
    @MainActor
    private func step(_ e: XCUIElement, _ what: String) -> Bool {
        if e.waitForExistence(timeout: 10) { return true }
        XCTFail("Could not reach \(what)")
        return false
    }

    @MainActor
    private func person(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    /// A tab by its label: the lowest button so named (Talk's title can say
    /// "Nearby" too, when you are in no birdhouse).
    @MainActor
    private func tab(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        let all = app.buttons.matching(NSPredicate(format: "label == %@", name))
        _ = all.firstMatch.waitForExistence(timeout: 10)
        let found = all.allElementsBoundByIndex
        return found.max { $0.frame.minY < $1.frame.minY } ?? all.firstMatch
    }

    /// Scrolls `e` clear of the tab bar (at AX5 most of a tab sits below the
    /// fold, and a tap there lands on the bar), as a person would.
    @MainActor
    private func reveal(_ app: XCUIApplication, _ e: XCUIElement) {
        let barTop = tab(app, "Talk").frame.minY - 12
        let page = app.scrollViews.firstMatch
        var swipes = 0
        while e.exists, page.exists, swipes < 12, e.frame.maxY > barTop || e.frame.minY < 60 {
            if e.frame.maxY > barTop { page.swipeUp(velocity: .slow) } else { page.swipeDown(velocity: .slow) }
            swipes += 1
        }
    }

    @MainActor
    private func back(_ app: XCUIApplication) {
        let b = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Back to' OR label BEGINSWITH 'Close '")).firstMatch
        if b.waitForExistence(timeout: 3) { b.tap() }
    }

    /// One state: a kept screenshot, then the clipping checks (`tree: false` for
    /// Apple's own menus, which lay themselves out).
    @MainActor
    private func check(_ app: XCUIApplication, _ name: String, tree: Bool = true) {
        usleep(900_000)   // sheets and alerts finish moving
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "AX5 SE \(name)"
        shot.lifetime = .keepAlways
        add(shot)
        guard tree else { return }
        guard let root = try? app.snapshot() else { XCTFail("\(name): no accessibility snapshot"); return }
        for p in Self.problems(in: root, window: Self.window) { XCTFail("\(name): \(p)") }
    }

    private struct Item {
        let what: String
        let frame: CGRect
        let layer: Int        // 0: fixed; else the scroll view it sits in
        let path: [Int]
    }

    private static let leafTypes: Set<XCUIElement.ElementType> = [
        .staticText, .button, .textField, .secureTextField, .switch, .link, .segmentedControl, .slider,
    ]
    private static let scrollTypes: Set<XCUIElement.ElementType> = [.scrollView, .table, .collectionView, .textView]

    @MainActor
    static func problems(in root: XCUIElementSnapshot, window: CGRect) -> [String] {
        var items: [Item] = []
        var problems: [String] = []
        var layers: [Int: CGRect] = [:]
        var nextLayer = 1
        let room = window.insetBy(dx: -1, dy: -1)
        // The system keyboard docks to the whole screen, not the small window,
        // so its area (and the suggestion bar above it) is not judged here.
        func keyboardTop(_ s: XCUIElementSnapshot) -> CGFloat? {
            if s.elementType == .keyboard { return s.frame.minY }
            return s.children.lazy.compactMap(keyboardTop).first
        }
        let systemBelow = keyboardTop(root).map { $0 - 60 } ?? .infinity

        func describe(_ s: XCUIElementSnapshot) -> String {
            let name = !s.identifier.isEmpty ? s.identifier : s.label
            return "\(s.elementType.rawValue)'\(name.prefix(50))' \(Int(s.frame.minX)),\(Int(s.frame.minY)) \(Int(s.frame.width))x\(Int(s.frame.height))"
        }
        func walk(_ s: XCUIElementSnapshot, layer: Int, path: [Int]) {
            if s.elementType == .keyboard { return }   // the system's, docked to the screen
            var layer = layer
            let f = s.frame
            if f.minY >= systemBelow { return }
            if scrollTypes.contains(s.elementType), f.width >= 1, f.height >= 1 {
                if layer == 0 && !room.contains(f) {
                    problems.append("cut off: scroll view \(describe(s)) reaches past the window")
                }
                layer = nextLayer; nextLayer += 1
                layers[layer] = f
            } else if leafTypes.contains(s.elementType), f.width >= 1, f.height >= 1 {
                items.append(Item(what: describe(s), frame: f, layer: layer, path: path))
                if layer == 0 && !room.contains(f) {
                    problems.append("cut off: \(describe(s)) reaches past the window")
                }
            }
            for (i, c) in s.children.enumerated() { walk(c, layer: layer, path: path + [i]) }
        }
        walk(root, layer: 0, path: [])

        // Only what can be seen: inside the window, and inside its scroll view.
        let seen = items.filter { item in
            let view = item.layer == 0 ? window : window.intersection(layers[item.layer] ?? window)
            return view.intersection(item.frame).width > 2 && view.intersection(item.frame).height > 2
        }
        for i in seen.indices {
            for j in seen.indices where j > i {
                let a = seen[i], b = seen[j]
                guard a.layer == b.layer else { continue }
                if a.path.starts(with: b.path) || b.path.starts(with: a.path) { continue }
                let o = a.frame.intersection(b.frame)
                // Over 4 pt both ways: a line's leading overshooting its
                // neighbour by a point or two (Apple's alerts do) is not an overlap.
                if o.width > 4 && o.height > 4 {
                    problems.append("overlap: \(a.what) and \(b.what)")
                }
            }
        }
        return problems
    }
}
