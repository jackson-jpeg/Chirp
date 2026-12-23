import Testing
@testable import Chirp

/// Talk's hint while a friend has the line promises nothing the floor does not
/// do: there is no queue, so no "You're up next".
@Suite("Talk's hint while a friend talks")
struct TalkHintTests {
    @Test("Says the line is taken and when to talk")
    func hint() {
        #expect(TalkView.listeningHint("Maya") == "Maya has the line. Talk when it's free.")
        #expect(!TalkView.listeningHint("Maya").contains("next"))
    }
}
