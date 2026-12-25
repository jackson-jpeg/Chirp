import SwiftUI
import ChirpCore

/// "Maya wants to find you": the only way a find reaches you, on every tab.
/// Nothing runs until Accept; Not now tells them, kindly.
struct FindRequestCard: View {
    @Environment(Router.self) private var router
    @Environment(Birdhouse.self) private var birdhouse
    @Environment(Mesh.self) private var mesh

    private var request: (peer: PeerID, person: Person)? {
        guard mesh.find.line.phase == .idle, let r = mesh.find.line.requests.first,
              let p = birdhouse.others.first(where: { $0.peer == r.peer }) else { return nil }
        return (r.peer, p)
    }

    var body: some View {
        if let request {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    BirdView(palette: request.person.palette)
                        .frame(width: 46, height: 37)
                        .modifier(Flap(rate: 1))
                    Text("\(request.person.name) wants to find you")
                        .font(.nunito(19, .black, relativeTo: .headline))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(FindBird.promise)
                    .font(.nunito(14, .heavy, relativeTo: .footnote))
                    .foregroundStyle(Theme.findSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button("Not now") { mesh.find.notNow(request.peer) }
                        .font(.nunito(17, .black, relativeTo: .headline))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Theme.card, in: Capsule())
                        .accessibilityIdentifier("find.notNow")
                    Button("Accept") {
                        mesh.find.accept(request.peer)
                        router.find(request.person)
                    }
                    .font(.nunito(17, .black, relativeTo: .headline))
                    .foregroundStyle(Theme.findOnButton)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Theme.findButton, in: Capsule())
                    .accessibilityIdentifier("find.accept")
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(Theme.findInk)
            .padding(16)
            .background(Theme.findBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
            .padding(.horizontal, 14)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("find.request")
        }
    }
}

/// While a find is on (or asked), every tab says so, with Stop one tap away.
struct FindOnBanner: View {
    @Environment(Router.self) private var router
    @Environment(Birdhouse.self) private var birdhouse
    @Environment(Mesh.self) private var mesh

    private var who: Person? {
        mesh.find.line.peer.flatMap { peer in birdhouse.others.first { $0.peer == peer } }
    }

    var body: some View {
        if let who, router.overlay != .find {
            HStack(spacing: 10) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 16, weight: .bold))
                Button {
                    router.find(who)
                } label: {
                    Text(words(who.name))
                        .font(.nunito(15, .black, relativeTo: .subheadline))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("find.banner")
                Button("Stop") {
                    mesh.find.stop()
                    mesh.find.seen()
                }
                .font(.nunito(15, .black, relativeTo: .subheadline))
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(Theme.card, in: Capsule())
                .buttonStyle(.plain)
                .accessibilityIdentifier("find.bannerStop")
            }
            .foregroundStyle(Theme.findInk)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Theme.findBackground)
        }
    }

    private func words(_ name: String) -> String {
        if mesh.find.line.isOn {
            let minutes = Int(((mesh.find.secondsLeft ?? FindLine<PeerID>.limit) / 60).rounded(.up))
            return "Finding \(name) · on for you both · \(minutes) min left"
        }
        return "Asking \(name) to find each other"
    }
}
