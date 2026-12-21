import SwiftUI
import UIKit

/// UI tests only (`-seWindow`): the app's window shrinks to an iPhone SE's
/// 375 x 667 points, so a shared Pro Max simulator lays every screen, sheet and
/// alert out in an SE-height window (no SE simulator may be made; the Mac disk
/// policy). The window keeps its top-left corner, so the top inset stays the
/// Pro Max's (taller than an SE's status bar): stricter than a real SE.
/// `SmallScreenTests` checks it took before it looks at anything.
enum SmallWindow {
    static let size = CGSize(width: 375, height: 667)
    static var asked: Bool { ProcessInfo.processInfo.arguments.contains("-seWindow") }
}

/// Put behind the root view; does nothing unless `SmallWindow.asked`.
struct SmallWindowSetter: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ view: Probe, context: Context) {}

    final class Probe: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard SmallWindow.asked, let window else { return }
            let frame = CGRect(origin: .zero, size: SmallWindow.size)
            if window.frame != frame { window.frame = frame }
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            // Rotation or a scene resize puts the window back to full screen.
            guard SmallWindow.asked, let window, window.frame.size != SmallWindow.size else { return }
            window.frame = CGRect(origin: .zero, size: SmallWindow.size)
        }
    }
}
