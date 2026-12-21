import Foundation
import Testing
@testable import ChirpCore

@Suite struct TextScreenTests {
    @Test func plainWordsAndTheirInflectionsAreCaught() {
        for s in ["what the fuck", "FUCKING hell", "this is shit", "shitting me", "you bitch!"] {
            #expect(TextScreen.isObjectionable(s), "\(s)")
        }
    }

    @Test func evasionsAreCaught() {
        for s in ["f.u.c.k off", "f u c k", "sh1t", "$hit", "fück"] {
            #expect(TextScreen.isObjectionable(s), "\(s)")
        }
    }

    @Test func innocentWordsThatContainABlockedOneAreNot() {
        for s in ["Scunthorpe", "the cockpit", "my therapist", "grapes", "Dickens", "assess the class",
                  "meet at the lodge at 4", "Powder day!", "Hitchcock", "shuttle",
                  "Let's hit the slopes", "it's hit or miss", "Let\u{2019}s hit it", "a s s e s s"] {
            #expect(!TextScreen.isObjectionable(s), "\(s)")
        }
    }

    @Test func emptyAndPunctuationAreNot() {
        #expect(!TextScreen.isObjectionable(""))
        #expect(!TextScreen.isObjectionable("?!..."))
    }
}

@Suite struct AbuseReportTests {
    @Test func theEmailCarriesTheKeyReasonAndMessage() throws {
        let r = AbuseReport(name: "Mallory", peer: "abcdef0123", reason: .hate, message: "something vile", at: t0)
        let url = try #require(r.mailURL)
        let c = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(c.scheme == "mailto" && c.path == AbuseReport.address)
        let body = try #require(c.queryItems?.first { $0.name == "body" }?.value)
        #expect(body.contains("abcdef0123") && body.contains("Hate or slurs") && body.contains("something vile"))
    }

    @Test func aPersonReportHasNoMessageLine() throws {
        let r = AbuseReport(name: "Mallory", peer: "abc", reason: .spam, at: t0)
        let url = try #require(r.mailURL)
        let body = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "body" }?.value)
        #expect(!body.contains("Their message"))
    }

    /// The in-app composer and Copy report use `body` and `subject`; the
    /// mailto link must carry exactly the same report.
    @Test func theComposerAndTheLinkCarryTheSameReport() throws {
        let r = AbuseReport(name: "Mallory", peer: "abcdef0123", reason: .threats, message: "see you", at: t0)
        let url = try #require(r.mailURL)
        let c = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(c.queryItems?.first { $0.name == "body" }?.value == r.body)
        #expect(c.queryItems?.first { $0.name == "subject" }?.value == AbuseReport.subject)
        #expect(r.body.hasPrefix("Reported person: Mallory\nTheir key: abcdef0123\nReason: Threats or violence"))
    }
}
