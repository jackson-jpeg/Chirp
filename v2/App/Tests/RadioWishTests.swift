import Foundation
import Testing
@testable import Chirp

/// The two-newcomer walk (2026-12-24): a friend who opened the app to listen was invisible
/// until they talked, and again after every relaunch. The radio's wish is now kept across
/// launches, and Talk brings the radio up on a real birdhouse.
@Suite("The radio comes up for listeners too")
struct RadioWishTests {
    private func defaults() -> UserDefaults {
        let name = "RadioWishTests-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test("A fresh phone has not asked for other phones")
    func fresh() { #expect(RadioWish.wanted(defaults()) == false) }

    @Test("Once asked, the wish survives a relaunch (a new read of the same store)")
    func kept() {
        let d = defaults()
        RadioWish.set(true, d)
        #expect(RadioWish.wanted(d))
    }

    @Test("Talk starts the radio on a real birdhouse, never in Demo Mode or a screenshot run")
    func talkStarts() {
        #expect(RadioWish.startsOnTalk(sandboxed: false, screenshotRun: false))
        #expect(!RadioWish.startsOnTalk(sandboxed: true, screenshotRun: false))
        #expect(!RadioWish.startsOnTalk(sandboxed: false, screenshotRun: true))
    }
}
