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
    static func send(_ target: ReportTarget, reason: AbuseReport.Reason, birdhouse: Birdhouse) {
        let report = AbuseReport(name: target.person.name, peer: target.person.peer?.hex ?? target.person.id,
                                 reason: reason, message: target.message, at: .now)
        withAnimation(.easeOut(duration: 0.25)) { birdhouse.block(target.person.id) }
        if let url = report.mailURL { UIApplication.shared.open(url) }
    }
}

extension View {
    /// Asks why, then reports (and blocks) `target`.
    func reportFlow(_ target: Binding<ReportTarget?>, birdhouse: Birdhouse) -> some View {
        confirmationDialog("Report \(target.wrappedValue?.person.name ?? "")", isPresented: Binding(
            get: { target.wrappedValue != nil }, set: { if !$0 { target.wrappedValue = nil } }
        ), titleVisibility: .visible, presenting: target.wrappedValue) { t in
            ForEach(AbuseReport.Reason.allCases, id: \.self) { reason in
                Button(reason.rawValue) { Reporting.send(t, reason: reason, birdhouse: birdhouse) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { t in
            Text("\(t.person.name) will be blocked, and an email to us opens with your report. We act on every report within 24 hours.")
        }
    }
}
