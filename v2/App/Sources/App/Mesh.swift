import ChirpCore
import Foundation
import Observation

/// The app's side of dispatch: one ChirpCore `Dispatch`, fed every packet
/// the transport hands over, with what it returns sent back out and its
/// events applied to the birdhouse.
///
/// - Relay copies go to every link but the one they came in on; acks to
///   every link; catch-up answers only to the phone that asked.
/// - A signed presence goes out every `presenceInterval` while the radio
///   runs, so other phones learn this phone's keys (no presence, no message).
/// - Nothing here starts the radio: that is still the first hold to talk
///   (5.1.1(iv)).
@MainActor
@Observable
final class Mesh {
    static let presenceInterval: Duration = .seconds(3)

    private(set) var dispatch: Dispatch
    @ObservationIgnored private let transport: Transport
    @ObservationIgnored private weak var birdhouse: Birdhouse?
    /// Events the birdhouse does not take (audio, floor, ping, Find, photos),
    /// for the audio engine and the screens that use them.
    @ObservationIgnored var onEvent: ((Dispatch.Event) -> Void)?
    /// Someone not heard for a while went out of range (the floor lets go of them).
    @ObservationIgnored var onPeerGone: ((PeerID) -> Void)?
    @ObservationIgnored private var heartbeat: Task<Void, Never>?
    /// True while the app is not on screen: what arrives (over Bluetooth)
    /// becomes a notification instead.
    @ObservationIgnored var inBackground = false
    @ObservationIgnored private var alerts = LockedAlerts()
    /// The Lock Screen and Dynamic Island card (item 7).
    @ObservationIgnored let liveCard = LiveCardController()

    /// Find 2.1: asks, accepts, the find that is on, and its ranging.
    let find = FindCenter()

    /// Friends' check-ins: where each one is, until they stop or it runs out.
    /// Memory only.
    private(set) var checkIns = CheckInBoard()

    /// The birdhouse's roll call and anyone asking for help. Memory only.
    private(set) var rollCalls = RollCallBoard()
    /// The last ping from a friend, for Talk's "Maya pinged you" line.
    private(set) var lastPing: (from: PeerID, at: Date)?

    /// Your birdhouses: the one Talk is on and, with Big Birdhouse, others kept
    /// to switch back to (ChirpCore `SavedBirdhouses`). Only the current one is
    /// joined on the radio. Their keys are kept in the Keychain, as invite links.
    private(set) var saved = SavedBirdhouses()
    @ObservationIgnored private let birdhouseStore: BirdhouseStore?
    /// Big Birdhouse is owned (kept in step with `Store.unlocked` by ChirpApp).
    var bigBirdhouse = false

    /// Your birdhouse: the locked channel you started or joined by invite.
    var birdhouseChannel: Channel? { saved.current }
    /// Kept birdhouses Talk's menu offers to switch to (none without Big Birdhouse).
    var otherBirdhouses: [Channel] { saved.switchable(unlocked: bigBirdhouse) }

    /// The channel Talk and Chat are on: the demo birdhouse while the demo runs,
    /// else your birdhouse, else Nearby.
    var talkChannel: ChannelID {
        if inDemo { return DemoBirdhouse.channel.id }
        return birdhouseChannel?.id ?? .nearby
    }

    /// You started your birdhouse rather than joined it. Only the starter is
    /// ever asked about Big Birdhouse (joiners never see a price).
    var startedBirdhouse: Bool { saved.startedCurrent }
    /// Builds up to 202611172156 kept one started ID; now a list.
    private static let legacyStartedKey = "startedBirdhouseID"
    private static let startedKey = "startedBirdhouseIDs"

    /// Birds in your birdhouse as this phone sees it: you plus everyone proved on
    /// it, never anyone blocked (ChirpCore `BigBirdhouse`).
    var birdhouseBirds: Int {
        guard let id = birdhouseChannel?.id else { return 1 }
        return BigBirdhouse.birds(members: (dispatch.members[id] ?? []).subtracting(dispatch.blocked).count)
    }

    /// What starting or joining `channel` does now (free asks before leaving).
    func joining(_ channel: Channel) -> SavedBirdhouses.Join { saved.join(channel, unlocked: bigBirdhouse) }

    /// Starts using `channel` as your birdhouse (nil leaves the current one),
    /// and keeps it. With Big Birdhouse the one you were on is kept too.
    /// `fromWelcome`: the one this phone still held becomes the way back.
    func setBirdhouse(_ channel: Channel?, started: Bool = false, fromWelcome: Bool = false) {
        let old = saved
        if let channel {
            saved.use(channel, started: started, unlocked: bigBirdhouse, fromWelcome: fromWelcome)
        } else {
            saved.leaveCurrent()
        }
        applyBirdhouse(from: old)
    }

    /// Talk's menu: back onto a kept birdhouse.
    func switchBirdhouse(to id: ChannelID) {
        let old = saved
        guard saved.switchTo(id, unlocked: bigBirdhouse) != nil else { return }
        applyBirdhouse(from: old)
    }

    /// You and settings' "Go back to X".
    func goBackToBirdhouse() {
        let old = saved
        guard saved.goBack(unlocked: bigBirdhouse) != nil else { return }
        applyBirdhouse(from: old)
    }

    /// Joins the current birdhouse on the radio (leaving the one before) and
    /// keeps the list.
    private func applyBirdhouse(from old: SavedBirdhouses) {
        if let was = old.current, was.id != saved.current?.id { dispatch.leave(was.id) }
        if let now = saved.current, now.id != old.current?.id { dispatch.join(now) }
        syncLiveCard()
        guard let birdhouseStore else { return }
        birdhouseStore.save(saved.current)
        birdhouseStore.saveOthers(saved.others)
        birdhouseStore.saveWayBack(saved.wayBack)
        UserDefaults.standard.removeObject(forKey: Self.legacyStartedKey)
        UserDefaults.standard.set(saved.started.map(\.uuid.uuidString).sorted(), forKey: Self.startedKey)
    }

    private static func loadStarted() -> Set<ChannelID> {
        let d = UserDefaults.standard
        var ids = d.stringArray(forKey: startedKey) ?? []
        if let one = d.string(forKey: legacyStartedKey) { ids.append(one) }
        return Set(ids.compactMap(UUID.init(uuidString:)).map(ChannelID.init))
    }

    init(identity: LocalIdentity, birdhouse: Birdhouse, transport: Transport, birdhouseStore: BirdhouseStore? = nil) {
        let you = birdhouse.you
        dispatch = Dispatch(identity: identity, name: you.name,
                            bird: Bird(palette: UInt8(you.palette.index), chirp: UInt8(you.chirp)) ?? .default)
        self.transport = transport
        self.birdhouse = birdhouse
        self.birdhouseStore = birdhouseStore
        if let birdhouseStore {
            saved = SavedBirdhouses(current: birdhouseStore.load(), others: birdhouseStore.loadOthers(),
                                    started: Self.loadStarted(), wayBack: birdhouseStore.loadWayBack())
            if let current = saved.current { dispatch.join(current) }
        }
        transport.onPacket = { [weak self] packet, link in self?.receive(packet, from: link) }
        transport.onSignal = { [weak self] peer, dBm in self?.signal(peer, dBm) }
        syncBlocked()
        find.send = { [weak self] m, peer in
            self?.send { try $0.toFriend(.find, m.encode(), peer: peer, now: .now) }
        }
        find.chirpOf = { [weak self] peer in self?.dispatch.roster.person(peer).map { Int($0.bird.chirp) } ?? 0 }
        find.inDemo = { [weak self] in self?.inDemo ?? false }
        find.fallbackOf = { [weak self] peer in self?.fallback(for: peer) ?? .outOfRange(lastSeen: nil) }
    }

    // MARK: The flock

    /// Everybody in your group in reach, as birds on Talk's branch (ChirpCore `Flock`).
    private(set) var flock = Flock()
    /// What just happened on the branch, for the sound and VoiceOver.
    @ObservationIgnored var onFlock: ((Flock.Change) -> Void)?
    @ObservationIgnored private var flockChannel: ChannelID?

    /// The group on Talk: your birdhouse's people, or on Nearby everyone heard.
    private var flockPeople: [Roster.Person] {
        let all = dispatch.roster.visible(excluding: dispatch.blocked)
        let channel = talkChannel
        guard channel != .nearby else { return all }
        return all.filter { dispatch.members[channel]?.contains($0.id) == true }
    }

    private func updateFlock(now: Date = .now) {
        if flockChannel != talkChannel {
            // Another birdhouse is another branch: nobody flew anywhere.
            flockChannel = talkChannel
            flock.clear()
        }
        var next = flock
        let changes = next.update(flockPeople, now: now)
        if next != flock { flock = next }
        guard !inBackground else { return }
        for c in changes { onFlock?(c) }
    }

    /// A Bluetooth reading: the bird's size, and proof that a sleeping phone is still here.
    private func signal(_ peer: PeerID, _ dBm: Int, now: Date = .now) {
        guard dBm < 0, dispatch.roster.person(peer) != nil else { return }
        flock.read(peer, dBm: dBm, now: now)
        dispatch.stillHere(peer, now: now)
    }

    // MARK: In

    func receive(_ packet: Packet, from link: PeerID) {
        syncBlocked()
        let out = dispatch.receive(packet, from: link, now: .now)
        if let relay = out.relay { transport.send(relay, except: link) }
        for p in out.broadcast { emit(p) }
        for p in out.reply { transport.send(p, to: link) }
        for e in out.events {
            liveCard.apply(e) { [dispatch] peer in
                dispatch.roster.person(peer).map { ($0.name, $0.bird.palette) }
            }
            if inBackground,
               let alert = alerts.alert(for: e, now: .now, name: { [dispatch] in dispatch.roster.person($0)?.name }) {
                Notifier.post(alert)
            }
            if case .find(let m, let from) = e {
                find.received(m, from: from)
            } else if case .checkIn(let m, let from, let channel) = e {
                checkIns.apply(m, from: from, channel: channel, now: .now)
            } else if case .rollCall(let r, let from, let channel) = e {
                rollCalls.apply(r, from: from, channel: channel, now: .now)
            } else if case .help(let h, let from, _) = e {
                rollCalls.apply(h, from: from)
            } else if case .ping(let from) = e {
                lastPing = (from, .now)
                if !inBackground { ChirpPlayer.ping(dispatch.roster.person(from).map { Int($0.bird.chirp) } ?? 0) }
            } else if birdhouse?.apply(e) != true {
                onEvent?(e)
            }
        }
        if out.events.contains(where: { if case .presence = $0 { true } else if case .friend = $0 { true } else { false } }) { updateFlock() }
    }

    // MARK: Find

    /// What the line knows about `peer`, for Find without a precision fix.
    func fallback(for peer: PeerID?) -> Find.Fallback {
        Find.fallback(for: peer.flatMap { dispatch.roster.person($0) }, lastSeen: nil, now: .now)
    }

    // MARK: Out

    /// Your name and bird, after Make your bird changes them.
    func youChanged(_ you: Person) {
        dispatch.name = you.name
        dispatch.bird = Bird(palette: UInt8(you.palette.index), chirp: UInt8(you.chirp)) ?? dispatch.bird
    }

    /// The birdhouse owns the block list (and saves it); dispatch follows it, so a
    /// block applies to the router, relaying and catch-up from the next packet.
    private func syncBlocked() {
        guard let birdhouse else { return }
        let wanted = Set(birdhouse.blockedIDs.compactMap(PeerID.init(hex:)))
        if wanted != dispatch.blocked { dispatch.setBlocked(wanted) }
        for p in wanted where checkIns.entries[p] != nil { checkIns.forget(p) }
        for p in wanted where rollCalls.heardFrom.contains(p) || rollCalls.ask?.from == p { rollCalls.forget(p) }
    }

    // MARK: Check-in

    /// A check-in goes to the locked channels this phone is on (the birdhouse),
    /// never Nearby or an open channel. With none, there is no one to share with.
    var canCheckIn: Bool { !dispatch.birdhouseChannels.isEmpty }

    func sendCheckIn(latitude: Double, longitude: Double, accuracy: Double, state: CheckInState) {
        for channel in dispatch.birdhouseChannels {
            send { try $0.checkInPosition(latitude: latitude, longitude: longitude, accuracyMetres: accuracy,
                                          on: channel, state: state, now: .now) }
        }
    }

    func sendCheckInStopped() {
        for channel in dispatch.birdhouseChannels {
            send { try $0.checkInStopped(on: channel, now: .now) }
        }
    }

    /// A friend's check-in still running, by their `Person`.
    func checkIn(of person: Person) -> CheckInBoard.Entry? {
        person.peer.flatMap { checkIns.position(of: $0, now: .now) }
    }

    // MARK: Roll call and help

    /// Roll call and help go to your birdhouse (or the demo birdhouse), never Nearby.
    var rollCallChannel: ChannelID? { talkChannel == .nearby ? nil : talkChannel }

    /// "Everyone OK?" to the birdhouse.
    func startRollCall() {
        guard let ch = rollCallChannel else { return }
        let r = rollCalls.start(me: dispatch.me, on: ch, now: .now)
        send { try $0.make(.rollCall, on: ch, body: r.encode(), now: .now) }
    }

    /// Your answer to the roll call on screen.
    func answerRollCall(ok: Bool) {
        guard let r = rollCalls.answer(me: dispatch.me, ok: ok, now: .now),
              let ch = rollCalls.ask?.channel else { return }
        send { try $0.make(.rollCall, on: ch, body: r.encode(), now: .now) }
    }

    /// "I need help" to the birdhouse: its own packet kind, so relays send it first.
    func askForHelp() {
        guard let ch = rollCallChannel else { return }
        let h = rollCalls.askForHelp(me: dispatch.me, now: .now)
        send { try $0.make(.help, on: ch, body: h.encode(), now: .now) }
        if rollCalls.ask != nil { answerRollCall(ok: false) }
    }

    /// Help no longer needed: said as "I'm OK", which clears it everywhere.
    func cancelHelp() {
        if rollCalls.ask == nil, let ch = rollCallChannel {
            // No roll call to answer: start one, which counts you as OK and
            // asks the others at the same time.
            let r = rollCalls.start(me: dispatch.me, on: ch, now: .now)
            send { try $0.make(.rollCall, on: ch, body: r.encode(), now: .now) }
        } else {
            answerRollCall(ok: true)
        }
    }

    @discardableResult
    func sendText(_ words: String, on channel: ChannelID = .nearby) -> Bool {
        guard let p = try? dispatch.text(words, on: channel, now: .now) else { return false }
        emit(p)
        if let stored = dispatch.ledger.texts.last { birdhouse?.texts.append(stored) }
        return true
    }

    func send(_ make: (inout Dispatch) throws -> Packet) {
        syncBlocked()
        guard let p = try? make(&dispatch) else { return }
        emit(p)
    }

    // MARK: Presence

    /// Starts the presence heartbeat; called when the radio starts.
    func startHeartbeat() {
        guard heartbeat == nil else { return }
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                // Strong only for one beat: holding `self` across the sleep
                // would keep the Mesh alive for as long as the loop runs.
                guard self?.beat() != nil else { return }
                try? await Task.sleep(for: Mesh.presenceInterval)
            }
        }
    }

    /// One heartbeat: a fresh presence, and people not heard lately leave.
    private func beat() {
        #if DEBUG
        rehearseAir()
        #endif
        guard transport.running else { return }
        send { try $0.presence(now: .now) }
        // "I am on this channel" on each locked channel: how its people become
        // friends (ping, battery, Find) before anyone says anything.
        for p in dispatch.memberships(now: .now) { transport.send(p) }
        prune()
        transport.bluetooth.readSignals()
        if !checkIns.entries.isEmpty { checkIns.expire(now: .now) }
        rollCalls.expire(now: .now)
        // Checked here, so it starts only while the app is open and the radio is on.
        syncLiveCard()
    }

    #if DEBUG
    /// Two simulators have no Bluetooth and never drift apart, so a film writes the
    /// air down: `-FlockAir <file>` holds a reading in dBm, or "gone", which turns
    /// this phone's radio off as walking out of reach would. Everything after the
    /// reading is the app's own path.
    private func rehearseAir() {
        guard let path = UserDefaults.standard.string(forKey: "FlockAir"),
              let word = try? String(contentsOfFile: path, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        if word == "gone" {
            if transport.running { transport.stop() }
            prune()
        } else if !inBackground {
            if !transport.running { transport.start() }
            if let dBm = Int(word) { for p in dispatch.roster.visible(excluding: []) where p.hops == 0 && p.awaySince == nil { signal(p.id, dBm) } }
        }
    }
    #endif

    private func prune() {
        for gone in dispatch.prune(now: .now) {
            birdhouse?.left(gone)
            onPeerGone?(gone)
        }
        updateFlock()
    }

    /// The Lock Screen card follows your birdhouse (or the demo's): up, down,
    /// or onto the new one after a switch (ChirpCore `LiveCardPlan`).
    private func syncLiveCard() {
        let plan = LiveCardPlan.plan(demo: inDemo ? DemoBirdhouse.channel : nil,
                                     birdhouse: birdhouseChannel, radioOn: transport.running)
        liveCard.follow(plan, onLine: dispatch.roster.visible(excluding: dispatch.blocked).count)
    }

    // MARK: Demo Mode (App Review 2.1(a))

    @ObservationIgnored private var demo: DemoBirdhouse?
    @ObservationIgnored private var demoLoop: Task<Void, Never>?
    /// Pictures, films and tests of the flock (`-demo -FlockCast eight`): these friends instead of the demo's.
    @ObservationIgnored private var cast: FlockCast?
    /// Stored (not derived from `demo`, which observation ignores) so Talk's
    /// demo banner appears and goes with it.
    private(set) var inDemo = false

    /// Pretend friends on the demo birdhouse, entering through `receive` like
    /// packets off the air. The radio is sandboxed first, so nothing of the
    /// demo (or anything else) reaches a real phone while it runs.
    func startDemo() {
        guard demo == nil else { return }
        transport.sandboxed = true
        dispatch.join(DemoBirdhouse.channel)
        demo = DemoBirdhouse(now: .now)
        cast = UserDefaults.standard.string(forKey: "FlockCast").flatMap(FlockCast.named).map { FlockCast($0, now: .now) }
        inDemo = true
        demoLoop = Task { [weak self] in
            while !Task.isCancelled {
                guard self?.demoBeat() != nil else { return }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func stopDemo() {
        if find.line.peer.map({ demo?.ids.contains($0) == true }) == true { find.stop() }
        demoLoopFindAsked = false
        demoLoop?.cancel()
        demoLoop = nil
        demo = nil
        cast = nil
        inDemo = false
        dispatch.leave(DemoBirdhouse.channel.id)
        transport.sandboxed = false
        syncLiveCard()
    }

    /// The film's third friend (`-FindJonAsks YES`): Jon asks to find you a
    /// few seconds into a find with Maya, and is told you are busy.
    @ObservationIgnored private var demoLoopFindAsked = false

    private func demoBeat() {
        guard var d = demo else { return }
        let now = Date.now
        if var c = cast {
            let beat = c.tick(now: now)
            cast = c
            for (p, link) in beat.packets { receive(p, from: link) }
            for (peer, dBm) in beat.readings { signal(peer, dBm, now: now) }
            prune()
            return
        }
        var packets = d.tick(now: now)
        if UserDefaults.standard.bool(forKey: "FindJonAsks"), !demoLoopFindAsked,
           case .on(let peer, let since, _, _) = find.line.phase, peer == d.ids.first,
           now.timeIntervalSince(since) >= 6,
           let ask = d.askToFind(who: 1, me: dispatch.me, now: now) {
            demoLoopFindAsked = true
            packets.append(ask)
        }
        // They learn my keys from my presence, as a real phone would.
        if let mine = try? dispatch.presence(now: now) { _ = d.receive(mine, now: now) }
        // And that I am on the demo birdhouse: friends are members (Dispatch.friends),
        // so without it their whispers (Find, pings) to me and mine to them are dropped.
        if let member = try? dispatch.make(.member, on: DemoBirdhouse.channel.id, body: Data(), now: now) {
            _ = d.receive(member, now: now)
        }
        demo = d
        syncLiveCard()
        for p in packets { receive(p, from: p.origin) }
    }

    /// Out to the radio, and in Demo Mode to the pretend friends too, whose
    /// answers (ticks) come back through `receive`.
    private func emit(_ p: Packet) {
        transport.send(p)
        guard var d = demo else { return }
        let back = d.receive(p, now: .now)
        demo = d
        for b in back { receive(b, from: b.origin) }
    }

    /// The app is leaving the screen: tell the others once, before the radio
    /// goes off, so they stop counting this phone as hearing them (ChirpCore
    /// `Away`). Bluetooth, which stays on, carries it too. Never in Demo Mode.
    func sayAway() {
        guard !inDemo, transport.running else { return }
        send { try $0.away(now: .now) }
        #if DEBUG
        // A simulator never locks its files: the film's stand-in for the side button.
        if UserDefaults.standard.bool(forKey: "FlockPretendLock") { send { try $0.away(locked: true, now: .now.addingTimeInterval(0.01)) } }
        #endif
    }

    /// The phone was locked or unlocked while the app is away: a second word after
    /// `sayAway`, over Bluetooth, so the others' bird for you sleeps (`Away`).
    func say(locked: Bool) {
        guard !inDemo, inBackground, locked != saidLocked else { return }
        saidLocked = locked
        send { try $0.away(locked: locked, now: .now) }
    }
    @ObservationIgnored private var saidLocked = false

    /// Back on the screen: a presence now, not at the next beat, so the
    /// others see this phone hearing them again at once.
    func sayBack() {
        saidLocked = false
        guard heartbeat != nil else { return }
        beat()
    }

    func stopHeartbeat() {
        heartbeat?.cancel()
        heartbeat = nil
    }
}
