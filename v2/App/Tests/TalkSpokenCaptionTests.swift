import Foundation
import Testing
import ChirpCore
@testable import Chirp

/// What VoiceOver reads for Talk's caption card: the words really heard, never
/// the design's sample sentence, and "is talking" until there are words.
@Suite("Talk's caption, read aloud")
struct TalkSpokenCaptionTests {
    @Test("Your own caption, or that you are talking")
    func yours() {
        #expect(TalkView.spokenCaption(who: "You", said: "meet at the lift", card: .captioning)
                == "Live caption. You: meet at the lift")
        #expect(TalkView.spokenCaption(who: "You", said: nil, card: .captioning) == "You are talking.")
        #expect(TalkView.spokenCaption(who: "You", said: "  ", card: .captioning) == "You are talking.")
        #expect(TalkView.spokenCaption(who: "You", said: nil, card: .hidden) == "You are talking.")
    }

    @Test("A friend's caption, the placeholder, and each card state")
    func theirs() {
        #expect(TalkView.spokenCaption(who: "Maya", said: "\u{2026}", card: .captioning) == "Maya is talking.")
        #expect(TalkView.spokenCaption(who: "Maya", said: "come up", card: .captioning) == "Live caption. Maya: come up")
        #expect(TalkView.spokenCaption(who: "Maya", said: "x", card: .offer) == "Maya is talking. Captions are not on yet.")
        #expect(TalkView.spokenCaption(who: "Maya", said: nil, card: .denied) == "Maya is talking. Captions are off in Settings.")
        #expect(TalkView.spokenCaption(who: "Maya", said: nil, card: .unavailable)
                == "Maya is talking. Captions are not available for your language yet.")
    }

    @Test("The design's sentence is never what a real talker hears read back")
    func neverTheFixture() {
        #expect(!TalkView.spokenCaption(who: "You", said: nil, card: .captioning).contains(TalkDemo.holdCaption))
    }
}
