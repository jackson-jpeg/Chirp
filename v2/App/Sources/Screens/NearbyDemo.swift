import SwiftUI

/// How one person is reached, as Nearby shows them.
struct NearbyEntry: Identifiable {
    enum Route: Equatable {
        /// The strength only in the design's fixture; the app measures none.
        case direct(strength: String?)
        /// Nil when the phone in between is nobody on your list.
        case through(Person?)
    }

    var person: Person
    var route: Route
    var distance: String?
    var direction: String?
    /// The arrow's rotation in the file (`rotate(45deg)` and so on; 0 points up).
    var arrowDegrees: Double = 0
    /// Where the scene draws them (the `<g>` translate) and their name label's baseline.
    var sceneCenter: CGPoint?
    var labelBaseline: CGFloat = 132
    /// They are sharing where they are (a check-in to your birdhouse).
    var checkedIn = false

    var id: String { person.id }

    var isDirect: Bool {
        if case .direct = route { return true }
        return false
    }

    var statusText: String {
        let how: String = switch route {
        case .direct(let strength?): "Direct · \(strength)"
        case .direct(nil): "Direct"
        case .through(let p?): "Through \(p.name)'s phone"
        case .through(nil): "Through another phone"
        }
        if person.appClosed { return "App closed · can't hear you talk" }
        return checkedIn ? how + " · sharing where they are" : how
    }

    /// A distance as the rows show it: "40 m", "1.2 km".
    static func metres(_ m: Double) -> String {
        m < 1000 ? "\(Int((m / 10).rounded() * 10)) m" : String(format: "%.1f km", m / 1000)
    }

    var accessibilitySummary: String {
        var parts = [person.name, statusText]
        if let distance { parts.append(distance.replacingOccurrences(of: " m", with: " meters")) }
        if let direction { parts.append(direction) }
        return parts.joined(separator: ", ")
    }
}

extension NearbyEntry {
    /// Someone heard on the air: the route their presence took (ChirpCore
    /// `Roster.Person.hops` and `via`), with no made-up strength or distance.
    static func live(for person: Person, via: Person?) -> NearbyEntry {
        NearbyEntry(person: person, route: person.hops == 0 ? .direct(strength: nil) : .through(via))
    }

    /// Seats on the sky card for people heard on the air (the fixture's seats
    /// are the design's): the direct ones along the solid wire, the relayed ones
    /// on the dotted one beyond. Nobody who closed the app (they cannot hear),
    /// and at most three direct and two relayed; the list below has everyone.
    /// Spread by how many sit on the solid wire, so one or two friends are not
    /// bunched at its start.
    static func directSeats(_ n: Int) -> [CGFloat] {
        switch n {
        case 1: [128]
        case 2: [108, 176]
        default: [96, 146, 196]
        }
    }
    static let relayedSeats: [CGFloat] = [266, 322]
    static func seated(_ entries: [NearbyEntry]) -> [NearbyEntry] {
        let directCount = entries.filter { $0.person.peer != nil && $0.sceneCenter == nil && !$0.person.appClosed && $0.isDirect }.count
        var direct = directSeats(directCount)[...], relayed = relayedSeats[...]
        return entries.map { e in
            guard e.person.peer != nil, e.sceneCenter == nil, !e.person.appClosed else { return e }
            var e = e
            if e.isDirect, let x = direct.popFirst() {
                e.sceneCenter = CGPoint(x: x, y: 80)
                e.labelBaseline = 134
            } else if !e.isDirect, let x = relayed.popFirst() {
                e.sceneCenter = CGPoint(x: x, y: 76)
                e.labelBaseline = 130
            }
            return e
        }
    }

    /// The rows of `Nearby.dc.html`, keyed by person.
    static func demo(for person: Person) -> NearbyEntry {
        switch person.id {
        case Birdhouse.maya.id:
            NearbyEntry(person: person, route: .direct(strength: "strong"), distance: "140 m", direction: "Uphill",
                        arrowDegrees: 45, sceneCenter: CGPoint(x: 124, y: 84), labelBaseline: 136)
        case Birdhouse.jon.id:
            NearbyEntry(person: person, route: .direct(strength: "strong"), distance: "60 m", direction: "Behind you",
                        arrowDegrees: 190, sceneCenter: CGPoint(x: 200, y: 77), labelBaseline: 134)
        case Birdhouse.priya.id:
            NearbyEntry(person: person, route: .through(Birdhouse.jon), distance: "640 m", direction: "Downhill",
                        arrowDegrees: 260, sceneCenter: CGPoint(x: 318, y: 75), labelBaseline: 128)
        default:
            NearbyEntry(person: person, route: .direct(strength: "good"))
        }
    }
}

