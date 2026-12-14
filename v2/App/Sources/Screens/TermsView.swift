import SwiftUI

/// The Terms, agreed once before your first birdhouse (Guideline 1.2: people
/// can talk and text strangers on Nearby). Shown over Make your bird during
/// onboarding; Demo Mode needs no agreement because its friends are pretend.
enum Terms {
    static let url = URL(string: "https://chirpchirps.com/terms")!
    private static let key = "termsAcceptedAt"
    /// 1.x's key: someone who agreed there has agreed.
    private static let legacyKey = "com.chirpchirp.termsAcceptedAt"

    static var accepted: Bool {
        accepted(defaults: .standard, arguments: ProcessInfo.processInfo.arguments)
    }

    /// `-freshTerms` (debug builds only) shows the Terms as on a fresh install, whatever this
    /// phone agreed before: the App Review recording plays on Jackson's own iPhone, whose
    /// ChirpChirps agreed long ago, and his data is never wiped for a take. Compiled out of
    /// Release: `honorsFreshTerms` is false there (TermsTests).
    static func accepted(defaults d: UserDefaults, arguments: [String]) -> Bool {
        #if DEBUG
        if arguments.contains("-freshTerms") { return false }
        #endif
        return d.object(forKey: key) != nil || d.object(forKey: legacyKey) != nil
            || arguments.contains("-termsAccepted")
    }

    #if DEBUG
    static let honorsFreshTerms = true
    #else
    static let honorsFreshTerms = false
    #endif

    static func accept() { UserDefaults.standard.set(Date(), forKey: key) }
}

struct TermsView: View {
    var onAgree: () -> Void
    var onBack: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Before you start")
                    .font(.pageTitle)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                rule("person.2", "Be kind. Anyone nearby can hear and read what you send.")
                rule("hand.raised", "No harassment, hate, threats or sexual content. There is zero tolerance for it.")
                rule("flag", "Tap anyone on Nearby, or hold a message in Chat, to block or report them. We act on every report within 24 hours.")
                Link("Read the Terms of Use", destination: Terms.url)
                    .font(.nunito(15, .heavy, relativeTo: .body))
                    .underline()
                    .foregroundStyle(Theme.inkSecondary)
                    .frame(minHeight: 44)
            }
            .padding(24)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                Button("I agree") {
                    Terms.accept()
                    onAgree()
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("terms.agree")
                Button("Back", action: onBack)
                    .buttonStyle(SecondaryButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .screenBackground()
        .interactiveDismissDisabled()
    }

    private func rule(_ symbol: String, _ words: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 28)
            Text(words)
                .font(.nunito(17, .bold, relativeTo: .body))
                .foregroundStyle(Theme.inkBody)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
