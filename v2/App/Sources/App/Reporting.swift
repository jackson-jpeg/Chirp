import ChirpCore
import SwiftUI
import UIKit

/// Report (Guideline 1.2): from a person on Nearby or a message in Chat. With
/// no servers, a report blocks them on this phone and opens a prefilled email
/// to the published support address (ChirpCore `AbuseReport`). The Terms
/// commit to acting on reports within 24 hours.
struct ReportTarget: Identifiable {
    let person: Person
    /// The message being reported, when there is one.
    var message: String?
    var id: String { person.id + "|" + (message ?? "") }
}

@MainActor
enum Reporting {
    /// `onMailUnavailable` runs when the email cannot be opened (no Mail
    /// account), so the caller can show the address to copy. The block stands.
    static func send(_ target: ReportTarget, reason: AbuseReport.Reason, birdhouse: Birdhouse,
                     onMailUnavailable: @escaping @MainActor () -> Void = {}) {
        let report = AbuseReport(name: target.person.name, peer: target.person.peer?.hex ?? target.person.id,
                                 reason: reason, message: target.message, at: .now)
        withAnimation(.easeOut(duration: 0.25)) { birdhouse.block(target.person.id) }
        guard let url = report.mailURL else { onMailUnavailable(); return }
        UIApplication.shared.open(url) { opened in
            if !opened { onMailUnavailable() }
        }
    }
}

/// Shown when the report email cannot open: the address, with a Copy button.
private struct ReportFlow: ViewModifier {
    @Binding var target: ReportTarget?
    let birdhouse: Birdhouse
    @State private var mailUnavailable = false

    func body(content: Content) -> some View {
        content
            .alert("Send your report by email", isPresented: $mailUnavailable) {
                Button("Copy address") { UIPasteboard.general.string = AbuseReport.address }
                Button("OK", role: .cancel) {}
            } message: {
                Text("This phone has no email account set up. The person is blocked. To finish your report, email \(AbuseReport.address) and tell us what happened.")
            }
            .modifier(Dialog(target: $target, birdhouse: birdhouse, mailUnavailable: $mailUnavailable))
    }
}

private struct Dialog: ViewModifier {
    @Binding var target: ReportTarget?
    let birdhouse: Birdhouse
    @Binding var mailUnavailable: Bool

    func body(content: Content) -> some View {
        content.reportDialog($target, birdhouse: birdhouse, mailUnavailable: $mailUnavailable)
    }
}

extension View {
    /// Asks why, then reports (and blocks) `target`. If the email cannot
    /// open, an alert shows the support address with a Copy button.
    func reportFlow(_ target: Binding<ReportTarget?>, birdhouse: Birdhouse) -> some View {
        modifier(ReportFlow(target: target, birdhouse: birdhouse))
    }

    fileprivate func reportDialog(_ target: Binding<ReportTarget?>, birdhouse: Birdhouse,
                                  mailUnavailable: Binding<Bool>) -> some View {
        confirmationDialog("Report \(target.wrappedValue?.person.name ?? "")", isPresented: Binding(
            get: { target.wrappedValue != nil }, set: { if !$0 { target.wrappedValue = nil } }
        ), titleVisibility: .visible, presenting: target.wrappedValue) { t in
            ForEach(AbuseReport.Reason.allCases, id: \.self) { reason in
                Button(reason.rawValue) {
                    Reporting.send(t, reason: reason, birdhouse: birdhouse) {
                        // Set after the dialog has finished closing: SwiftUI drops an
                        // alert presented while a confirmationDialog is dismissing.
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(450))
                            mailUnavailable.wrappedValue = true
                        }
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { t in
            Text("\(t.person.name) will be blocked, and an email to us opens with your report. We act on every report within 24 hours.")
        }
    }
}
