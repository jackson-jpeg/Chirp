import Foundation
import Testing
@testable import Chirp

/// The Terms gate (Guideline 1.2) and the debug-only `-freshTerms` flag the App Review
/// recording uses on Jackson's iPhone. In a Release build the flag does nothing: the
/// `#if DEBUG` block is not compiled, and `honorsFreshTerms` says which build this is.
@Suite("Terms before the first birdhouse")
struct TermsTests {
    private func defaults(agreed: Bool, legacy: Bool = false) -> UserDefaults {
        let name = "TermsTests-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        if agreed { d.set(Date(), forKey: "termsAcceptedAt") }
        if legacy { d.set(Date(), forKey: "com.chirpchirp.termsAcceptedAt") }
        return d
    }

    @Test("Asks until agreed, then never again; 1.x's agreement counts")
    func storedAgreement() {
        #expect(!Terms.accepted(defaults: defaults(agreed: false), arguments: []))
        #expect(Terms.accepted(defaults: defaults(agreed: true), arguments: []))
        #expect(Terms.accepted(defaults: defaults(agreed: false, legacy: true), arguments: []))
    }

    @Test("-freshTerms shows the Terms again in a debug build, and only there")
    func freshTermsIsDebugOnly() {
        let agreed = defaults(agreed: true, legacy: true)
        let shown = !Terms.accepted(defaults: agreed, arguments: ["-freshTerms"])
        #expect(shown == Terms.honorsFreshTerms)
        #if DEBUG
        #expect(Terms.honorsFreshTerms)
        #else
        #expect(!Terms.honorsFreshTerms)
        #endif
    }
}
