import ChirpCore
import Foundation
import os
import Testing
@testable import Chirp

/// A missing voice frame ended the listener's app (the two-phone film, 2027-01-02):
/// EXC_BREAKPOINT in `Opus.Decoder.decode` <- `OpusCodec.conceal()` <- `VoiceEngine.drain()`.
/// swift-opus unwraps the packet's address, and `conceal()` gave it none. With the
/// bug back, the process traps here and the test run fails.
@Suite("Voice with missing frames")
struct MissingVoiceTests {
    private func frame(from codec: OpusCodec) throws -> Data {
        let samples = (0..<OpusCodec.samplesPerFrame).map { Int16(8_000 * sin(Double($0) * 0.17)) }
        return try samples.withUnsafeBufferPointer { try codec.encode($0) }
    }

    @Test("A lost frame is filled in, before and after the first real one")
    func conceal() throws {
        let codec = try OpusCodec()
        let bytes = OpusCodec.samplesPerFrame * MemoryLayout<Int16>.size
        #expect(try codec.conceal().count == bytes)
        #expect(try codec.decode(frame(from: codec)).count == bytes)
        for _ in 0..<3 { #expect(try codec.conceal().count == bytes) }
    }

    @Test("An empty packet from another phone is refused, not fatal")
    func emptyPacket() throws {
        let codec = try OpusCodec()
        #expect(throws: (any Error).self) { try codec.decode(Data()) }
    }

    @Test("The listener's app outlives one frame with nothing behind it")
    @MainActor
    func oneFrameThenNothing() async throws {
        let packet = try frame(from: OpusCodec())
        let engine = VoiceEngine()
        try engine.start(input: false)
        defer { engine.stop() }
        let speaker = JitterBuffer.Speaker(peer: PeerID(signingPublicKey: Data("Jon".utf8)), epoch: 1)
        let ended = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            engine.onStreamEnded = { _ in done.resume(returning: true) }
            engine.receive(packet, from: speaker, sequence: 1)
        }
        engine.onStreamEnded = nil
        #expect(ended)
    }

    @Test("Pressing Talk while a friend's voice plays: the engine is swapped under it, and the app lives")
    @MainActor
    func engineSwappedWhileAFriendTalks() async throws {
        let packet = try frame(from: OpusCodec())
        let engine = VoiceEngine()
        defer { engine.stop() }
        let speaker = JitterBuffer.Speaker(peer: PeerID(signingPublicKey: Data("Jon".utf8)), epoch: 1)
        let played = OSAllocatedUnfairLock(initialState: 0)
        engine.onPlayed = { _, _ in played.withLock { $0 += 1 } }
        var sequence: UInt32 = 0
        for _ in 0..<40 {
            try engine.start(input: false)
            for _ in 0..<8 { sequence += 1; engine.receive(packet, from: speaker, sequence: sequence) }
            try await Task.sleep(for: .milliseconds(Int.random(in: 15...45)))
            engine.stop()
        }
        #expect(played.withLock { $0 } > 40)   // voice really was playing
    }
}
