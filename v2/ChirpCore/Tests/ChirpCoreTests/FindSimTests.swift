import Foundation
import Testing
@testable import ChirpCore

/// The scripted friend reports what a real session would, gaps included,
/// and the smoother between it and the bird holds up to the noise.
@Suite struct FindSimTests {
    typealias Key = FindSim.Key

    @Test func tenReadingsASecondAndTheSameNoiseForTheSameSeed() {
        let keys = FindSim.track("walk")
        let a = FindSim.readings(keys, seed: 7), b = FindSim.readings(keys, seed: 7), c = FindSim.readings(keys, seed: 8)
        #expect(a.count == Int(keys.last!.at * FindSim.rate) + 1)
        #expect(a == b)
        #expect(a != c)
    }

    /// Outside the view cone, face down: distance, no direction. Paused and
    /// lost are their own readings.
    @Test func theGapsAppleDescribes() {
        var rng = SplitMix(1)
        for _ in 0..<50 {
            if case .object(_, let dir) = FindSim.reading(Key(0, 10, 120), rng: &rng) { #expect(dir == nil) }
            if case .object(let d, let dir) = FindSim.reading(Key(0, 10, 0, faceDown: true), rng: &rng) {
                #expect(dir == nil); #expect(d != nil)
            }
        }
        #expect(FindSim.reading(Key(0, 10, 0, paused: true), rng: &rng) == .suspended)
        #expect(FindSim.reading(Key(0, nil, 0), rng: &rng) == .nothing)
    }

    @Test func aBodyInTheWayEmptiesManyMoreReadings() {
        func empties(_ body: Bool) -> Int {
            var rng = SplitMix(3)
            return (0..<1000).filter { _ in FindSim.reading(Key(0, 8, 10, body: body), rng: &rng) == .nothing }.count
        }
        #expect(empties(false) < 90)
        #expect(empties(true) > 330)
    }

    @Test func theNoiseIsAroundTheTruth() {
        var rng = SplitMix(5)
        let ds: [Double] = (0..<400).compactMap {
            _ in if case .object(let d?, _) = FindSim.reading(Key(0, 10, 20), rng: &rng) { return Double(d) } else { return nil }
        }
        let mean = ds.reduce(0, +) / Double(ds.count)
        #expect(abs(mean - 10) < 0.05)
        #expect(ds.contains { abs($0 - 10) > 0.1 })   // it really jitters
    }

    /// One reading under arm's reach is noise; several in a row is a landing.
    @Test func oneNoisyReadingNeverLands() {
        var s = FindSmoother()
        _ = s.add(meters: 0.9, bearing: 0, now: t0)
        #expect(!s.add(meters: 0.4, bearing: 0, now: at(0.1)).landing)
        #expect(!s.add(meters: 0.8, bearing: 0, now: at(0.2)).landing)
        #expect(!s.add(meters: 0.45, bearing: 0, now: at(0.3)).landing)
        #expect(!s.add(meters: 0.4, bearing: 0, now: at(0.4)).landing)
        #expect(s.add(meters: 0.3, bearing: 0, now: at(0.5)).landing)
    }

    @Test func theHeadingIsHeldBrieflyThenLetGo() {
        var s = FindSmoother()
        _ = s.add(meters: 5, bearing: 170, now: t0)
        // Across +-180 the mean stays behind you, never flips to straight ahead.
        #expect(abs(abs(s.add(meters: 5, bearing: -170, now: at(0.1)).bearing!) - 180) < 1)
        #expect(s.add(meters: 5, bearing: nil, now: at(1.5)).bearing != nil)
        #expect(s.add(meters: 5, bearing: nil, now: at(1.7)).bearing == nil)
    }

    /// The whole walk through the same path a real session takes: every
    /// track lands, and only when the friend is truly within reach.
    @Test func everyTrackLandsAndOnlyWithinReach() throws {
        for name in ["walk", "behind", "lost", "pocket", "facedown"] {
            let keys = FindSim.track(name)
            var s = FindSmoother()
            var landedAt: Double?
            var sawNoDirectionWithDistance = false
            for (i, r) in FindSim.readings(keys, seed: 11).enumerated() {
                let t = Double(i) / FindSim.rate
                guard case .object(let d, let dir) = r else { continue }
                let bearing = dir.map { Double(atan2($0.x, -$0.z)) * 180 / .pi }
                let out = s.add(meters: d.map(Double.init), bearing: bearing, now: at(t))
                if d != nil, dir == nil { sawNoDirectionWithDistance = true }
                if out.landing { landedAt = t; break }
            }
            let t = try #require(landedAt, "\(name) never landed")
            let truth = FindSim.at(keys, t).meters!
            #expect(truth < 0.75, "\(name) landed at \(truth) m")
            if name == "behind" || name == "facedown" { #expect(sawNoDirectionWithDistance, "\(name)") }
        }
    }

    @Test func standingStillTheBandNeverFlickers() {
        // 20, 10, 5 and 2 m are each inside a band; noise and gaps as Apple describes.
        let want: [String: FindBird.Closeness] = ["at20": .onTheWay, "at10": .close, "at5": .veryClose, "at2": .almostThere]
        for (name, band) in want {
            var s = FindSmoother()
            var shown: FindBird.Closeness?
            var changes = 0
            for (i, r) in FindSim.readings(FindSim.track(name), seed: 5).prefix(600).enumerated() {
                guard case .object(let d, _) = r, let d else { continue }
                if let m = s.add(meters: Double(d), bearing: nil, now: Date(timeIntervalSince1970: Double(i) / FindSim.rate)).meters {
                    let next = FindBird.closeness(meters: m, previous: shown)
                    if shown != nil, next != shown { changes += 1 }
                    shown = next
                }
            }
            #expect(shown == band, "\(name)")
            #expect(changes == 0, "\(name) flickered \(changes) times")
        }
    }
}
