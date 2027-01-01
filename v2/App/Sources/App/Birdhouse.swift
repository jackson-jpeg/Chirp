import SwiftUI
import ChirpCore

/// A person on the line, as the screens show them.
struct Person: Identifiable, Hashable {
    let id: String
    var name: String
    var palette: BirdPalette
    /// Their start-talking chirp: 0 Finch, 1 Robin, 2 Wren (ChirpCore `Bird.chirp`).
    var chirp: Int = 0
    var isYou = false
    /// Their key fingerprint, for people heard on the air (nil in the demo).
    var peer: PeerID? = nil
    /// They closed ChirpChirps (their phone said so): they cannot hear anyone
    /// talk until they open it again. Texts may still reach them over Bluetooth.
    var appClosed = false
    /// Closed because their phone is locked (it said so).
    var locked = false
    /// How their presence reached you: 0 straight from their phone, 1 through
    /// another phone (`via`, when it is someone you know).
    var hops = 0
    var via: PeerID? = nil

    /// Every field, not just the id: Observation skips telling views about a new
    /// value that is `==` to the old one, so an id-only `==` hid every rename and
    /// recolour (Make your bird's Hop on the line stayed off while you typed your
    /// name, until the keyboard went; InviteWhenAloneTests test4). Hashing stays
    /// on the id, which equal people always share.
    static func == (a: Person, b: Person) -> Bool {
        a.id == b.id && a.name == b.name && a.palette == b.palette && a.chirp == b.chirp
            && a.isYou == b.isYou && a.peer == b.peer && a.appClosed == b.appClosed && a.locked == b.locked
            && a.hops == b.hops && a.via == b.via
    }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// What the screens read. Until the transport and audio are wired in, the app
/// runs on Demo Mode content: the same birdhouse the design files show (Maya, Jon,
/// Priya, Sam on "Ski trip"), entering through this one model. Screen-specific
/// demo content lives next to each screen (`Birdhouse+<Screen>.swift`).
@Observable
final class Birdhouse {
    var birdhouseName: String
    /// Your bird: name, colors and chirp. Saved on every change, so it is
    /// kept across launches (Make your bird edits it in place).
    var you: Person {
        didSet { if you.name != oldValue.name || you.palette != oldValue.palette || you.chirp != oldValue.chirp { Self.saveYou(you) } }
    }
    var others: [Person]
    /// Who has the line right now (nil when it is quiet).
    var talkerID: String?

    init(birdhouseName: String, you: Person, others: [Person], talkerID: String?) {
        self.birdhouseName = birdhouseName
        self.you = you
        let blocked = Birdhouse.loadBlocked()
        self.others = others.filter { !blocked.contains($0.id) }
        self.talkerID = talkerID.flatMap { blocked.contains($0) ? nil : $0 }
    }

    /// People you blocked (App Review 5.1.2(i)). Kept across launches. A
    /// blocked person leaves Nearby, the wire and Chat, and in the transport
    /// ChirpCore's `BlockList` drops their packets both ways.
    private(set) var blockedIDs: Set<String> = Birdhouse.loadBlocked()

    func block(_ id: String) {
        blockedIDs.insert(id)
        others.removeAll { $0.id == id }
        lineEvents.removeAll { $0.personID == id }
        if talkerID == id { talkerID = nil }
        UserDefaults.standard.set(Array(blockedIDs), forKey: "blockedIDs")
    }

    func isBlocked(_ id: String) -> Bool { blockedIDs.contains(id) }

    private static func loadBlocked() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: "blockedIDs") ?? [])
    }

    /// What the demo calls someone who has no name yet. Never a name to keep: friends
    /// would read "You" under your bird (seen in the two-phone walk, 2027-01-01).
    static let demoName = "You"
    func forgetDemoName() { if you.name == Self.demoName { you.name = "" } }

    /// Your saved bird laid over `fallback` (the demo's), field by field.
    static func loadYou(over fallback: Person, from defaults: UserDefaults = .standard) -> Person {
        var p = fallback
        guard let saved = defaults.dictionary(forKey: "you") else { return p }
        if let name = saved["name"] as? String { p.name = name }
        if let pal = saved["palette"] as? String, let match = BirdPalette.all.first(where: { $0.name == pal }) { p.palette = match }
        if let chirp = saved["chirp"] as? Int, (0...2).contains(chirp) { p.chirp = chirp }
        return p
    }

    private static func saveYou(_ p: Person, to defaults: UserDefaults = .standard) {
        defaults.set(["name": p.name, "palette": p.palette.name, "chirp": p.chirp], forKey: "you")
    }

    // MARK: From the air (Mesh)

    /// Texts on every channel, ticks included, as dispatch stored them.
    var texts: [StoredText] = []

    /// Takes the events that change who is here and what was said. Returns
    /// false for the ones it leaves to others (audio, floor, ping, Find...).
    @discardableResult
    func apply(_ event: Dispatch.Event) -> Bool {
        switch event {
        case .presence(let p):
            let id = p.id.hex
            guard !isBlocked(id) else { return true }
            let person = Person(id: id, name: p.name, palette: BirdPalette[p.bird], chirp: Int(p.bird.chirp), peer: p.id,
                                appClosed: p.awaySince != nil, locked: p.locked, hops: Int(p.hops), via: p.via)
            if let i = others.firstIndex(where: { $0.id == id }) {
                if person.appClosed && !others[i].appClosed { note(.closedApp, person) }
                others[i] = person
            } else {
                others.append(person)
                note(.joined, person)
            }
            return true
        case .text(let t):
            guard !isBlocked(t.sender), !texts.contains(where: { $0.id == t.id }) else { return true }
            texts.append(t)
            return true
        case .delivered(let id, let from):
            if let i = texts.firstIndex(where: { $0.id == id }) { texts[i].deliveredTo.insert(from.hex) }
            return true
        default:
            return false
        }
    }

    /// Someone not heard for a while has gone out of range.
    func left(_ peer: PeerID) {
        for p in others where p.peer == peer { note(.outOfRange, p) }
        others.removeAll { $0.peer == peer }
        if let t = talkerID, person(t)?.peer == peer { talkerID = nil }
    }

    /// Who came onto the line and who went out of range, this launch only,
    /// newest last; Chat shows them as pills between the texts.
    private(set) var lineEvents: [LineEvent] = []
    static let lineEventsKept = 50

    func note(_ kind: LineEvent.Kind, _ person: Person, at: Date = .now) {
        lineEvents.append(LineEvent(kind: kind, personID: person.id, name: person.name, at: at))
        if lineEvents.count > Self.lineEventsKept { lineEvents.removeFirst(lineEvents.count - Self.lineEventsKept) }
    }

    /// The others who can hear you talk: not the ones who closed the app.
    var hearing: [Person] { others.filter { !$0.appClosed } }
    /// The others who closed the app, still on the list so you know why.
    var appClosed: [Person] { others.filter(\.appClosed) }

    var everyone: [Person] { [you] + others }
    func person(_ id: String) -> Person? { everyone.first { $0.id == id } }
    var talker: Person? { talkerID.flatMap(person) }

    static let maya = Person(id: "maya", name: "Maya", palette: .yellow)
    static let jon = Person(id: "jon", name: "Jon", palette: .green)
    static let priya = Person(id: "priya", name: "Priya", palette: .lilac)
    static let sam = Person(id: "sam", name: "Sam", palette: .coral)

    /// A real launch: your saved bird, your birdhouse's name (empty until you
    /// start or join one), and nobody else until they are heard. The
    /// pretend friends are only for screenshot runs (`demo`) and Demo Mode,
    /// whose people arrive through the real receive path.
    static func real(birdhouseName: String?) -> Birdhouse {
        Birdhouse(birdhouseName: birdhouseName ?? "",
              you: loadYou(over: Person(id: "you", name: "", palette: .blue, isYou: true)),
              others: [],
              talkerID: nil)
    }

    /// What the screens call the birdhouse when there is none yet.
    var displayName: String { birdhouseName.isEmpty ? "Nearby" : birdhouseName }

    static var demo: Birdhouse {
        Birdhouse(birdhouseName: "Ski trip",
              you: loadYou(over: Person(id: "you", name: "Jackson", palette: .blue, isYou: true)),
              others: [maya, jon, priya],
              talkerID: "maya")
    }
}

/// A friend coming onto the line or going out of range, for Chat's pills.
struct LineEvent: Equatable {
    enum Kind { case joined, outOfRange, closedApp }
    let id = UUID()
    var kind: Kind
    var personID: String
    var name: String
    var at: Date

    /// "Priya joined the line · 9:41", "Jon went out of range · 10:02".
    func words(calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "h:mm"
        let what = switch kind {
        case .joined: "joined the line"
        case .outOfRange: "went out of range"
        case .closedApp: "closed the app"
        }
        return "\(name) \(what) · \(f.string(from: at))"
    }
}
