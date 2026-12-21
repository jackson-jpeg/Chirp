import Foundation

/// Guideline 1.2 for 2.0 (user-generated content: Nearby lets strangers in
/// range talk and text): filtering, reporting, blocking (Birdhouse) and the
/// Terms. Ported from 1.x's `TextFilter` and `ReportService`, which App Review
/// accepted, and kept here so the rules are tested without a phone.

/// On-device screen for objectionable incoming words. It only classifies:
/// nothing is deleted or rewritten, the chat shows a flagged message behind
/// "Hidden message. Tap to show." Your own messages are never screened.
///
/// Matching is whole-token on lowercased, diacritic-folded, leetspeak-mapped
/// text split on everything that is not a letter or digit (apostrophes are
/// dropped, so "let's" stays one word). `sh1t` is one token; `f.u.c.k` and
/// `f u c k` are caught by re-joining runs of single letters only, so real
/// words are never glued together: 1.x joined any neighbours and flagged
/// "Let's hit the slopes" ("s" + "hit"). `Scunthorpe`, `cockpit`,
/// `therapist` and `grape` are never matched.
public enum TextScreen {
    public static func isObjectionable(_ text: String) -> Bool {
        let tokens = tokenize(text)
        guard !tokens.isEmpty else { return false }
        for start in tokens.indices {
            var combined = ""
            for end in start..<tokens.count {
                // Only fragments are re-joined: a window past one token must
                // be all single letters.
                if end > start, tokens[start...end].contains(where: { $0.count > 1 }) { break }
                combined += tokens[end]
                if combined.count > longestCandidate { break }
                if matches(combined) { return true }
            }
        }
        return false
    }

    static func matches(_ candidate: String) -> Bool {
        if blocked.contains(candidate) { return true }
        for suffix in suffixes where candidate.count > suffix.count && candidate.hasSuffix(suffix) {
            let stem = String(candidate.dropLast(suffix.count))
            if blocked.contains(stem) { return true }
            // "shitting", "fagged": the last consonant doubled before the suffix.
            if let last = stem.last, stem.dropLast().last == last, blocked.contains(String(stem.dropLast())) {
                return true
            }
        }
        return false
    }

    private static let leet: [Character: Character] = ["0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "@": "a", "$": "s"]

    static func tokenize(_ text: String) -> [String] {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        let mapped = String(folded.filter { $0 != "'" && $0 != "\u{2019}" }.map { leet[$0] ?? $0 })
        return mapped.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    /// Modest on purpose: unambiguous slurs and explicit terms, base forms only.
    static let blocked: Set<String> = [
        "nigger", "nigga", "chink", "gook", "spic", "kike", "wetback", "beaner",
        "faggot", "fag", "tranny", "dyke",
        "retard", "retarded",
        "cunt", "whore", "slut", "cock", "dick", "pussy",
        "rape", "rapist", "molest", "pedophile", "pedo",
        "lynch", "genocide",
        "fuck", "shit", "bitch", "bastard", "asshole",
    ]
    static let suffixes = ["s", "es", "ed", "ing", "er", "ers", "in", "y"]
    private static let longestCandidate = (blocked.map(\.count).max() ?? 0) + (suffixes.map(\.count).max() ?? 0)
}

/// A report of someone nearby. With no servers, a report blocks them on this
/// phone and opens a prefilled email to the published support address, which
/// the Terms (chirpchirps.com/terms) commit to acting on within 24 hours.
public struct AbuseReport: Equatable, Sendable {
    public static let address = "support@unpossible.studio"

    public enum Reason: String, CaseIterable, Sendable {
        case harassment = "Harassment or bullying"
        case hate = "Hate or slurs"
        case sexual = "Sexual content"
        case threats = "Threats or violence"
        case spam = "Spam"
        case other = "Something else"
    }

    public var name: String
    /// Their key's hex (`PeerID.hex`): what makes a report actionable, since
    /// anyone can type any name.
    public var peer: String
    public var reason: Reason
    /// The message being reported, when there is one.
    public var message: String?
    public var at: Date

    public init(name: String, peer: String, reason: Reason, message: String? = nil, at: Date) {
        self.name = name
        self.peer = peer
        self.reason = reason
        self.message = message
        self.at = at
    }

    public static let subject = "ChirpChirps report"

    /// The report itself: what the email carries, and what Copy report copies
    /// when this phone cannot send email.
    public var body: String {
        var body = """
        Reported person: \(name)
        Their key: \(peer)
        Reason: \(reason.rawValue)
        When: \(ISO8601DateFormatter().string(from: at))
        """
        if let message, !message.isEmpty { body += "\nTheir message:\n\(message.prefix(500))" }
        body += "\n\nAnything else we should know:\n"
        return body
    }

    public var mailURL: URL? {
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = Self.address
        c.queryItems = [URLQueryItem(name: "subject", value: Self.subject),
                        URLQueryItem(name: "body", value: body)]
        return c.url
    }
}
