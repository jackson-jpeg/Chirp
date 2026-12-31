@preconcurrency import AVFoundation
import ChirpCore
import UIKit

/// Plays the birds' chirps (ChirpCore `ChirpSound`): a preview in Make your
/// bird, a friend's chirp when they start talking, and a ping.
///
/// It opens no audio session of its own (2.5.4: nothing at launch). With
/// Talk's session open it plays through it; otherwise through the app's
/// default session, which follows the silent switch, so a ping also buzzes.
@MainActor
enum ChirpPlayer {
    private static var players: [Int: AVAudioPlayer] = [:]

    static func play(_ chirp: Int, loud: Bool = false) {
        let n = max(0, min(Int(Bird.chirpCount) - 1, chirp))
        guard let player = player(n) else { return }
        player.volume = loud ? 1 : 0.6
        player.currentTime = 0
        player.play()
    }

    /// A friend pinged you: their chirp twice, loud, and a strong buzz.
    static func ping(_ chirp: Int) {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        play(chirp, loud: true)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(550))
            play(chirp, loud: true)
        }
    }

    private static var calls: [String: AVAudioPlayer] = [:]

    /// Find's call for a band (ChirpCore `FindBird.song`): the friend's chirp
    /// sung `calls` times, raised by `pitch`.
    static func call(_ chirp: Int, _ song: FindBird.Song) {
        let n = max(0, min(Int(Bird.chirpCount) - 1, chirp))
        let key = "\(n)-\(song.calls)-\(song.pitch)"
        let p = calls[key] ?? {
            let p = try? AVAudioPlayer(data: ChirpSound.callWav(n, calls: song.calls, pitch: song.pitch), fileTypeHint: AVFileType.wav.rawValue)
            p?.prepareToPlay()
            calls[key] = p
            return p
        }()
        guard let p else { return }
        p.volume = 0.7
        p.currentTime = 0
        p.play()
    }

    /// A friend's bird landing on the branch, or its last chirp as it goes (lower, softer).
    static func flock(_ chirp: Int, leaving: Bool) {
        let n = max(0, min(Int(Bird.chirpCount) - 1, chirp))
        let pitch = leaving ? 0.82 : 1.0, key = "flock-\(n)-\(pitch)"
        let p = calls[key] ?? {
            let p = try? AVAudioPlayer(data: ChirpSound.callWav(n, calls: leaving ? 1 : 2, pitch: pitch), fileTypeHint: AVFileType.wav.rawValue)
            p?.prepareToPlay()
            calls[key] = p
            return p
        }()
        guard let p else { return }
        p.volume = leaving ? 0.45 : 0.7
        p.currentTime = 0
        p.play()
    }

    private static func player(_ n: Int) -> AVAudioPlayer? {
        if let p = players[n] { return p }
        let p = try? AVAudioPlayer(data: ChirpSound.wav(n), fileTypeHint: AVFileType.wav.rawValue)
        p?.prepareToPlay()
        players[n] = p
        return p
    }
}
