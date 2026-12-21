import SwiftUI
import UIKit

/// UI tests only (`-seWindow`): the app's window shrinks to an iPhone SE's
/// 375 x 667 points, so a shared Pro Max simulator lays every screen, sheet and
/// alert out in an SE-height window (no SE simulator may be made; the Mac disk
/// policy). The window keeps its top-left corner, so the top inset stays the
/// Pro Max's (taller than an SE's status bar): stricter than a real SE.
/// `SmallScreenTests` checks it took before it looks at anything.
/// `-window WxH` (e.g. `-window 390x844`) asks for any other phone size the
/// same way, for screenshots at 390 and 430 points wide.
enum SmallWindow {
    static let size: CGSize = {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-window"), i + 1 < args.count {
            let parts = args[i + 1].split(separator: "x").compactMap { Double($0) }
            if parts.count == 2, parts[0] > 0, parts[1] > 0 { return CGSize(width: parts[0], height: parts[1]) }
        }
        return CGSize(width: 375, height: 667)
    }()
    static var asked: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("-seWindow") || args.contains("-window")
    }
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
