import Foundation
import Network
import Testing
@testable import Chirp

/// The two-newcomer walk (2026-12-24): alone on Talk, "Just you on the line" read the same
/// whether the phone was looking or not, and with Local Network turned off nobody was ever
/// found and nothing said why. Talk's status now says which it is.
@Suite("Talk says whether it is looking for friends")
struct LineStatusTests {
    typealias T = TalkView

    @Test("Alone with the radio up: it says it is looking")
    func looking() {
        #expect(T.statusWords(hearing: 0, closed: nil, holding: false, radio: .looking)
                == "Just you on the line · looking for friends nearby")
    }

    @Test("Alone with the radio off (demo, screenshots): unchanged")
    func off() {
        #expect(T.statusWords(hearing: 0, closed: nil, holding: false, radio: .off) == "Just you on the line")
    }

    @Test("Local Network off: says so, whatever else is true")
    func blocked() {
        for n in [0, 2] {
            for holding in [false, true] {
                #expect(T.statusWords(hearing: n, closed: nil, holding: holding, radio: .blocked)
                        == "Can't find anyone: Local Network is off")
            }
        }
    }

    @Test("Holding alone no longer says 0 hearing you")
    func holdingAlone() {
        #expect(T.statusWords(hearing: 0, closed: nil, holding: true, radio: .looking)
                == "You have the line · nobody nearby yet")
        #expect(T.statusWords(hearing: 2, closed: nil, holding: true, radio: .looking)
                == "You have the line · 2 hearing you")
    }

    @Test("With friends, the line reads as before")
    func friends() {
        #expect(T.statusWords(hearing: 1, closed: nil, holding: false, radio: .looking)
                == "You + 1 on the line · all in range")
        #expect(T.statusWords(hearing: 0, closed: "Jon closed the app", holding: false, radio: .looking)
                == "Just you on the line · Jon closed the app")
    }

    @Test("Only the policy-denied DNS error means Local Network is off")
    func policyDenied() {
        #expect(RadioWish.blocked(by: .waiting(.dns(RadioWish.policyDenied))))
        #expect(RadioWish.blocked(by: .failed(.dns(RadioWish.policyDenied))))
        #expect(!RadioWish.blocked(by: .waiting(.dns(-65569))))
        #expect(!RadioWish.blocked(by: .ready))
    }

    @Test("No em dash in any status line")
    func noEmDash() {
        for radio in [T.LineRadio.off, .looking, .blocked] {
            for n in [0, 1] {
                for holding in [false, true] {
                    #expect(!T.statusWords(hearing: n, closed: "Jon closed the app", holding: holding, radio: radio)
                        .contains("\u{2014}"))
                }
            }
        }
    }
}
