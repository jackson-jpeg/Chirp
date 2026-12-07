import SwiftUI

/// Only a host for the UI test runner. The test drives ChirpChirps itself by bundle id.
@main
struct RecorderHostApp: App {
    var body: some Scene {
        WindowGroup { Text("Review Recorder") }
    }
}
