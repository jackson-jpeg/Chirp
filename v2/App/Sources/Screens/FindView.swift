import SwiftUI
import ChirpCore

/// Find 2.1: one picture, a bird that flies toward your friend.
///
/// Asked for by a tap (opening Find on a friend is the ask, or your yes if
/// they asked first), accepted by a tap on their phone, on for you both until
/// either closes it, ten minutes pass, or you land within arm's reach. No map,
/// no numbers unless you tap the bird, nothing sent anywhere but their phone.
struct FindView: View {
    @Environment(Router.self) private var router
    @Environment(Birdhouse.self) private var birdhouse
    @Environment(Mesh.self) private var mesh
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    @State private var showMeters = false
    @State private var pinging = false

    private var center: FindCenter { mesh.find }

    /// The friend being found; nil on screenshot runs.
    private var person: Person? {
        router.screenshotRun ? nil : router.findTarget.flatMap { birdhouse.person($0) }
    }

    private var name: String { person?.name ?? FindDemo.target.name }
    private var palette: BirdPalette { person?.palette ?? FindDemo.target.palette }

    private enum Stage: Equatable {
        case asking, on, landed, ended(String?), design
    }

    private var stage: Stage {
        if router.screenshotRun { return .design }
        guard let peer = person?.peer else { return .ended(nil) }
        if center.landed == peer { return .landed }
        if let e = center.ending, e.peer == peer { return .ended(FindBird.ending(e.how, name: name)) }
        switch center.line.phase {
        case .asking(peer, _, _): return .asking
        case .on(peer, _, _, _): return .on
        default: return .ended(nil)
        }
    }

    var body: some View {
        ZStack {
            sky.ignoresSafeArea()
            if typeSize.isAccessibilitySize {
                // The accessibility sizes: the header and footer alone can be
                // taller than an SE's screen, so all of Find scrolls as one.
                ScrollView {
                    VStack(spacing: 16) {
                        header
                        middle
                        footer
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 9)
                    .padding(.bottom, 10)
                }
            } else {
                VStack(spacing: 0) {
                    header
                        .padding(.horizontal, 20)
                        .padding(.top, 9)
                    GeometryReader { geo in
                        ScrollView {
                            middle
                                .frame(maxWidth: .infinity, minHeight: geo.size.height)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    }
                    footer
                        .padding(.horizontal, 20)
                        .padding(.bottom, 10)
                }
            }
        }
        .foregroundStyle(Theme.findInk)
        // Opening Find on a friend is the ask (or your yes to their ask).
        .onAppear {
            guard !router.screenshotRun, let peer = person?.peer else { return }
            if center.line.peer != peer { center.ask(peer) }
        }
    }

    @ViewBuilder private var middle: some View {
        switch stage {
        case .asking: asking
        case .on, .design: finding
        case .landed: landing
        case .ended(let words): ended(words)
        }
    }

    // MARK: Sky: one colour for each band, cool far off to warm at arm's reach

    /// The band the sky shows: the one on screen, or the last one while it listens.
    private var skyBand: FindBird.Closeness {
        switch stage {
        case .design: return .close
        case .landed: return .almostThere
        case .on: return pose?.closeness ?? center.band ?? .farOff
        default: return .farOff
        }
    }

    private var sky: some View {
        let band = skyBand
        let c = FindBird.sky(band)
        return LinearGradient(colors: [tone(c.top), tone(c.bottom)], startPoint: .top, endPoint: .bottom)
            .animation(.easeInOut(duration: 1.0), value: band)
            .animation(.easeInOut(duration: 1.0), value: stage == .landed)
    }

    /// In dark mode the same colours, deep, under Find's light ink.
    private func tone(_ v: UInt32) -> Color {
        guard scheme == .dark else { return .hex(v) }
        func mix(_ shift: UInt32) -> Double {
            let a = Double((v >> shift) & 0xFF), night = Double((0x0D182B >> shift) & 0xFF)
            return (0.3 * a + 0.7 * night) / 255
        }
        return Color(.sRGB, red: mix(16), green: mix(8), blue: mix(0), opacity: 1)
    }

    // MARK: Header: who, that it is on for you both, the time left

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(stage == .asking ? "Asking \(name)" : stage == .on ? "Finding \(name)" : name)
                    .font(.nunito(22, .black, relativeTo: .title3))
                    .fixedSize(horizontal: false, vertical: true)
                if let on = onLine {
                    Label(on, systemImage: "dot.radiowaves.left.and.right")
                        .font(.nunito(14, .heavy, relativeTo: .subheadline))
                        .foregroundStyle(Theme.findSecondary)
                        .accessibilityIdentifier("find.onForBoth")
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            CoverCloseButton(label: "Stop finding", tint: Theme.findInk) {
                center.stop()
                center.seen()
                router.overlay = nil
            }
        }
    }

    private var onLine: String? {
        switch stage {
        case .on, .design:
            let minutes = Int(((center.secondsLeft ?? FindLine<PeerID>.limit) / 60).rounded(.up))
            return "On for you both · \(minutes) min left"
        case .asking:
            return "Waiting for \(name) to tap Accept"
        default:
            return nil
        }
    }

    // MARK: Asking

    private var asking: some View {
        VStack(spacing: 22) {
            BirdView(palette: palette)
                .frame(width: 150, height: 122)
                .modifier(Flap(rate: 0.6))
            Text("Your ask is on \(name)'s screen.")
                .font(.nunito(22, .black, relativeTo: .title2))
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("find.asking")
    }

    // MARK: Finding: the bird

    private var pose: FindBird.Pose? {
        if stage == .design { return FindBird.pose(meters: 12, bearing: 18) }
        if let m = center.meters { return FindBird.pose(meters: m, bearing: center.bearing, previous: center.band) }
        if center.suspended { return nil }
        if center.tier == .nearFar, let peer = person?.peer { return FindBird.pose(mesh.fallback(for: peer)) }
        return nil
    }

    private var finding: some View {
        VStack(spacing: 18) {
            bird
                .frame(height: 330)
            words
        }
        .padding(.horizontal, 20)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("find.on")
    }

    /// Pointing: on a ring at the friend's bearing (straight ahead is the top).
    /// Warmer or near/far: in the middle, growing as you get closer.
    private var bird: some View {
        let p = pose
        let heading = (stage == .design || center.tier == .points) ? p?.heading : nil
        let size = 90 + 120 * (p?.nearness ?? 0.15)
        return GeometryReader { geo in
            let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let r = min(geo.size.width, geo.size.height) / 2 - size / 2
            let at: CGPoint = heading.map { h in
                let rad = h * .pi / 180
                return CGPoint(x: c.x + r * sin(rad), y: c.y - r * cos(rad))
            } ?? c
            ZStack {
                // The ring and you in its middle only while the bird has a direction;
                // without one the bird sits in the middle on its own.
                if heading != nil {
                    Circle().stroke(Theme.findInk.opacity(0.18), style: .init(lineWidth: 2, dash: [3, 9]))
                        .frame(width: r * 2, height: r * 2)
                        .position(c)
                    Image(systemName: "figure.stand")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(Theme.findInk.opacity(0.55))
                        .position(c)
                        .accessibilityHidden(true)
                }
                BirdView(palette: palette, facingLeft: (heading ?? 1) < 0, lookingAtYou: p?.closeness == .almostThere)
                    .frame(width: size, height: size * 0.81)
                    .modifier(Flap(rate: p?.song.map { 1 / $0 } ?? 0.4))
                    .opacity(p == nil ? 0.5 : 1)
                    .position(at)
                    .animation(.easeOut(duration: 0.5), value: at)
                    .animation(.easeOut(duration: 0.5), value: size)
                    .onTapGesture { showMeters.toggle() }
                    .accessibilityElement()
                    .accessibilityLabel(spoken)
                    .accessibilityHint("Double tap for how far")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { showMeters.toggle() }
                    .accessibilityIdentifier("find.bird")
            }
        }
    }

    private var words: some View {
        VStack(spacing: 4) {
            Text(headline)
                .font(.nunito(40, .black, relativeTo: .largeTitle))
                .accessibilityIdentifier("find.words")
            Text(subline)
                .font(.nunito(18, .heavy, relativeTo: .title3))
                .foregroundStyle(Theme.findSecondary)
            if showMeters, let m = center.meters ?? pose?.meters.map(Double.init) {
                Text(FindBird.distance(meters: m, feet: Self.feet))
                    .font(.nunito(18, .black, relativeTo: .headline))
                    .padding(.top, 4)
                    .accessibilityIdentifier("find.meters")
            } else if pose?.meters != nil {
                Text("Tap the bird for how far")
                    .font(.nunito(14, .heavy, relativeTo: .footnote))
                    .foregroundStyle(Theme.findSecondary.opacity(0.8))
                    .padding(.top, 4)
            }
            if let busy = center.toldBusy, let other = birdhouse.others.first(where: { $0.peer == busy }) {
                Text("\(other.name) asked to find you too. We told \(other.name) you're finding \(name).")
                    .font(.nunito(14, .heavy, relativeTo: .footnote))
                    .padding(.top, 8)
                    .accessibilityIdentifier("find.toldBusy")
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Feet on a phone set to US units, meters everywhere else.
    static var feet: Bool { Locale.current.measurementSystem == .us }

    private var headline: String {
        if center.suspended { return "Paused" }
        if let p = pose {
            if center.tier == .points, p.meters != nil, p.heading == nil { return "Turn slowly" }
            return FindBird.words(p.closeness)
        }
        return center.meters == nil && center.tier != .nearFar ? "Listening" : "Close by"
    }

    private var subline: String {
        if center.suspended { return "\(name)'s phone is in a pocket or face down. It picks up again by itself." }
        if let p = pose {
            if center.tier == .points, p.meters != nil, p.heading == nil {
                return "\(name) is behind you or out of your phone's view."
            }
            if center.tier == .points, let h = p.heading { return FindWords.direction(h) }
            return FindBird.line(p.closeness, name: name, trend: center.trend)
        }
        return "Hold your phone upright. The bird finds \(name) in a moment."
    }

    private var spoken: String {
        var s = "\(name). \(headline). \(subline)"
        if showMeters, let m = center.meters { s += " " + FindBird.distance(meters: m, feet: Self.feet) + "." }
        return s
    }

    // MARK: Landing: both birds on one wire, the same picture on both phones

    private var landing: some View {
        let you = birdhouse.you
        let pair = [(you.name, you.palette), (name, palette)].sorted { $0.0 < $1.0 }
        return VStack(spacing: 20) {
            ZStack(alignment: .bottom) {
                Capsule().fill(Theme.findInk).frame(height: 4).offset(y: -8)
                HStack(spacing: 6) {
                    ForEach(0..<2, id: \.self) { i in
                        BirdView(palette: pair[i].1, facingLeft: i == 1)
                            .frame(width: 120, height: 97)
                    }
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            .frame(width: 280, height: 130)
            Text("You found each other.")
                .font(.nunito(32, .black, relativeTo: .largeTitle))
                .multilineTextAlignment(.center)
            Text("Find is off on both phones.")
                .font(.nunito(18, .heavy, relativeTo: .title3))
                .foregroundStyle(Theme.findSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("find.landed")
    }

    private func ended(_ words: String?) -> some View {
        VStack(spacing: 18) {
            BirdView(palette: palette).frame(width: 130, height: 105).opacity(0.6)
            Text(words ?? "Find is off.")
                .font(.nunito(24, .black, relativeTo: .title2))
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("find.ending")
        }
        .padding(.horizontal, 24)
    }

    // MARK: Footer: the promise, then the buttons

    private var footer: some View {
        VStack(spacing: 12) {
            if stage == .asking || stage == .on || stage == .design {
                Text(FindBird.promise)
                    .font(.nunito(14, .heavy, relativeTo: .footnote))
                    .foregroundStyle(Theme.findSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("find.promise")
            }
            HStack(spacing: 10) {
                switch stage {
                case .asking:
                    // Nothing to sing to yet: the one thing to do is take the ask back.
                    Button {
                        center.stop()
                        center.seen()
                        router.overlay = nil
                    } label: {
                        Text("Stop asking")
                            .font(.nunito(17, .black, relativeTo: .headline))
                            .foregroundStyle(Theme.findInk)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Theme.card.opacity(0.7), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("find.stopAsking")
                case .on, .design:
                    singButton
                    Button {
                        // Talk keeps the find on: the banner shows it on every tab.
                        router.overlay = nil
                        router.tab = .talk
                    } label: {
                        Image(systemName: "mic")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 56, height: 56)
                            .background(Theme.card, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Talk to \(name), Find stays on")
                default:
                    Button {
                        center.seen()
                        router.overlay = nil
                    } label: {
                        Text("Done")
                            .font(.nunito(17, .black, relativeTo: .headline))
                            .foregroundStyle(Theme.findOnButton)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Theme.findButton, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("find.done")
                }
            }
        }
    }

    private var singButton: some View {
        Button {
            if let peer = person?.peer {
                mesh.send { try $0.toFriend(.ping, Data(), peer: peer, now: .now) }
            }
            pinging = true
            Task {
                try? await Task.sleep(for: .seconds(3))
                pinging = false
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: pinging ? "bell.and.waves.left.and.right" : "bell")
                    .font(.system(size: 18, weight: .bold))
                Text(pinging ? "\(name)'s phone is singing" : "Make \(name)'s phone sing")
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.nunito(17, .black, relativeTo: .headline))
            .foregroundStyle(Theme.findOnButton)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Theme.findButton, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(pinging)
        .accessibilityIdentifier("find.sing")
    }
}

/// Wings: a gentle bob and squash, `rate` beats a second.
struct Flap: ViewModifier {
    var rate: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion || rate <= 0 {
            content
        } else {
            TimelineView(.animation) { t in
                let phase = sin(t.date.timeIntervalSinceReferenceDate * 2 * .pi * min(rate, 4))
                content
                    .scaleEffect(x: 1, y: 1 - 0.05 * phase, anchor: .bottom)
                    .offset(y: -6 * phase)
            }
        }
    }
}

/// Plain words for which way. Never more than the phone knows.
enum FindWords {
    static func direction(_ bearing: Double) -> String {
        let side = bearing >= 0 ? "right" : "left"
        switch abs(bearing) {
        case ..<10: return "Straight ahead"
        case ..<35: return "Ahead, a little to your \(side)"
        case ..<70: return "Ahead and to your \(side)"
        case ..<110: return "To your \(side)"
        case ..<150: return "Behind you, to your \(side)"
        default: return "Behind you"
        }
    }
}

/// The friend shown on screenshot runs.
enum FindDemo {
    static let target = (name: Birdhouse.maya.name, palette: Birdhouse.maya.palette)
}
