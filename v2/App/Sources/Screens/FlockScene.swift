import ChirpCore
import SwiftUI

/// Where the birds sit and what the branch does, for any size of scene. One bough
/// that forks twice: you and the first friend low and large, the others above.
struct FlockLayout {
    struct Limb { var y, rise, sag, thick, from, to: CGFloat }

    let size: CGSize
    /// Birds on the branch, you included.
    let count: Int
    /// The highest limb anyone sits on: the branch grows only as people come.
    let top: Int

    /// Seat 0 is yours. `x` is a part of the width.
    static let seats: [(limb: Int, x: CGFloat)] = [(0, 0.29), (0, 0.72), (1, 0.50), (1, 0.83), (1, 0.19),
                                                   (2, 0.62), (2, 0.36), (2, 0.855)]

    /// Between two limbs: room for a bird and the name of the one above it.
    var gap: CGFloat
    /// The lowest limb's seat line: just enough under it for a name.
    var low: CGFloat

    /// What a seat needs under it: a name, or at the largest text (names are written
    /// out under the button) only the branch, so the birds get the rest.
    let under: CGFloat

    init(size: CGSize, count: Int, top: Int, named: Bool = true) {
        under = named ? Self.nameRoom : 24
        self.size = size
        self.count = count
        self.top = top
        let most = size.width * 0.34 * Self.tall + under
        low = size.height - (!named ? 22 : top == 0 ? 48 : 40)
        gap = top >= 2 ? (size.height - (named ? 18 : 10)) / 3 : min((size.height - 18) / 2, most)
    }

    /// A bird's height for its width.
    static let tall = BirdRenderer.bounds.height / BirdRenderer.bounds.width
    /// From a seat down to the bottom of its name, with a little air.
    static let nameRoom: CGFloat = 36

    var limbs: [Limb] {
        let h = size.height
        return [Limb(y: low, rise: h * 0.03, sag: h * 0.035, thick: 15, from: 0, to: 1.04),
                Limb(y: low - gap, rise: h * 0.045, sag: h * 0.02, thick: 10, from: 0.09, to: 0.97),
                Limb(y: low - gap * 2, rise: h * 0.045, sag: h * 0.012, thick: 7, from: 0.21, to: 1.02)]
    }

    /// The biggest bird's width. The same for everyone, so a bigger bird always
    /// means a stronger signal, wherever it sits; smaller as the branch fills.
    var biggest: CGFloat {
        let wide = size.width * (top == 0 ? 0.46 : count <= 4 ? 0.34 : 0.285)
        let room = top == 0 ? size.height * 0.62 : gap - under
        return min(wide, room / Self.tall)
    }

    /// The name under a seat, `points` tall text: it starts just under the branch.
    static func nameTop(crowded: Bool) -> CGFloat { crowded ? 8 : 13 }

    static func y(_ l: Limb, at x: CGFloat, width: CGFloat) -> CGFloat {
        let u = x / width
        return l.y - l.rise * u + l.sag * 4 * u * (1 - u)
    }

    func seat(_ i: Int) -> CGPoint {
        let s = Self.seats[min(max(0, i), Self.seats.count - 1)]
        let x = s.x * size.width
        return CGPoint(x: x, y: Self.y(limbs[s.limb], at: x, width: size.width))
    }
}

/// Eases each bird to its size from frame to frame. A reference, so drawing can
/// keep it without asking SwiftUI to lay out again.
private final class FlockMotion {
    private var width: [String: (value: CGFloat, at: Date)] = [:]
    func ease(_ id: String, to target: CGFloat, now: Date, still: Bool) -> CGFloat {
        guard !still, let was = width[id], now.timeIntervalSince(was.at) < 5 else {
            width[id] = (target, now)
            return target
        }
        let dt = max(0, now.timeIntervalSince(was.at))
        let v = was.value + (target - was.value) * (1 - exp(-4.5 * dt))
        width[id] = (v, now)
        return v
    }
}

/// The flock on its branch (the lead, 2026-12-31): everybody in your group in
/// reach, nothing else. What each part means is in ChirpCore `Flock`.
struct FlockScene: View {
    var flock: Flock
    var you: Person
    /// You have the line.
    var talking: Bool
    /// Who is singing, when it is a friend.
    var singer: PeerID?
    /// How loud the voice on the line is now, 0...1; nil when it has none (pretend friends).
    var level: () -> Float?
    /// Tapping a bird asks about it.
    var ask: (PeerID) -> Void = { _ in }
    var through: String?

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var motion = FlockMotion()
    @State private var busy = true

    /// Everything that sets the branch moving, so it is drawn often only then:
    /// in a field with no charger a quiet branch should cost next to nothing.
    private var stir: String {
        flock.members.map { "\($0.seat)\($0.signal?.rawValue ?? 9)\($0.mood)\($0.landedAt.timeIntervalSince1970)" }.joined()
            + "|\(flock.departures.count)|\(singer?.hex ?? "")|\(talking)"
    }

    var body: some View {
        GeometryReader { geo in
            let seats = flock.members.map(\.seat) + flock.departures.map(\.member.seat)
            let layout = FlockLayout(size: geo.size, count: seats.count + 1, top: seats.map { FlockLayout.seats[$0].limb }.max() ?? 0,
                                     named: !typeSize.isAccessibilitySize)
            Group {
                if busy && !still {
                    TimelineView(.animation(minimumInterval: 1.0 / 40)) { tl in canvas(layout, now: tl.date) }
                } else {
                    // Slow breaths and z's need a few frames; a quiet branch, one a second.
                    TimelineView(.periodic(from: .now, by: !still && flock.members.contains { $0.mood == .asleep } ? 1.0 / 12 : 1)) { tl in canvas(layout, now: tl.date) }
                }
            }
            .accessibilityHidden(true)
            .overlay { spoken(layout) }
        }
        .task(id: stir) {
            busy = true
            guard !talking, singer == nil else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { busy = false }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("talk.flock")
    }

    // MARK: For VoiceOver, and for a tap

    private func spoken(_ layout: FlockLayout) -> some View {
        ZStack(alignment: .topLeading) {
            target(layout, seat: 0, words: talking ? "You are singing" : "You, on the branch") {}
            ForEach(flock.members) { m in
                target(layout, seat: m.seat, words: Flock.words(m, singing: m.id == singer, through: through)) { ask(m.id) }
                    .accessibilityIdentifier("flock.bird.\(m.name)")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func target(_ layout: FlockLayout, seat: Int, words: String, tap: @escaping () -> Void) -> some View {
        let p = layout.seat(seat), w = max(56, layout.biggest * 0.8), h = max(56, layout.biggest * 0.8)
        return Color.clear
            .frame(width: w, height: h)
            .contentShape(Rectangle())
            .onTapGesture(perform: tap)
            .offset(x: p.x - w / 2, y: p.y - h + 8)
            .accessibilityElement()
            .accessibilityLabel(words)
            .accessibilityAddTraits(.isImage)
            .accessibilitySortPriority(Double(10 - seat))
    }

    // MARK: Drawing

    private func canvas(_ layout: FlockLayout, now: Date) -> some View {
        Canvas { ctx, _ in
            draw(&ctx, layout, now: now)
        }
    }

    private func draw(_ ctx: inout GraphicsContext, _ settled: FlockLayout, now: Date) {
        // The limbs glide apart or together as the branch grows, never jump.
        var layout = settled
        layout.gap = motion.ease("gap", to: settled.gap, now: now, still: still)
        layout.low = motion.ease("low", to: settled.low, now: now, still: still)
        // How far each limb gives under a bird that just landed or left.
        var dips: [(limb: Int, x: CGFloat, by: CGFloat)] = []
        if !still {
            for m in flock.members {
                let d = FlockFlight.dip(now.timeIntervalSince(m.landedAt))
                if d != 0 { dips.append((FlockLayout.seats[m.seat].limb, FlockLayout.seats[m.seat].x, CGFloat(d * m.size) * layout.biggest)) }
            }
            for g in flock.departures {
                let d = FlockFlight.dip(now.timeIntervalSince(g.at), lift: true)
                if d != 0 { dips.append((FlockLayout.seats[g.member.seat].limb, FlockLayout.seats[g.member.seat].x, CGFloat(d * g.member.size) * layout.biggest)) }
            }
        }
        func dip(_ limb: Int, _ x: CGFloat) -> CGFloat {
            // Fixed where it leaves the trunk, free at the tip.
            dips.reduce(0) { $1.limb == limb ? $0 + $1.by * min(1, x / max(0.1, $1.x)) : $0 }
        }
        let grown = (0..<3).map { i in i == 0 ? 1 : motion.ease("limb\(i)", to: i <= layout.top ? 1 : 0, now: now, still: still) }
        FlockDrawing.branch(&ctx, layout, grown: grown, dip: dip)

        let level = level()
        func bird(_ seat: Int, id: String, palette: BirdPalette, size: Double, mood: Flock.Mood, singing: Bool, pose: FlockFlight.Pose) {
            let s = FlockLayout.seats[seat], base = layout.seat(seat)
            let w = motion.ease(id, to: layout.biggest * CGFloat(size), now: now, still: still)
            let outward: CGFloat = s.x < 0.5 ? -1 : 1
            let t = now.timeIntervalSinceReferenceDate + Double(seat) * 2.3
            var c = ctx
            c.opacity = pose.opacity
            let k = w * CGFloat(pose.scale) / BirdRenderer.bounds.width
            let feet = CGPoint(x: base.x + CGFloat(pose.x) * w * outward,
                               y: base.y + dip(s.limb, s.x) + CGFloat(pose.y) * w)
            // Singing: the beak follows the voice itself; with no voice to follow, a trill.
            let loud = level.map { Double($0) } ?? (sin(t * 19) > -0.7 ? 0.6 : 0)
            let open = pose.beakOpen || (singing && (still || loud > 0.08))
            let sway = singing && !still ? 1 + 0.035 * sin(t * 9) * min(1, 0.4 + loud) : mood == .asleep && !still ? 1 + 0.012 * sin(t * 1.4) : 1
            // Always in profile here: the two-eyed drawing read as a mistake (the lead, 2026-12-31).
            // Awake birds face each other; one whose app is closed has turned away.
            let left = (outward > 0) != (mood == .elsewhere)
            BirdRenderer.draw(&c, palette: palette, beakOpen: open,
                              center: CGPoint(x: feet.x, y: feet.y - BirdRenderer.feetY * k + 1), scale: k,
                              facingLeft: left, asleep: mood == .asleep,
                              wing: still ? nil : pose.wing, stretch: pose.stretch * sway,
                              tilt: pose.tilt, tucked: pose.tucked)
            if singing || pose.beakOpen {
                FlockDrawing.song(&c, beak: CGPoint(x: feet.x + (left ? -1 : 1) * 172 * k, y: feet.y - 178 * k), left: left,
                                  k: k, t: still ? 0.5 : t, dark: scheme == .dark)
            }
            if mood == .asleep {
                FlockDrawing.snore(&c, from: CGPoint(x: feet.x + (left ? -1 : 1) * 96 * k, y: feet.y - 236 * k), left: left,
                                   size: max(17, 66 * k), t: still ? 1.2 : t)
            }
        }

        let calm = FlockFlight.Pose.resting
        for m in flock.members.reversed() {
            var pose = calm
            let age = now.timeIntervalSince(m.landedAt)
            if still { pose.opacity = min(1, max(0, age / 0.4)) } else if age < 3 { pose = FlockFlight.landing(age) }
            bird(m.seat, id: m.id.hex, palette: BirdPalette[m.bird], size: m.size, mood: m.mood,
                 singing: m.id == singer, pose: pose)
        }
        bird(0, id: "you", palette: you.palette, size: 0.82, mood: .awake, singing: talking, pose: calm)
        for g in flock.departures {
            var pose = calm
            let age = now.timeIntervalSince(g.at)
            if still { pose.opacity = max(0, 1 - age / 0.4) } else { pose = FlockFlight.leaving(age) }
            bird(g.member.seat, id: g.id.hex, palette: BirdPalette[g.member.bird], size: g.member.size, mood: .awake,
                 singing: false, pose: pose)
        }

        // Names, unless the text is so large that they are written out under the scene.
        guard !typeSize.isAccessibilitySize else { return }
        let room = layout.size.width * (layout.top == 0 ? 0.42 : 0.27)
        FlockDrawing.chip(&ctx, "You", at: layout.seat(0), dip: dip(0, FlockLayout.seats[0].x), room: room, crowded: layout.top > 0, strong: talking, check: false, dark: scheme == .dark)
        for m in flock.members where still || now.timeIntervalSince(m.landedAt) > FlockFlight.touch + 0.1 {
            let s = FlockLayout.seats[m.seat]
            FlockDrawing.chip(&ctx, m.name, note: m.mood == .elsewhere ? " \u{00B7} away" : "", extra: m.mood == .asleep ? " \u{00B7} asleep" : "", at: layout.seat(m.seat), dip: dip(s.limb, s.x), room: room, crowded: layout.top > 0, strong: m.id == singer,
                              check: talking && m.mood == .awake, deaf: m.mood != .awake, dark: scheme == .dark)
        }
    }
}

/// The flock at the largest text sizes, in words: names in the picture would be
/// too small to read, so each bird gets a line.
struct FlockWords: View {
    var flock: Flock
    var singer: PeerID?
    var through: String?

    var body: some View {
        if !flock.members.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(flock.members) { m in
                        VStack(alignment: .leading, spacing: 6) {
                            BirdView(palette: BirdPalette[m.bird]).frame(width: 64, height: 52)
                            Text(Flock.words(m, singing: m.id == singer, through: through))
                                .font(.bodyHeavy)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            // VoiceOver reads the birds on the branch; this is the same, for eyes.
            .accessibilityHidden(true)
        }
    }
}

enum FlockDrawing {
    /// The sun's glow and a few clouds, on the whole screen's sky.
    static func air(_ ctx: inout GraphicsContext, _ size: CGSize, dark: Bool) {
        let w = size.width, h = size.height, sky = CGPoint(x: w * 0.78, y: h * 0.27)
        if dark {
            // A small moon with a soft halo; the sun's glow turned down only looked gray.
            let halo = w * 0.26, r = w * 0.055, center = CGPoint(x: sky.x, y: max(sky.y, 205))
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - halo, y: center.y - halo, width: halo * 2, height: halo * 2)),
                     with: .radialGradient(Gradient(colors: [.white.opacity(0.20), .white.opacity(0)]), center: center, startRadius: r, endRadius: halo))
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)), with: .color(Color(red: 0.93, green: 0.95, blue: 1)))
        } else {
            SceneDrawing.glow(&ctx, center: sky, radius: w * 0.40, dark: false)
        }
        func cloud(_ x: CGFloat, _ y: CGFloat, _ k: CGFloat, _ o: Double) {
            SceneDrawing.clouds(&ctx, [(x - 26 * k, y + 5 * k, 14 * k), (x - 8 * k, y - 4 * k, 20 * k), (x + 14 * k, y, 17 * k), (x + 32 * k, y + 6 * k, 11 * k)],
                                opacity: o, dark: dark)
        }
        cloud(w * 0.20, max(h * 0.275, 232), 1.15, 0.8)   // under the header at any size
        cloud(w * 0.95, h * 0.37, 0.9, 0.55)
        cloud(w * 0.04, h * 0.45, 1.2, 0.5)
        cloud(w * 0.58, h * 0.44, 0.8, 0.45)
    }

    /// The bough: two forks leave the trunk side and level out, then leaves. A limb
    /// is there only once someone needs it, and grows in (`grown`, 0 to 1).
    static func branch(_ ctx: inout GraphicsContext, _ layout: FlockLayout, grown: [CGFloat], dip: (Int, CGFloat) -> CGFloat) {
        let w = layout.size.width, limbs = layout.limbs
        func point(_ i: Int, _ u: CGFloat) -> CGPoint {
            CGPoint(x: u * w, y: FlockLayout.y(limbs[i], at: u * w, width: w) + dip(i, u) + limbs[i].thick * 0.32)
        }
        // Forks first, so the limbs lie over their feet.
        func fork(from a: CGPoint, to b: CGPoint, lean: CGFloat, thick: CGFloat, grown g: CGFloat) {
            guard g > 0.02 else { return }
            var p = Path()
            p.move(to: a)
            p.addCurve(to: b, control1: CGPoint(x: a.x + lean, y: a.y - (a.y - b.y) * 0.45), control2: CGPoint(x: b.x - w * 0.10, y: b.y + (a.y - b.y) * 0.06))
            ctx.stroke(p.trimmedPath(from: 0, to: min(1, g * 2)), with: .color(Theme.bough), style: .init(lineWidth: thick, lineCap: .round))
        }
        fork(from: CGPoint(x: -8, y: point(0, 0).y + 4), to: point(1, 0.10), lean: 10, thick: 11, grown: grown[1])
        fork(from: CGPoint(x: w * 0.055, y: point(1, 0.09).y + 6), to: point(2, 0.22), lean: 8, thick: 7.5, grown: grown[2])
        for i in limbs.indices.reversed() {
            var l = limbs[i]
            let steps = 30, g = max(0, min(1, grown[i] * 2 - 1))
            guard g > 0.02 else { continue }
            l.to = l.from + (l.to - l.from) * g
            let us = (0...steps).map { l.from + (l.to - l.from) * CGFloat($0) / CGFloat(steps) }
            func half(_ u: CGFloat) -> CGFloat { l.thick * (1 - 0.62 * (u - l.from) / (l.to - l.from)) / 2 }
            var p = Path()
            for (n, u) in us.enumerated() {
                let q = point(i, u), at = CGPoint(x: q.x, y: q.y - half(u))
                if n == 0 { p.move(to: at) } else { p.addLine(to: at) }
            }
            for u in us.reversed() { let q = point(i, u); p.addLine(to: CGPoint(x: q.x, y: q.y + half(u))) }
            p.closeSubpath()
            ctx.fill(p, with: .color(Theme.bough))
            // Rounded where it starts and where it ends.
            ctx.stroke(p, with: .color(Theme.bough), style: .init(lineWidth: 3, lineJoin: .round))
            for u in [l.from, l.to] {
                let q = point(i, u), r = half(u) + 1.5
                ctx.fill(Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2)), with: .color(Theme.bough))
            }
            var shine = Path()
            for (n, u) in us.dropLast(3).enumerated() {
                let q = point(i, u), at = CGPoint(x: q.x, y: q.y - half(u) * 0.45)
                if n == 0 { shine.move(to: at) } else { shine.addLine(to: at) }
            }
            ctx.stroke(shine, with: .color(Theme.boughLight), style: .init(lineWidth: max(1.5, l.thick * 0.16), lineCap: .round))
        }
        // Leaves sit between the seats, so none is ever behind a name.
        let leaves: [(limb: Int, u: CGFloat, angle: Double, size: CGFloat, light: Bool)] = [
            (0, 0.10, -62, 24, false), (0, 0.13, -20, 20, true), (0, 0.505, -58, 22, true), (0, 0.53, -112, 18, false), (0, 0.955, -40, 24, false), (0, 0.97, -86, 20, true),
            (1, 0.345, -66, 19, false), (1, 0.665, -105, 18, true), (1, 0.68, -52, 20, false), (1, 0.965, -30, 21, true), (1, 0.965, -72, 17, false),
            (2, 0.49, -70, 16, true), (2, 0.735, -110, 15, false), (2, 0.985, -36, 17, true), (2, 0.24, -104, 17, false), (2, 0.985, -84, 15, false),
        ]
        for f in leaves {
            let open = max(0, min(1, grown[f.limb] * 4 - 3))
            guard open > 0.02 else { continue }
            let q = point(f.limb, f.u)
            var c = ctx
            c.translateBy(x: q.x, y: q.y - 2)
            c.rotate(by: .degrees(f.angle))
            let s = f.size * open
            let leaf = Path { p in
                p.move(to: .zero)
                p.addQuadCurve(to: CGPoint(x: s, y: 0), control: CGPoint(x: s * 0.45, y: -s * 0.48))
                p.addQuadCurve(to: .zero, control: CGPoint(x: s * 0.45, y: s * 0.48))
            }
            c.fill(leaf, with: .color(f.light ? Theme.leafLight : Theme.leaf))
        }
    }

    /// Sound leaving the beak: three arcs that grow and fade, one after another.
    /// Upward, over the head of the bird across from it, never on its face.
    static func song(_ ctx: inout GraphicsContext, beak: CGPoint, left: Bool, k: CGFloat, t: Double, dark: Bool) {
        for i in 0..<3 {
            let u = (t * 1.5 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let r = CGFloat(18 + 78 * u) * max(k, 0.2)
            var p = Path()
            p.addArc(center: beak, radius: r, startAngle: .degrees(left ? 182 : -72), endAngle: .degrees(left ? 252 : -2), clockwise: false)
            var c = ctx
            c.opacity *= min(1, 2 * sin(.pi * min(1, u * 1.05)))
            c.stroke(p, with: .color(dark ? .white : BirdRenderer.ink), style: .init(lineWidth: max(3, 15 * k), lineCap: .round))
        }
    }

    static func snore(_ ctx: inout GraphicsContext, from: CGPoint, left: Bool, size: CGFloat, t: Double) {
        for i in 0..<3 {
            let u = (t * 0.28 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            var c = ctx
            c.opacity *= min(1, 1.6 * sin(.pi * u))
            let z = c.resolve(Text("z").font(.custom("Nunito", fixedSize: size * CGFloat(0.6 + 0.6 * u)).weight(.black)).foregroundStyle(Theme.ink))
            c.draw(z, at: CGPoint(x: from.x + (left ? -1 : 1) * CGFloat(u) * size * 1.3, y: from.y - CGFloat(u) * size * 1.1))
        }
    }

    static func chip(_ ctx: inout GraphicsContext, _ name: String, note: String = "", extra more: String = "", at seat: CGPoint, dip: CGFloat, room: CGFloat, crowded: Bool, strong: Bool, check: Bool, deaf: Bool = false, dark: Bool) {
        let points = min(crowded ? 13 : 18, UIFontMetrics(forTextStyle: .footnote).scaledValue(for: 14))
        func words(_ s: String) -> GraphicsContext.ResolvedText {
            ctx.resolve(Text(s).font(.custom("Nunito", fixedSize: points).weight(.black)).foregroundStyle(strong ? Theme.onSolid : deaf ? Theme.turnText : Theme.ink))
        }
        let extra: CGFloat = check ? 36 : 20
        var short = name, text = words(name + note), width = text.measure(in: CGSize(width: 400, height: 40)).width
        // "asleep" only where the whole name still fits beside it; the z's say it anyway.
        if !more.isEmpty {
            let longer = words(name + more), w = longer.measure(in: CGSize(width: 400, height: 40)).width
            if w + extra <= room { text = longer; width = w }
        }
        while width + extra > room, short.count > 2 {
            short.removeLast()
            text = words(short.trimmingCharacters(in: .whitespaces) + "\u{2026}" + note)
            width = text.measure(in: CGSize(width: 400, height: 40)).width
        }
        let high = points + 10
        let r = CGRect(x: seat.x - (width + extra) / 2, y: seat.y + FlockLayout.nameTop(crowded: crowded) + dip * 0.6, width: width + extra, height: high)
        ctx.fill(Path(roundedRect: r, cornerRadius: high / 2), with: .color(strong ? Theme.solid : deaf ? Theme.sunGlow : Theme.chipOnScene))
        // Whoever can't hear you wears the warning's color; the bird itself is never faded.
        if deaf, !strong { ctx.stroke(Path(roundedRect: r, cornerRadius: high / 2), with: .color(Theme.turnText), lineWidth: 1.5) }
        // At dusk a dark tag on a dark sky needs an edge.
        if dark, !strong, !deaf { ctx.stroke(Path(roundedRect: r, cornerRadius: high / 2), with: .color(.white.opacity(0.38)), lineWidth: 1) }
        if check {
            var p = Path()
            p.move(to: CGPoint(x: r.minX + 10, y: r.midY)); p.addLine(to: CGPoint(x: r.minX + 14, y: r.midY + 4)); p.addLine(to: CGPoint(x: r.minX + 21, y: r.midY - 4))
            ctx.stroke(p, with: .color(Theme.signal), style: .init(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
        }
        ctx.draw(text, at: CGPoint(x: check ? r.minX + 26 : r.midX, y: r.midY), anchor: check ? .leading : .center)
    }
}
