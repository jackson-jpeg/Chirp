import XCTest

extension XCUIApplication {
    /// Make your bird's name field, found by its identifier. On iOS 27 the
    /// field no longer carries its title ("Name") as a label, only the
    /// placeholder "Your name", so `textFields["Name"]` finds nothing (run 15).
    @MainActor
    var makeBirdName: XCUIElement { textFields["makeBird.name"] }

    /// Gives the bird a name only when the field is empty. On a shared
    /// simulator the field can arrive filled (an earlier demo run saved
    /// "You"), and typing would only append.
    @MainActor
    func nameBirdIfEmpty(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        agreeToTermsIfAsked()
        let field = makeBirdName
        XCTAssertTrue(field.waitForExistence(timeout: 5), "No name field on Make your bird", file: file, line: line)
        let value = field.value as? String ?? ""
        if value.isEmpty || value == field.placeholderValue {
            type(name, into: field, file: file, line: line)
        }
    }

    /// The Terms come up once, over Make your bird, before the first
    /// birdhouse (Guideline 1.2). A simulator that agreed before skips it.
    @MainActor
    func agreeToTermsIfAsked() {
        let agree = buttons["terms.agree"]
        if agree.waitForExistence(timeout: 2) { agree.tap() }
    }

    /// Taps a field and types into it once it has the keyboard, then checks the
    /// text landed. On Xcode Cloud's slower simulator, typing straight after the
    /// tap went nowhere: the invite field was still empty when Join was tapped
    /// (run 7, BirdhouseJoinTests). One retry, then a plain failure.
    @MainActor
    func type(_ text: String, into field: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for attempt in 1...2 {
            field.tap()
            _ = keyboards.firstMatch.waitForExistence(timeout: 5)
            field.typeText(text)
            let value = field.value as? String ?? ""
            if value.contains(text.suffix(8)) { return }
            if attempt == 2 {
                XCTFail("Typing into the field did not land (it holds \"\(value)\")", file: file, line: line)
            }
        }
    }
}
