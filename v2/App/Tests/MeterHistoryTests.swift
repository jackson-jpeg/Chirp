import Foundation
import Testing
@testable import Chirp

/// The talking meter follows the microphone: each new level enters on the
/// right, the oldest leaves on the left, heights 4 to 20 points.
@Suite("The meter while you talk")
struct MeterHistoryTests {
    @Test("Starts silent, moves with the level, clamps odd values")
    func history() {
        var h = MeterHistory()
        #expect(h.heights == Array(repeating: 4, count: MeterHistory.bars))
        h.push(1)
        #expect(h.heights.last == 20 && h.heights.first == 4)
        h.push(0.5)
        #expect(h.heights.suffix(2) == [20, 12])
        h.push(7); h.push(-1); h.push(.nan)
        #expect(h.heights.suffix(3) == [20, 4, 4])
        for _ in 0..<MeterHistory.bars { h.push(0) }
        #expect(h.heights == Array(repeating: 4, count: MeterHistory.bars))
    }
}

@Suite("The meter while a friend talks")
struct HeardLevelTests {
    private func pcm(_ samples: [Int16]) -> Data { samples.withUnsafeBufferPointer { Data(buffer: $0) } }

    @Test("Silence is 0, a loud voice is 1, odd lengths are safe")
    func levels() {
        #expect(VoiceEngine.level(int16: Data()) == 0)
        #expect(VoiceEngine.level(int16: pcm(Array(repeating: 0, count: 320))) == 0)
        #expect(VoiceEngine.level(int16: pcm(Array(repeating: Int16.max, count: 320))) == 1)
        let quiet = VoiceEngine.level(int16: pcm(Array(repeating: 1000, count: 320)))
        #expect(quiet > 0.1 && quiet < 0.2)
        #expect(VoiceEngine.level(int16: Data([1, 2, 3])) >= 0)   // one whole sample and a stray byte
    }
}
