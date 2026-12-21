import ChirpCore
import SwiftUI

extension MeetupAnswer: @retroactive Identifiable {
    public var id: UInt8 { rawValue }
    /// The order the answer buttons show in.
    static let shown: [MeetupAnswer] = [.onMyWay, .runningLate, .cantMakeIt]
    var label: String {
        switch self {
        case .onMyWay: "On my way"
        case .runningLate: "Running late"
        case .cantMakeIt: "Can't make it"
        }
    }
}

/// Meet-up spot: where, when, and who's coming. Built to
/// `v2/design/Meetup.dc.html`.
///
/// Live (real use and Demo Mode): the birdhouse's meet-up from `Mesh.meetups`.
/// Whoever set it can change it (Edit); everyone else answers. The design's
/// distance row and Guide me show only in screenshot runs: guiding needs the
/// setter's position, which a meet-up does not carry yet.
struct MeetupView: View {
    @Environment(Router.self) private var router
    @Environment(Birdhouse.self) private var birdhouse
    @Environment(Mesh.self) private var mesh
    /// Screenshot runs only: the design's answer, kept on this screen.
    @State private var rsvp: MeetupAnswer = .onMyWay
    @State private var editing = false

    private var live: Bool { !router.screenshotRun || mesh.inDemo }
    private var me: PeerID { mesh.dispatch.me }
    private var spot: MeetupBoard.Spot? { mesh.meetup }
    private var mine: Bool { spot?.setBy == me }

    var body: some View {
        if live, spot == nil {
            noMeetup
        } else {
            meetupScreen
        }
    }

    private var noMeetup: some View {
        VStack(spacing: 0) {
            HStack {
                CoverBackButton(title: "Chat") { router.overlay = nil; router.tab = .chat }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 9)
            Spacer()
            VStack(spacing: 12) {
                Text("No meet-up right now")
                    .font(.nunito(22, .black, relativeTo: .title2))
                    .accessibilityAddTraits(.isHeader)
                Text("Set a spot and a time, and everyone in \(birdhouse.displayName) can say if they're coming.")
                    .font(.nunito(16, .bold, relativeTo: .body))
                    .foregroundStyle(Theme.inkSecondary)
                    .multilineTextAlignment(.center)
                if mesh.rollCallChannel != nil {
                    Button { editing = true } label: {
                        Text("Set a meet-up")
                            .font(.nunito(16, .black, relativeTo: .body))
                            .foregroundStyle(Theme.onSolid)
                            .padding(.horizontal, 22)
                            .frame(minHeight: 48)
                            .background(Theme.solid, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("meetup.set")
                    .padding(.top, 6)
                }
            }
            .padding(.horizontal, 32)
            Spacer()
        }
        .foregroundStyle(Theme.ink)
        .screenBackground()
        .sheet(isPresented: $editing) { MeetupComposer(spot: nil) }
    }

    private var meetupScreen: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 20)
                    .padding(.top, 9)
                spotCard
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                comingCard
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                rsvpRow
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 24)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Theme.ink)
        .screenBackground()
        .sheet(isPresented: $editing) { MeetupComposer(spot: spot) }
    }

    // MARK: Live words

    private func name(of peer: PeerID) -> String? {
        birdhouse.others.first { $0.peer == peer }?.name ?? mesh.dispatch.roster.person(peer)?.name
    }

    private var setByLine: String {
        guard live, let spot else { return "Meet-up · set by \(MeetupDemo.setBy.name)" }
        return "Meet-up · set by " + (spot.setBy == me ? "you" : (name(of: spot.setBy) ?? "a friend"))
    }

    private var placeLine: String { live ? (spot?.place ?? "") : MeetupDemo.place }

    private func whenLine(now: Date) -> String {
        guard live, let spot else { return MeetupDemo.when }
        return "\(spot.at.formatted(date: .omitted, time: .shortened)) · \(MeetupTime.relative(spot.at, now: now))"
    }

    private var rows: [MeetupDemo.Row] {
        guard live, let spot else { return MeetupDemo.rows(you: birdhouse.you, yourAnswer: rsvp) }
        let board = mesh.meetups
        func status(_ a: MeetupAnswer?) -> MeetupDemo.Status {
            switch a {
            case .onMyWay: .onMyWay
            case .runningLate: .late
            case .cantMakeIt: .notComing
            case nil: .noAnswer
            }
        }
        let friends = mesh.dispatch.friends
        var out: [MeetupDemo.Row] = birdhouse.others.compactMap { p in
            guard let peer = p.peer, friends.contains(peer) || board.answers[peer] != nil || spot.setBy == peer
            else { return nil }
            return MeetupDemo.Row(id: p.id, name: p.name, palette: p.palette,
                                  status: spot.setBy == peer ? .setIt : status(board.answer(of: peer)))
        }
        out.append(MeetupDemo.Row(id: birdhouse.you.id, name: "You", palette: birdhouse.you.palette,
                                  status: mine ? .setIt : status(board.answer(of: me))))
        return out
    }

    private var yourAnswer: MeetupAnswer? { live ? mesh.meetups.answer(of: me) : rsvp }

    // MARK: Header

    private var header: some View {
        HStack {
            CoverBackButton(title: "Chat") {
                router.overlay = nil
                router.tab = .chat
            }
            Spacer()
            if !live || mine {
                Button {
                    if live { editing = true }
                } label: {
                    Text("Edit")
                        .font(.nunito(16, .heavy, relativeTo: .body))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 4)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit meet-up")
                .accessibilityIdentifier("meetup.edit")
            }
        }
    }

    // MARK: The spot

    private var spotCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            MeetupHillScene()
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(setByLine.uppercased())
                    .font(.nunito(13, .black, relativeTo: .caption))
                    .tracking(1.04)
                    .foregroundStyle(Theme.purple)
                Text(placeLine)
                    .font(.nunito(26, .black, relativeTo: .title))
                    .lineHeight(.multiple(factor: 1.15))   // the design's line-height
                    .accessibilityAddTraits(.isHeader)
                TimelineView(.periodic(from: .now, by: 30)) { t in
                    Text(whenLine(now: t.date))
                        .font(.nunito(16, .heavy, relativeTo: .body))
                        .foregroundStyle(Theme.inkBody)
                }
                if !live {
                    directions
                        .padding(.top, 10)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 16)
            .padding(.horizontal, 18)
            .padding(.bottom, 18)
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Theme.shadow, radius: 15, y: 10)
    }

    private var directions: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Theme.solid)
                MeetupPointer()
                    .fill(Theme.onSolid)
                    .rotationEffect(.degrees(-30))
            }
            .frame(width: 36, height: 36)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                Text(MeetupDemo.distance)
                    .font(.nunito(17, .black, relativeTo: .headline))
                Text(MeetupDemo.travel)
                    .font(.nunito(14, .bold, relativeTo: .subheadline))
                    .foregroundStyle(Theme.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            // Screenshot runs only (see the type's note): no action to take yet.
            Button {} label: {
                Text("Guide me")
                    .font(.nunito(15, .black, relativeTo: .subheadline))
                    .foregroundStyle(Theme.onSolid)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(Theme.solid, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(Theme.morning, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: Who's coming

    private var comingCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Who's coming")
                .font(.nunito(15, .black, relativeTo: .subheadline))
                .foregroundStyle(Theme.inkSecondary)
                .padding(.top, 10)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            let rows = self.rows
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                comingRow(row)
                    .overlay(alignment: .bottom) {
                        if index < rows.count - 1 {
                            Rectangle().fill(Theme.quiet).frame(height: 1)
                        }
                    }
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func comingRow(_ row: MeetupDemo.Row) -> some View {
        HStack(spacing: 12) {
            CoverBirdDisc(palette: row.palette, diameter: 36, center: CGPoint(x: 15, y: 22), scale: 0.11)
            Text(row.name)
                .font(.nunito(16, .black, relativeTo: .body))
                .frame(maxWidth: .infinity, alignment: .leading)
            switch row.status {
            case .there:
                CoverChip(text: "There", fill: Theme.signalSoft, foreground: Theme.okText)
            case .setIt:
                CoverChip(text: "Set it", fill: Theme.signalSoft, foreground: Theme.okText)
            case .onMyWay:
                CoverChip(text: "On my way", fill: Theme.signalSoft, foreground: Theme.okText)
            case .noAnswer:
                Text("No answer yet")
                    .font(.nunito(14, .heavy, relativeTo: .subheadline))
                    .foregroundStyle(Theme.inkSecondary)
            case .late:
                CoverChip(text: "Running late", fill: Theme.dangerSoft, foreground: Theme.lateText)
            case .notComing:
                CoverChip(text: "Can't make it", fill: Theme.pendingFill, foreground: Theme.inkSecondary)
            case .away(let minutes):
                Text("\(minutes) min away")
                    .font(.nunito(14, .heavy, relativeTo: .subheadline))
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    // MARK: Your answer

    @ViewBuilder
    private var rsvpRow: some View {
        if !(live && mine) {
            MeetupFlexRow(spacing: 8) {
                ForEach(MeetupAnswer.shown) { choice in
                    rsvpButton(choice)
                }
            }
        }
    }

    private func rsvpButton(_ choice: MeetupAnswer) -> some View {
        let selected = yourAnswer == choice
        return Button {
            if live { mesh.answerMeetup(choice) } else { rsvp = choice }
        } label: {
            Text(choice.label)
                .font(.nunito(14, .black, relativeTo: .subheadline))
                .foregroundStyle(selected ? BirdRenderer.ink : Theme.ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if selected {
                        // The file's `inset 0 -3px 0 #F2A100` under a sun fill.
                        ZStack(alignment: .top) {
                            Capsule().fill(Theme.sunDeep)
                            Capsule().fill(Theme.sun).padding(.bottom, 3)
                        }
                        .clipShape(Capsule())
                    } else {
                        Capsule().fill(Theme.card)
                            .overlay(Capsule().strokeBorder(Theme.solid, lineWidth: 2))
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("meetup.answer.\(choice.rawValue)")
    }
}

/// The file's `flex: 1 1 auto` row: each button its natural width plus an
/// equal share of what is left; shrinks in proportion when it does not fit.
struct MeetupFlexRow: Layout {
    var spacing: CGFloat

    private func widths(_ total: CGFloat, _ subviews: Subviews) -> [CGFloat] {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        let available = total - spacing * CGFloat(max(subviews.count - 1, 0))
        let sum = ideal.reduce(0, +)
        guard sum > 0, !subviews.isEmpty else { return ideal }
        if sum <= available {
            let extra = (available - sum) / CGFloat(subviews.count)
            return ideal.map { $0 + extra }
        }
        return ideal.map { $0 * available / sum }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        let total = proposal.width ?? (ideal.reduce(0, +) + spacing * CGFloat(max(subviews.count - 1, 0)))
        let w = widths(total, subviews)
        let height = zip(subviews, w).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max() ?? 0
        return CGSize(width: total, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let w = widths(bounds.width, subviews)
        var x = bounds.minX
        for (view, width) in zip(subviews, w) {
            view.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                       proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}

/// The small arrow in the directions row: `M18 8 L25 25 L18 21 L11 25 Z` in a 36 box.
struct MeetupPointer: Shape {
    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 36
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * k, y: rect.minY + y * k) }
        var path = Path()
        path.move(to: p(18, 8))
        path.addLine(to: p(25, 25))
        path.addLine(to: p(18, 21))
        path.addLine(to: p(11, 25))
        path.closeSubpath()
        return path
    }
}

/// The 358 x 132 hill scene at the top of the meet-up card: sky, two ranges of
/// hills, the gondola on its cable and the lilac flag, at the file's coordinates.
struct MeetupHillScene: View {
    var body: some View {
        Canvas { ctx, size in
            let k = size.width / 358
            ctx.scaleBy(x: k, y: k)
            ctx.fill(Path(CGRect(x: 0, y: 0, width: 358, height: 132)),
                     with: .linearGradient(Gradient(colors: [Theme.hillTop, Theme.hillBottom]),
                                           startPoint: .zero, endPoint: CGPoint(x: 0, y: 132)))
            ctx.fill(Self.polygon([(0, 132), (0, 92), (70, 54), (120, 80), (190, 30), (260, 74), (310, 48),
                                   (358, 70), (358, 132)]),
                     with: .color(Theme.farHills.opacity(0.75)))
            ctx.fill(Self.polygon([(0, 132), (0, 108), (90, 84), (170, 102), (250, 86), (358, 104), (358, 132)]),
                     with: .color(Theme.card))
            var cable = Path()
            cable.move(to: CGPoint(x: 60, y: 40)); cable.addLine(to: CGPoint(x: 300, y: 96))
            ctx.stroke(cable, with: .color(Theme.ink.opacity(0.6)), lineWidth: 2)

            // Gondola, translate(180 68)
            var g = ctx
            g.translateBy(x: 180, y: 68)
            var hanger = Path()
            hanger.move(to: .zero); hanger.addLine(to: CGPoint(x: 0, y: -6))
            g.stroke(hanger, with: .color(Theme.ink), lineWidth: 2)
            g.fill(Path(roundedRect: CGRect(x: -16, y: -6, width: 32, height: 24), cornerRadius: 6),
                   with: .color(Theme.gondola))
            g.fill(Path(roundedRect: CGRect(x: -11, y: -1, width: 9, height: 8), cornerRadius: 2),
                   with: .color(Theme.gondolaWindow))
            g.fill(Path(roundedRect: CGRect(x: 2, y: -1, width: 9, height: 8), cornerRadius: 2),
                   with: .color(Theme.gondolaWindow))

            // Flag, translate(296 84)
            var f = ctx
            f.translateBy(x: 296, y: 84)
            var pole = Path()
            pole.move(to: CGPoint(x: 0, y: 26)); pole.addLine(to: CGPoint(x: 0, y: -14))
            f.stroke(pole, with: .color(Theme.ink), style: .init(lineWidth: 3, lineCap: .round))
            f.fill(Self.polygon([(0, -14), (26, -6), (0, 2)]), with: .color(Theme.flag))
        }
        .aspectRatio(358.0 / 132.0, contentMode: .fit)
    }

    static func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
        var p = Path()
        guard let first = points.first else { return p }
        p.move(to: CGPoint(x: first.0, y: first.1))
        for pt in points.dropFirst() { p.addLine(to: CGPoint(x: pt.0, y: pt.1)) }
        p.closeSubpath()
        return p
    }
}

/// Meetup's demo content, as `Meetup.dc.html` shows it.
enum MeetupDemo {
    enum Status: Equatable { case there, away(minutes: Int), late, notComing, setIt, onMyWay, noAnswer }

    struct Row: Identifiable {
        var id: String
        var name: String
        var palette: BirdPalette
        var status: Status
    }

    static let setBy = Birdhouse.jon
    static let place = "Bottom of the blue gondola"
    static let when = "3:30 PM · in 25 min"
    static let distance = "420 m, downhill"
    static let travel = "About 6 min on skis"

    static func rows(you: Person, yourAnswer: MeetupAnswer) -> [Row] {
        let yourStatus: Status
        switch yourAnswer {
        case .onMyWay: yourStatus = .away(minutes: 6)
        case .runningLate: yourStatus = .late
        case .cantMakeIt: yourStatus = .notComing
        }
        return [
            Row(id: Birdhouse.jon.id, name: Birdhouse.jon.name, palette: Birdhouse.jon.palette, status: .there),
            Row(id: Birdhouse.maya.id, name: Birdhouse.maya.name, palette: Birdhouse.maya.palette, status: .away(minutes: 3)),
            Row(id: you.id, name: "You", palette: you.palette, status: yourStatus),
            Row(id: Birdhouse.priya.id, name: Birdhouse.priya.name, palette: Birdhouse.priya.palette, status: .late),
        ]
    }
}

/// Set a meet-up, or change yours: a place and a time. Sent to the birdhouse.
struct MeetupComposer: View {
    let spot: MeetupBoard.Spot?
    @Environment(Mesh.self) private var mesh
    @Environment(\.dismiss) private var dismiss
    @State private var place = ""
    @State private var time = MeetupTime.suggestion(now: .now)
    @FocusState private var placeFocused: Bool

    private var ready: Bool { !MeetupBoard.clean(place).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Bottom of the blue gondola", text: $place)
                        .focused($placeFocused)
                        .submitLabel(.done)
                        .accessibilityIdentifier("meetup.place")
                } header: {
                    Text("Where")
                } footer: {
                    Text("A place everyone will know. Your location is not shared.")
                }
                Section("When") {
                    DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                        .accessibilityIdentifier("meetup.time")
                }
            }
            .navigationTitle(spot == nil ? "Set a meet-up" : "Change meet-up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(spot == nil ? "Set" : "Save") { save() }
                        .disabled(!ready)
                        .accessibilityIdentifier("meetup.save")
                }
            }
        }
        .onAppear {
            if let spot { place = spot.place; time = spot.at }
            placeFocused = spot == nil
        }
    }

    private func save() {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        let at = MeetupTime.next(hour: c.hour ?? 0, minute: c.minute ?? 0, now: .now)
        if mesh.setMeetup(place: place, at: at) { dismiss() }
    }
}
