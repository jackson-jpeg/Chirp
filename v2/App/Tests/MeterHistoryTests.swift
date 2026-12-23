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
