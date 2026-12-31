import ChirpCore
import SwiftUI
import UIKit

/// What a change on the branch sounds like, and what VoiceOver says of it.
@MainActor
enum FlockSounds {
    static func play(_ change: Flock.Change, talking: Bool) {
        AccessibilityNotification.Announcement(Flock.words(change)).post()
        // Never while your microphone is open: it would go out as your voice.
        guard !talking else { return }
        switch change {
        case .landed(let m):
            // As the feet touch the branch, not when the radio first heard them.
            Task {
                try? await Task.sleep(for: .seconds(UIAccessibility.isReduceMotionEnabled ? 0 : FlockFlight.touch))
                log("land", m)
                ChirpPlayer.flock(Int(m.bird.chirp), leaving: false)
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            }
        case .left(let m):
            log("leave", m)
            ChirpPlayer.flock(Int(m.bird.chirp), leaving: true)
        case .fellAsleep, .woke:
            break
        }
    }

    /// For the film: when each sound started, so its track can be laid where it was heard.
    static func log(_ what: String, _ m: Flock.Member) {
        #if DEBUG
        FilmLog.write("\(what) \(m.bird.chirp)")
        #endif
    }
}

/// Tells the others this phone is locked (`Mesh.say(locked:)`). iOS says so a few
/// seconds after the side button, once the app is already away, so a little time is
/// asked for to hear it. A phone with no passcode never locks its files and is
/// never called locked: its bird turns away instead of sleeping.
@MainActor
enum LockWatch {
    private static var task: UIBackgroundTaskIdentifier = .invalid

    static func follow(_ phase: ScenePhase, mesh: Mesh) {
        switch phase {
        case .background:
            guard task == .invalid else { return }
            task = UIApplication.shared.beginBackgroundTask(withName: "say locked") { Task { @MainActor in end() } }
            Task {
                for _ in 0..<20 {
                    try? await Task.sleep(for: .seconds(1))
                    guard task != .invalid else { return }
                    if !UIApplication.shared.isProtectedDataAvailable { mesh.say(locked: true); try? await Task.sleep(for: .seconds(1)); break }
                }
                end()
            }
        case .active: end()
        default: break
        }
    }

    private static func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}

#if DEBUG
/// `-FilmLog <path>`: one line per sound, with the wall clock. Simulator films only.
enum FilmLog {
    static func write(_ s: String) {
        guard let path = UserDefaults.standard.string(forKey: "FilmLog") else { return }
        let line = Data("\(Date().timeIntervalSince1970) \(s)\n".utf8)
        if let h = FileHandle(forWritingAtPath: path) { h.seekToEndOfFile(); h.write(line); try? h.close() }
        else { FileManager.default.createFile(atPath: path, contents: line) }
    }
}
#endif
