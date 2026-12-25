import ChirpCore
import Foundation
import NearbyInteraction
import simd
import Observation
import UIKit

/// Find 2.1 on this phone: ChirpCore's `FindLine` (who asked, who accepted,
/// whether it is on) plus the parts only an iPhone has: the Nearby
/// Interaction session, the clock, the song and the haptics.
///
/// - Nothing ranges until a find is on, which takes a tap on each phone. The
///   NISession is made only then, so the Nearby Interaction prompt follows a
///   tap (5.1.1(iv)).
/// - What this phone can do comes from the phone (`NISession.deviceCapabilities`),
///   never from a list of models.
/// - In Demo Mode a scripted track stands in for the NISession: the pretend
///   friends cannot range, and nothing of the demo leaves the phone.
@MainActor
@Observable
final class FindCenter: NSObject {
    private(set) var line = FindLine<PeerID>()
    /// The latest ranging: metres and the bearing (degrees, + to the right).
    private(set) var meters: Double?
    private(set) var bearing: Double?
    /// The band shown (far off to almost there), held at a border until the
    /// readings are clearly across it, so the sky and song do not flicker.
    private(set) var band: FindBird.Closeness?
    /// Whether the last band change was warmer or colder.
    private(set) var trend: FindBird.Trend?
    /// The other phone's session paused (pocket, locked, face down, app away).
    private(set) var suspended = false
    /// Set when this phone refused Nearby Interaction for ChirpChirps.
    private(set) var permissionDenied = false
    /// How the last find ended, for one line of words; cleared by `seen()`.
    private(set) var ending: (peer: PeerID, how: FindLine<PeerID>.Ending)?
    /// Who you landed with, for the landing picture.
    private(set) var landed: PeerID?
    /// Seconds left, refreshed by the clock.
    private(set) var secondsLeft: TimeInterval?
    /// A friend who asked while you were busy, told so (three on one line).
    private(set) var toldBusy: PeerID?

    /// Where messages go: the mesh's whisper channel.
    @ObservationIgnored var send: @MainActor (Find.Message, PeerID) -> Void = { _, _ in }
    /// The friend's chirp, for the song.
    @ObservationIgnored var chirpOf: @MainActor (PeerID) -> Int = { _ in 0 }
    /// True while the pretend friends are on the line.
    @ObservationIgnored var inDemo: @MainActor () -> Bool = { false }
    /// What the line knows about a friend, for near or far.
    @ObservationIgnored var fallbackOf: @MainActor (PeerID) -> Find.Fallback = { _ in .outOfRange(lastSeen: nil) }

    @ObservationIgnored private var session: NISession?
    @ObservationIgnored private var config: NINearbyPeerConfiguration?
    @ObservationIgnored private var clock: Task<Void, Never>?
    @ObservationIgnored private var song: Task<Void, Never>?
    @ObservationIgnored private var script: Task<Void, Never>?

    // MARK: What this phone can do

    /// Launch arguments for the films only: `-FindTier points|warmer|nearFar`.
    static var forcedTier: FindBird.Tier? {
        switch UserDefaults.standard.string(forKey: "FindTier") {
        case "points": .points
        case "warmer": .warmer
        case "nearFar": .nearFar
        default: nil
        }
    }

    static var rangesHere: Bool {
        if let t = forcedTier { return t != .nearFar }
        return NISession.deviceCapabilities.supportsPreciseDistanceMeasurement
    }

    static var pointsHere: Bool {
        if let t = forcedTier { return t == .points }
        return NISession.deviceCapabilities.supportsDirectionMeasurement
    }

    /// The tier for the find that is on.
    var tier: FindBird.Tier {
        if let t = Self.forcedTier { return t }
        // The pretend friends range only if this phone could.
        if inDemo() { return FindBird.Tier.of(preciseDistance: Self.rangesHere, direction: Self.pointsHere, theyRange: true) }
        guard case .on(_, _, let mine, let theirs) = line.phase else { return .nearFar }
        return FindBird.Tier.of(preciseDistance: mine != nil, direction: Self.pointsHere, theyRange: theirs != nil)
    }

    // MARK: Taps

    /// You tapped Find on a friend: the ask (or your yes, if they asked first).
    func ask(_ peer: PeerID) {
        ending = nil
        landed = nil
        apply(line.handle(.ask(peer, myToken: myToken(), now: .now)))
    }

    func accept(_ peer: PeerID) {
        ending = nil
        landed = nil
        apply(line.handle(.accept(peer, myToken: myToken(), now: .now)))
    }

    func notNow(_ peer: PeerID) {
        apply(line.handle(.notNow(peer)))
    }

    /// Stop on the banner, or Find closed.
    func stop() {
        apply(line.handle(.stop))
    }

    /// The ending's words were shown.
    func seen() {
        ending = nil
        landed = nil
        toldBusy = nil
    }

    /// A `.find` from a friend, already opened and verified.
    func received(_ m: Find.Message, from peer: PeerID) {
        apply(line.handle(.received(m, from: peer, now: .now)))
    }

    // MARK: Effects

    private func myToken() -> Data? {
        // The demo never ranges with the pretend friends; the script stands in.
        guard Self.rangesHere, !inDemo() else { return nil }
        if session == nil {
            let s = NISession()
            s.delegate = self
            s.delegateQueue = .main
            session = s
        }
        return session?.discoveryToken.flatMap(Self.archive)
    }

    private func apply(_ effects: [FindLine<PeerID>.Effect]) {
        for effect in effects {
            switch effect {
            case .send(let m, let peer):
                if case .decline(busy: true) = m { toldBusy = peer }
                send(m, peer)
            case .run(let data):
                if let session, let token = Self.unarchive(data) {
                    let c = NINearbyPeerConfiguration(peerToken: token)
                    config = c
                    session.run(c)
                } else {
                    apply(line.handle(.rangingFailed))
                }
            case .invalidate:
                endRanging()
            case .showRequest:
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            case .land:
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            case .ended(let peer, let how):
                ending = (peer, how)
                if how == .found { landed = peer }
            }
        }
        // In the demo the script is the other phone's ranging.
        if inDemo(), line.isOn, script == nil, tier != .nearFar { runScript() }
        syncClock()
    }

    private func endRanging() {
        session?.invalidate()
        session = nil
        config = nil
        script?.cancel()
        script = nil
        meters = nil
        bearing = nil
        suspended = false
        smoother.reset()
        band = nil
        trend = nil
        syncSong()
    }

    /// The clock runs while anything can lapse: an ask, a request, a find that is on.
    private func syncClock() {
        secondsLeft = line.remaining(now: .now)
        let needed = line.phase != .idle || !line.requests.isEmpty
        if needed, clock == nil {
            clock = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    guard let self else { return }
                    self.apply(self.line.handle(.tick(.now)))
                }
            }
        } else if !needed {
            clock?.cancel()
            clock = nil
        }
        syncSong()
    }

    // MARK: Readings: one way in, for a real session and the scripted friend

    @ObservationIgnored private var smoother = FindSmoother()

    /// A reading as `session(_:didUpdate:)` gives it. The scripted friend
    /// comes through here too, so the demo shows what a real phone would.
    func ingest(_ reading: FindReading) {
        switch reading {
        case .object(let distance, let direction):
            suspended = false
            let raw = Self.bearing(direction: direction, horizontalAngle: nil)
            let out = smoother.add(meters: distance.map(Double.init), bearing: tier == .points ? raw : nil, now: .now)
            meters = out.meters
            bearing = out.bearing
            if let m = out.meters {
                let next = FindBird.closeness(meters: m, previous: band)
                if let t = FindBird.trend(from: band, to: next) { trend = t }
                band = next
            }
            if out.landing { apply(line.handle(.measured(meters: min(out.meters ?? 0, FindLine<PeerID>.landingMeters)))) }
        case .nothing:
            // An update with no object, or `didRemove`: the bird waits, the smoother starts again.
            smoother.reset()
            meters = nil
            bearing = nil
        case .suspended:
            smoother.reset()
            suspended = true
            meters = nil
            bearing = nil
        }
        syncSong()
    }

    // MARK: The song: the friend's chirp and a tap, faster as you get closer

    private func syncSong() {
        let singing = line.isOn
        if singing, song == nil {
            song = Task { @MainActor [weak self] in
                let tap = UIImpactFeedbackGenerator(style: .light)
                while !Task.isCancelled {
                    guard let self, self.line.isOn, let peer = self.line.peer else { return }
                    let now = self.songNow
                    if let now {
                        let chirp = self.chirpOf(peer)
                        ChirpPlayer.call(chirp, now)
                        // A tap with each chirp of the call, so it is felt in a pocket
                        // too; the quiet starts only when the whole call has played.
                        let each = ChirpSound.seconds(chirp)
                        for i in 0..<now.calls {
                            tap.impactOccurred()
                            try? await Task.sleep(for: .seconds(each + (i < now.calls - 1 ? ChirpSound.callGap : 0)))
                        }
                    }
                    try? await Task.sleep(for: .seconds(now?.interval ?? 1))
                }
            }
        } else if !singing {
            song?.cancel()
            song = nil
        }
    }

    /// The call for the band shown; near or far sings from what the line knows.
    private var songNow: FindBird.Song? {
        if suspended { return nil }
        if meters != nil, let band { return FindBird.song(band) }
        guard tier == .nearFar, let peer = line.peer else { return nil }
        return FindBird.song(FindBird.pose(fallbackOf(peer)).closeness)
    }

    // MARK: The scripted friend (Demo Mode and the films), in place of a second iPhone

    /// `-FindScript walk|behind|lost|pocket|facedown`: the friend's walk.
    static var scriptName: String { UserDefaults.standard.string(forKey: "FindScript") ?? "walk" }

    /// Plays `FindSim`'s readings ten a second through `ingest`, as a session would.
    private func runScript() {
        script?.cancel()
        let readings = FindSim.readings(FindSim.track(Self.scriptName), seed: 2026)
        script = Task { @MainActor [weak self] in
            for r in readings {
                guard !Task.isCancelled, let self, self.line.isOn else { return }
                self.ingest(r)
                try? await Task.sleep(for: .seconds(1 / FindSim.rate))
            }
        }
    }

    private static func archive(_ token: NIDiscoveryToken) -> Data? {
        try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
    }

    private static func unarchive(_ data: Data) -> NIDiscoveryToken? {
        try? NSKeyedUnarchiver.unarchivedObject(ofClass: NIDiscoveryToken.self, from: data)
    }
}

extension FindCenter: NISessionDelegate {
    // The delegate queue is main (set when the session is made), so these run
    // on the main actor in place. Only the current session counts.
    private func isCurrent(_ id: ObjectIdentifier) -> Bool { session.map(ObjectIdentifier.init) == id }

    nonisolated func session(_ session: NISession, didUpdate nearbyObjects: [NINearbyObject]) {
        let id = ObjectIdentifier(session)
        let object = nearbyObjects.first
        // The horizontal angle stands in for direction where the phone gives only that.
        let direction = object?.direction ?? object?.horizontalAngle.map { a in SIMD3<Float>(sin(a), 0, -cos(a)) }
        let reading: FindReading = object.map { .object(distance: $0.distance, direction: direction) } ?? .nothing
        MainActor.assumeIsolated { if isCurrent(id) { ingest(reading) } }
    }

    /// Degrees from straight ahead, positive to the right. The direction
    /// vector first (x right, z toward the back of the phone, so ahead is -z),
    /// then the horizontal angle; nil when the phone gives neither.
    nonisolated static func bearing(direction: simd_float3?, horizontalAngle: Float?) -> Double? {
        if let d = direction, d.x.isFinite, d.z.isFinite, d.x != 0 || d.z != 0 {
            return Double(atan2(d.x, -d.z)) * 180 / .pi
        }
        if let a = horizontalAngle, a.isFinite { return Double(a) * 180 / .pi }
        return nil
    }

    nonisolated func session(_ session: NISession, didRemove nearbyObjects: [NINearbyObject],
                             reason: NINearbyObject.RemovalReason) {
        let id = ObjectIdentifier(session)
        MainActor.assumeIsolated { if isCurrent(id) { ingest(.nothing) } }
    }

    nonisolated func sessionWasSuspended(_ session: NISession) {
        let id = ObjectIdentifier(session)
        MainActor.assumeIsolated { if isCurrent(id) { ingest(.suspended) } }
    }

    /// Back from a pause (the app came back): the same find, run again.
    nonisolated func sessionSuspensionEnded(_ session: NISession) {
        let id = ObjectIdentifier(session)
        MainActor.assumeIsolated {
            guard isCurrent(id), let config, let current = self.session else { return }
            suspended = false
            current.run(config)
        }
    }

    nonisolated func session(_ session: NISession, didInvalidateWith error: Error) {
        let id = ObjectIdentifier(session)
        let denied = (error as? NIError)?.code == .userDidNotAllow
        MainActor.assumeIsolated {
            guard isCurrent(id) else { return }
            if denied { permissionDenied = true }
            self.session = nil
            config = nil
            meters = nil
            bearing = nil
            apply(line.handle(.rangingFailed))
        }
    }
}
