import ChirpCore
import MessageUI
import SwiftUI
import UIKit

/// Report (Guideline 1.2): from a person on Nearby or a message in Chat. With
/// no servers, a report blocks them on this phone and sends a prefilled email
/// to the published support address (ChirpCore `AbuseReport`). The Terms
/// commit to acting on reports within 24 hours.
///
/// How the email goes (2.0.1): Mail's own composer inside the app when this
/// phone can send with Mail. Otherwise an alert: Copy report, Copy address,
/// and Open email app (a mailto link, for Gmail and other mail apps). Opening
/// the mailto link straight away, as 2.0.0 does, lands on Mail's account setup
/// when Mail is installed with no account, and the report never leaves.
struct ReportTarget: Identifiable {
    let person: Person
    /// The message being reported, when there is one.
    var message: String?
    var id: String { person.id + "|" + (message ?? "") }
}

/// A report waiting to be sent, for the composer sheet or the fallback alert.
struct PendingReport: Identifiable {
    let id = UUID()
    let report: AbuseReport
}

@MainActor
enum Reporting {
    /// Blocks the person and returns the report to send. The block stands
    /// whatever happens to the email.
    static func block(_ target: ReportTarget, reason: AbuseReport.Reason,
                      birdhouse: Birdhouse) -> AbuseReport {
        let report = AbuseReport(name: target.person.name, peer: target.person.peer?.hex ?? target.person.id,
                                 reason: reason, message: target.message, at: .now)
        withAnimation(.easeOut(duration: 0.25)) { birdhouse.block(target.person.id) }
        return report
    }

    /// True when Mail can send from this phone, so the in-app composer works.
    static var canCompose: Bool { MFMailComposeViewController.canSendMail() }
}

private struct ReportFlow: ViewModifier {
    @Binding var target: ReportTarget?
    let birdhouse: Birdhouse
    @State private var composing: PendingReport?
    @State private var fallback: PendingReport?
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .sheet(item: $composing) { p in
                ReportComposer(report: p.report).ignoresSafeArea()
            }
            .alert("Send your report by email", isPresented: Binding(
                get: { fallback != nil }, set: { if !$0 { fallback = nil } }
            ), presenting: fallback) { p in
                Button("Copy report") {
                    UIPasteboard.general.string = "To: \(AbuseReport.address)\n\n\(p.report.body)"
                }
                Button("Copy address") { UIPasteboard.general.string = AbuseReport.address }
                if let url = p.report.mailURL {
                    Button("Open email app") { openURL(url) }
                }
                Button("OK", role: .cancel) {}
            } message: { _ in
                Text("The person is blocked. Mail isn't set up on this phone, so send your report to \(AbuseReport.address) from any email app. Copy report copies the details to paste in.")
            }
            .modifier(Dialog(target: $target, birdhouse: birdhouse) { report in
                if Reporting.canCompose {
                    composing = PendingReport(report: report)
                } else {
                    fallback = PendingReport(report: report)
                }
            })
    }
}

private struct Dialog: ViewModifier {
    @Binding var target: ReportTarget?
    let birdhouse: Birdhouse
    let send: @MainActor (AbuseReport) -> Void

    func body(content: Content) -> some View {
        content.reportDialog($target, birdhouse: birdhouse, send: send)
    }
}

/// Mail's composer, prefilled with the report. Dismisses itself when sent,
/// saved or cancelled.
private struct ReportComposer: UIViewControllerRepresentable {
    let report: AbuseReport
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: { dismiss() }) }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let vc = MFMailComposeViewController()
        vc.mailComposeDelegate = context.coordinator
        vc.setToRecipients([AbuseReport.address])
        vc.setSubject(AbuseReport.subject)
        vc.setMessageBody(report.body, isHTML: false)
        return vc
    }

    func updateUIViewController(_ vc: MFMailComposeViewController, context: Context) {}

    @MainActor
    // MessageUI calls its delegate on the main thread but does not mark the
    // protocol @MainActor; @preconcurrency checks that at run time.
    final class Coordinator: NSObject, @preconcurrency MFMailComposeViewControllerDelegate {
        let dismiss: @MainActor () -> Void
        init(dismiss: @escaping @MainActor () -> Void) { self.dismiss = dismiss }

        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult, error: Error?) {
            dismiss()
        }
    }
}

extension View {
    /// Asks why, then reports (and blocks) `target`: Mail's composer when it
    /// can send, else an alert to copy the report and the address.
    func reportFlow(_ target: Binding<ReportTarget?>, birdhouse: Birdhouse) -> some View {
        modifier(ReportFlow(target: target, birdhouse: birdhouse))
    }

    fileprivate func reportDialog(_ target: Binding<ReportTarget?>, birdhouse: Birdhouse,
                                  send: @escaping @MainActor (AbuseReport) -> Void) -> some View {
        confirmationDialog("Report \(target.wrappedValue?.person.name ?? "")", isPresented: Binding(
            get: { target.wrappedValue != nil }, set: { if !$0 { target.wrappedValue = nil } }
        ), titleVisibility: .visible, presenting: target.wrappedValue) { t in
            ForEach(AbuseReport.Reason.allCases, id: \.self) { reason in
                Button(reason.rawValue) {
                    let report = Reporting.block(t, reason: reason, birdhouse: birdhouse)
                    // Presented after the dialog has finished closing: SwiftUI drops a
                    // sheet or alert presented while a confirmationDialog is dismissing.
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(450))
                        send(report)
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { t in
            Text("\(t.person.name) will be blocked, and an email to us opens with your report. We act on every report within 24 hours.")
        }
    }
}
