import SwiftUI
import ChirpCore

/// Talk: the birdhouse's line. Built to `v2/design/Talk-Listen` (someone has the
/// line) and `Talk-Hold` (you are talking), plus the quiet line neither file
/// shows. The tab bar under it belongs to MainTabs.
struct TalkView: View {
    @Environment(Birdhouse.self) private var birdhouse
    @Environment(Router.self) private var router
    @Environment(LiveCaptions.self) private var captions
    @Environment(Transport.self) private var transport
    @Environment(Mesh.self) private var mesh
    @Environment(Voice.self) private var voice
    @Environment(Store.self) private var store
    /// The birdhouse size at which the starter last opened Big Birdhouse's card: it
    /// comes back only when the birdhouse grows again.
    @AppStorage("bigBirdhouseCardSeenAt") private var bigBirdhouseCardSeenAt = 0
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var holding = false
    /// Let go with nobody there to hear it (the lead, 2026-12-24): Talk says so
    /// under the button, with Invite someone, until someone shows up or the next hold.
    @State private var spokeToNobody = false
    @State private var confirmLeave = false
    @State private var holdStart: Date?
    /// Set when a hold slid away; stays set until the finger lifts.
    @State private var cancelled = false
    /// A bird you tapped: its words show in the status line for a moment.
    @State private var asked: PeerID?

    /// The branch (the lead, 2026-12-31). The approved design's pictures keep the wire.
    private var flocking: Bool { !router.screenshotRun }
    private var singer: PeerID? { if case .listening = line { voice.floor.speaker?.peer } else { nil } }
    /// The friend a relayed bird is heard through.
    private func through(_ m: Flock.Member) -> String? {
        mesh.dispatch.roster.person(m.id)?.via.flatMap { mesh.dispatch.roster.person($0)?.name }
    }
    private var relayName: String? { mesh.flock.members.first(where: \.relayed).flatMap(through) }

    private enum Line: Equatable {
        case you
        case listening(Person)
        case quiet
    }

    /// Your microphone is live: the floor is yours, not just your finger down
    /// (a refused hold shows who has the line instead).
    private var talking: Bool { voice.floor.microphoneIsOpen || router.forceTalking }

    private var line: Line {
        if talking { return .you }
        if let t = birdhouse.talker, !t.isYou { return .listening(t) }
        return .quiet
    }

    /// Who sits on the wire: the others who can hear you, whoever had the line first.
    private var wireBirds: [Person] {
        var list = birdhouse.hearing
        if let t = birdhouse.talker, let i = list.firstIndex(of: t) {
            list.remove(at: i)
            list.insert(t, at: 0)
        }
        return Array(list.prefix(3))
    }

    var body: some View {
        @Bindable var voice = voice
        content
            .onAppear {
                // Hop on the line is the tap that asks for other phones: Local Network asks now,
                // and the friends you are with can find you before anyone talks.
                if RadioWish.startsOnTalk(sandboxed: transport.sandboxed, screenshotRun: router.screenshotRun) { transport.start() }
            }
            .onChange(of: birdhouse.hearing.count) { _, n in if n > 0 { spokeToNobody = false } }
            .alert("The microphone isn't working", isPresented: $voice.microphoneUnavailable) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Nothing was sent. You can still hear everyone. Try holding Talk again in a moment.")
            }
    }

    private var content: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    if mesh.inDemo { demoBanner }
                    if !router.screenshotRun || mesh.inDemo { birdhouseAlert }
                    header
                    statusRow
                        .padding(.top, 2)
                        .padding(.horizontal, 20)
                    if flocking {
                        flockArea
                    } else {
                    SceneCard { TalkScene(mode: sceneMode, birds: wireBirds) }
                        .padding(.top, 16)
                        .padding(.horizontal, 16)
                    Group {
                        if let words = spokeToNobodyWords { spokeToNobodyCard(words) }
                        else if let invite = aloneInvite { inviteCard(invite.channel, link: invite.link) } else { captionCard }
                    }
                    .padding(.top, 12)
                    .padding(.horizontal, 16)
                    Spacer(minLength: 28)
                    }
                    talkArea(button: flocking ? TalkButtonFace.size(screen: geo.size.height) : TalkButtonFace.full)
                    if flocking {
                        // Under the button, so talking never waits behind a list of names.
                        if typeSize.isAccessibilitySize {
                            FlockWords(flock: mesh.flock, singer: singer, through: relayName).padding(.horizontal, 16).padding(.top, 14)
                        }
                        Color.clear.frame(height: 10)
                    } else { Spacer(minLength: 24) }
                }
                .frame(minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { if flocking { FlockSky().ignoresSafeArea(edges: .top) } }
        .foregroundStyle(Theme.ink)
        .sensoryFeedback(.impact(weight: .medium), trigger: holding)
        .animation(.snappy(duration: 0.15), value: talking)
    }

    /// The branch, and under it only what the moment needs: an invite while you
    /// are alone, or the words of whoever is talking once captions are on.
    @ViewBuilder private var flockArea: some View {
        FlockScene(flock: mesh.flock, you: birdhouse.you, talking: talking, singer: singer,
                   level: { [engine = voice.engine, demo = mesh.inDemo, talking] in
                       talking ? engine.level : demo ? nil : engine.heardLevel
                   },
                   ask: { asked = $0 }, through: relayName)
            // On the smallest phone the button gets smaller, then the birds; "Hold to talk" never leaves the screen.
            .frame(minHeight: typeSize.isAccessibilitySize ? 260 : 212, maxHeight: .infinity)
            .overlay(alignment: .top) {
                if line != .quiet, card == .captioning, !mesh.inDemo, !typeSize.isAccessibilitySize {
                    captionCard.padding(.horizontal, 16).padding(.top, 10).transition(.opacity)
                }
            }
            .task(id: asked) {
                guard asked != nil else { return }
                try? await Task.sleep(for: .seconds(4))
                if !Task.isCancelled { asked = nil }
            }
        if let words = spokeToNobodyWords {
            spokeToNobodyCard(words).padding(.horizontal, 16).padding(.bottom, 14)
        } else if let invite = aloneInvite {
            inviteCard(invite.channel, link: invite.link).padding(.horizontal, 16).padding(.bottom, 14)
        }
        if typeSize.isAccessibilitySize {
            if line != .quiet, card == .captioning, !mesh.inDemo { captionCard.padding(.horizontal, 16).padding(.bottom, 14) }
        }
    }

    private var sceneMode: TalkScene.Mode {
        switch line {
        case .you: .holding
        case .listening: .listening
        case .quiet: .quiet
        }
    }

    // MARK: Demo banner

    /// Demo Mode (App Review 2.1(a)): a thin strip over the header, with the
    /// way out. Not in the design files; the copy was approved by Jackson.
    private var demoBanner: some View {
        HStack(spacing: 8) {
            Text("Demo birdhouse. Nothing leaves this phone.")
                .font(.nunito(13, .heavy, relativeTo: .footnote))
                .foregroundStyle(Theme.turnText)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Leave demo") { router.leaveDemo(mesh, birdhouse: birdhouse) }
                .font(.nunito(13, .black, relativeTo: .footnote))
                .foregroundStyle(Theme.ink)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
                .accessibilityIdentifier("talk.leaveDemo")
        }
        .padding(.horizontal, 20)
        .background(Theme.sunGlow)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("talk.demoBanner")
    }

    // MARK: Birdhouse alert

    /// One line under the header, most urgent first: someone asked for help,
    /// a roll call is waiting on you, or a friend just pinged you.
    @ViewBuilder private var birdhouseAlert: some View {
        let me = mesh.dispatch.me
        let board = mesh.rollCalls
        if let first = board.needingHelp(except: me).first {
            alertStrip(text: "\(personName(first)) needs help", action: "See", fill: Theme.dangerSoft,
                       ink: Theme.danger, id: "talk.helpAlert") { router.overlay = .rollCall }
        } else if board.waitingOn(me), let ask = board.ask {
            alertStrip(text: "\(personName(ask.from)) asked: everyone OK?", action: "Answer", fill: Theme.sunGlow,
                       ink: Theme.turnText, id: "talk.rollCallAlert") { router.overlay = .rollCall }
        } else if let ping = mesh.lastPing {
            TimelineView(.periodic(from: .now, by: 5)) { context in
                if context.date.timeIntervalSince(ping.at) < 20 {
                    alertStrip(text: "\(personName(ping.from)) pinged you", action: nil, fill: Theme.signalSoft,
                               ink: Theme.okText, id: "talk.pingAlert") {}
                }
            }
        } else if !mesh.inDemo, BigBirdhouse.showsCard(birds: mesh.birdhouseBirds, startedByMe: mesh.startedBirdhouse,
                                                   unlocked: store.unlocked,
                                                   dismissedAt: bigBirdhouseCardSeenAt == 0 ? nil : bigBirdhouseCardSeenAt) {
            let n = mesh.birdhouseBirds
            alertStrip(text: "\(birdhouse.displayName) has \(n) birds. Big Birdhouse lets it grow.", action: "See",
                       fill: Theme.sunGlow, ink: Theme.turnText, id: "talk.bigBirdhouseCard") {
                bigBirdhouseCardSeenAt = n
                router.bigBirdhouse = .grew(birds: n)
            }
        }
    }

    private func personName(_ peer: PeerID) -> String {
        birdhouse.others.first { $0.peer == peer }?.name ?? mesh.dispatch.roster.person(peer)?.name ?? "Someone"
    }

    private func alertStrip(text: String, action: String?, fill: Color, ink: Color, id: String,
                            perform: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Text(text)
                .font(.nunito(14, .black, relativeTo: .subheadline))
                .foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action {
                Button(action, action: perform)
                    .font(.nunito(14, .black, relativeTo: .subheadline))
                    .foregroundStyle(Theme.ink)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 44)
        .background(fill)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center) {
            BirdhouseMenu(items: menuItems, confirmLeave: $confirmLeave)
                .equatable()
            .alert("Leave \(birdhouse.displayName)?", isPresented: $confirmLeave) {
                Button("Leave", role: .destructive) { router.leaveBirdhouse(mesh: mesh, birdhouse: birdhouse) }
                Button("Stay", role: .cancel) {}
            } message: {
                Text("To come back, you need an invite again.")
            }

            Spacer(minLength: 12)

            Button {
                router.editingBird = true
            } label: {
                BirdAvatar(palette: birdhouse.you.palette, size: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("You and settings")
        }
        // The files start the header 56 pt from the top of a 390 x 844 phone,
        // whose safe area is 47 pt.
        .padding(.top, 9)
        .padding(.horizontal, 20)
    }

    private var menuItems: BirdhouseMenu.Items {
        .init(title: birdhouse.displayName,
              channel: mesh.birdhouseChannel,
              others: mesh.otherBirdhouses,
              rollCall: mesh.rollCallChannel != nil,
              inDemo: mesh.inDemo,
              started: mesh.startedBirdhouse,
              big: mesh.bigBirdhouse,
              unlocked: store.unlocked,
              offerBig: BigBirdhouse.invite(birds: mesh.birdhouseBirds, startedByMe: mesh.startedBirdhouse, unlocked: store.unlocked) == .offerBigBirdhouse,
              captions: flocking ? captions.card : .hidden)
    }

    private var statusRow: some View {
        let n = flocking ? mesh.flock.members.count { $0.mood == .awake } : birdhouse.hearing.count
        let radio: LineRadio = transport.localNetworkBlocked ? .blocked : transport.running ? .looking : .off
        let deaf = flocking && asked == nil && line != .you ? Self.closedWords(birdhouse.appClosed) : nil
        let words = asked.flatMap { id in mesh.flock.members.first { $0.id == id } }
            .map { Flock.words($0, singing: $0.id == singer, through: through($0)) }
            ?? Self.statusWords(hearing: n, closed: Self.closedWords(birdhouse.appClosed),
                                holding: line == .you, radio: radio)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                if line == .you {
                    TalkDot(fill: Theme.coralHot, ring: Theme.coralSoft)
                    Text(words).foregroundStyle(Theme.danger)
                } else {
                    if deaf == nil { LineBars() } else {
                        // Full green bars next to "can't hear you" read as good news.
                        Image(systemName: "speaker.slash.fill").foregroundStyle(Theme.warnOnSky).accessibilityHidden(true)
                    }
                    Text(Self.warned(words, about: deaf)).foregroundStyle(radio == .blocked ? Theme.danger : flocking ? Theme.ink : Theme.inkSecondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("talk.status")
            if radio == .blocked {
                Button("Turn on Local Network in Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .accessibilityIdentifier("talk.localNetworkSettings")
            }
        }
        .font(.label)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    enum LineRadio { case off, looking, blocked }

    /// Talk's one status line (the two-newcomer walk, 2026-12-24): alone with
    /// the radio up it says it is looking, so nobody wonders if it works; with
    /// Local Network off it says why nobody will ever show up; holding alone
    /// it no longer says "0 hearing you".
    static func statusWords(hearing n: Int, closed: String?, holding: Bool, radio: LineRadio) -> String {
        if radio == .blocked { return "Can't find anyone: Local Network is off" }
        if holding { return n == 0 ? "You have the line · nobody nearby yet" : "You have the line · \(n) hearing you" }
        if n == 0 {
            if let closed { return "Just you on the line · \(closed)" }
            return radio == .looking ? "Just you on the line · looking for friends nearby" : "Just you on the line"
        }
        return "You + \(n) on the line · \(closed ?? "all in range")"
    }

    /// The status line with the part about who can't hear you in the warning color.
    static func warned(_ words: String, about deaf: String?) -> AttributedString {
        var s = AttributedString(words)
        if let deaf, let r = s.range(of: deaf) { s[r].foregroundColor = Theme.warnOnSky }
        return s
    }

    static func closedWords(_ people: [Person]) -> String? {
        switch people.count {
        case 0: nil
        case 1: people[0].locked ? "\(people[0].name)'s phone is locked" : "\(people[0].name) closed the app"
        // Some asleep, some elsewhere: what they share is that they can't hear.
        case _ where people.contains(where: \.locked): "\(people.count) can't hear you"
        default: "\(people.count) closed the app"
        }
    }

    private var aloneInvite: (channel: Channel, link: URL)? {
        guard !mesh.inDemo, line == .quiet, mesh.birdhouseBirds <= 1,
              let channel = mesh.birdhouseChannel, let link = BirdhouseInvite.link(for: channel) else { return nil }
        return (channel, link)
    }

    private var spokeToNobodyWords: String? {
        line == .quiet ? Self.afterTalkingAlone(spokeToNobody: spokeToNobody, hearing: birdhouse.hearing.count, inDemo: mesh.inDemo) : nil
    }

    /// Right after a hold with nobody there (the lead, 2026-12-24): one warm line and
    /// Invite someone, in the card just above the button, where the eyes are when you let go.
    private func spokeToNobodyCard(_ words: String) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text(words)
                    .font(.nunito(17, .black, relativeTo: .headline))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("talk.spokeToNobody")
                if let channel = mesh.birdhouseChannel, let link = BirdhouseInvite.link(for: channel) {
                    ShareLink(item: link,
                              subject: Text("Join \(channel.name) on ChirpChirps"),
                              message: Text("Join my birdhouse on ChirpChirps, so we can talk with no signal. Open this link on your iPhone.")) {
                        Label("Invite someone", systemImage: "person.badge.plus")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("talk.inviteAfterTalk")
                }
            }
        }
        .transition(.opacity)
        .accessibilityElement(children: .contain)
    }

    private func inviteCard(_ channel: Channel, link: URL) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                // Started it: nobody has the link yet. Joined it: whoever sent the
                // link just isn't close enough yet.
                Text(mesh.startedBirdhouse ? "Nobody else is here yet" : "You're in \(channel.name)")
                    .font(.nunito(17, .black, relativeTo: .headline))
                    .accessibilityAddTraits(.isHeader)
                Text(mesh.startedBirdhouse
                     ? "Send your invite to the friends you're with. When they open it on their iPhone, they hop on the line with you."
                     : "When your friends are close enough to hear you, they show up here. You can invite others too.")
                    .font(.meta)
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                ShareLink(item: link,
                          subject: Text("Join \(channel.name) on ChirpChirps"),
                          message: Text("Join my birdhouse on ChirpChirps, so we can talk with no signal. Open this link on your iPhone.")) {
                    Label("Invite friends", systemImage: "person.badge.plus")
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 8)
                .accessibilityIdentifier("talk.invite")
                #if DEBUG
                // InviteWhenAloneTests reads the link here to open it on a second
                // simulator (a test can't read the pasteboard without iOS asking).
                if UserDefaults.standard.bool(forKey: "ChirpShowInviteLink") {
                    Text(link.absoluteString).font(.caption2).accessibilityIdentifier("talk.inviteLinkDebug")
                }
                #endif
            }
        }
        .shadow(color: Color.hex(0x14233F, opacity: 0.05), radius: 0, y: 1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("talk.inviteCard")
    }

    // MARK: Caption

    @ViewBuilder private var captionCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                switch line {
                case .listening(let talker):
                    captionHeader(dot: TalkDot(fill: Theme.sun, ring: Theme.sunGlow), name: talker.name) {
                        if !router.screenshotRun, let start = voice.floor.speaker?.claimedAt {
                            TimelineView(.periodic(from: start, by: 1)) { tl in
                                Text(TalkDemo.clock(max(0, tl.date.timeIntervalSince(start))))
                            }
                        } else {
                            Text(TalkDemo.listenElapsed)
                        }
                    } meter: {
                        if router.screenshotRun || talker.peer == nil {
                            VoiceMeter()   // the design's drawing; the demo's birds have no voice
                        } else {
                            LiveVoiceMeter(level: { [engine = voice.engine] in engine.heardLevel }, color: Theme.sunDeep)
                        }
                    }
                    captionLine(listenCaption(talker))
                case .you:
                    captionHeader(dot: TalkDot(fill: Theme.coralHot, ring: Theme.coralSoft), name: "You") {
                        if router.forceTalking || holdStart == nil {
                            Text(TalkDemo.holdElapsed)
                        } else if let start = holdStart {
                            TimelineView(.periodic(from: start, by: 1)) { tl in
                                Text(TalkDemo.clock(tl.date.timeIntervalSince(start)))
                            }
                        }
                    } meter: {
                        if router.screenshotRun || router.forceTalking {
                            VoiceMeter(heights: TalkDemo.holdMeter, played: TalkDemo.holdMeter.count, color: Theme.coralHot)
                        } else {
                            LiveVoiceMeter(level: { [engine = voice.engine] in engine.level })
                        }
                    }
                    captionLine(router.screenshotRun || router.forceTalking
                                ? TalkDemo.holdCaption : (voice.myCaption ?? "\u{2026}"))
                case .quiet:
                    HStack(spacing: 8) {
                        TalkDot(fill: Theme.hairline, ring: Theme.quiet)
                        Text("Quiet")
                            .font(.nunito(15, .black, relativeTo: .subheadline))
                    }
                    Text("Hold the button and everyone on the line hears you.")
                        .font(.meta)
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .shadow(color: Color.hex(0x14233F, opacity: 0.05), radius: 0, y: 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(captionAccessibilityLabel)
        .contextMenu { captionModeMenu }
        .alert("Captions", isPresented: noticeShown) {
            if captions.card == .denied {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(captions.notice ?? "")
        }
    }

    /// The card as the design shows it on screenshot runs; otherwise what this
    /// phone allows.
    private var card: CaptionCard { router.screenshotRun ? .captioning : captions.card }

    /// The talker's live caption; the design's words on screenshot runs and
    /// for the demo birdhouse's fixtures, which have no voice.
    private func listenCaption(_ talker: Person) -> String {
        if router.screenshotRun || talker.peer == nil { return TalkDemo.listenCaption }
        guard let words = voice.caption(of: talker) else { return "\u{2026}" }
        // Same on-device screening as Chat (guideline 1.2).
        return TextScreen.isObjectionable(words) ? "Hidden caption" : words
    }

    private var noticeShown: Binding<Bool> {
        Binding(get: { captions.notice != nil }, set: { if !$0 { captions.notice = nil } })
    }

    @ViewBuilder private var captionModeMenu: some View {
        Button("Captions on") { captions.send(.chose(.on)) }
        Button("Captions only, no sound") { captions.send(.chose(.only)) }
        Button("Captions off") { captions.send(.chose(.off)) }
    }

    /// The caption under the speaker, or what stands in for it.
    @ViewBuilder private func captionLine(_ text: String) -> some View {
        switch card {
        case .captioning:
            captionText(text)
        case .hidden:
            EmptyView()
        case .offer:
            Button { captions.send(.tappedCaptions) } label: {
                Text("Turn on captions")
                    .font(.nunito(15, .black, relativeTo: .subheadline))
                    .underline()
                    .frame(minHeight: 44, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows what people say as text, made on your phone")
        case .denied:
            captionStatus("Captions are off in Settings.")
        case .unavailable:
            captionStatus("Captions are not available for your language yet.")
        }
    }

    private func captionStatus(_ s: String) -> some View {
        Text(s)
            .font(.meta)
            .foregroundStyle(Theme.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var captionAccessibilityLabel: String {
        switch line {
        case .listening(let t): return Self.spokenCaption(who: t.name, said: listenCaption(t), card: card)
        case .you:
            // Your own words as the phone heard them: the design's sentence only
            // on screenshot runs, never read out to someone actually talking.
            let said = router.screenshotRun || router.forceTalking ? TalkDemo.holdCaption : voice.myCaption
            return Self.spokenCaption(who: "You", said: said, card: card)
        case .quiet: return "The line is quiet."
        }
    }

    /// What VoiceOver says for the caption card. No words yet (nil, empty or
    /// the "…" placeholder) reads as "Maya is talking.", not as a caption.
    static func spokenCaption(who: String, said: String?, card: CaptionCard) -> String {
        let words = said?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let talking = who == "You" ? "You are talking." : "\(who) is talking."
        switch card {
        case .captioning: return words.isEmpty || words == "\u{2026}" ? talking : "Live caption. \(who): \(words)"
        case .hidden: return talking
        case .offer: return "\(talking) Captions are not on yet."
        case .denied: return "\(talking) Captions are off in Settings."
        case .unavailable: return "\(talking) Captions are not available for your language yet."
        }
    }

    private func captionHeader<Time: View, Meter: View>(dot: TalkDot, name: String,
                                                        @ViewBuilder time: () -> Time,
                                                        @ViewBuilder meter: () -> Meter) -> some View {
        HStack(spacing: 8) {
            dot
            Text(name)
                .font(.nunito(15, .black, relativeTo: .subheadline))
            time()
                .font(.meta)
                .monospacedDigit()
                .foregroundStyle(Theme.inkSecondary)
            Spacer(minLength: 8)
            meter()
                .frame(width: 74)
        }
    }

    private func captionText(_ s: String) -> some View {
        Text("\u{201C}\(s)\u{201D}")
            .font(.bodyHeavy)
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Talk button

    private func talkArea(button: CGFloat) -> some View {
        VStack(spacing: 8) {
            TalkButtonFace(talking: talking, palette: birdhouse.you.palette, size: button, busy: talkingFriend?.palette)
                .contentShape(Circle())
                .gesture(holdGesture)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(talking ? "Talking, let go to send" : "Hold to talk")
                .accessibilityValue(talkingFriend.map { "\($0.name) is talking" } ?? "")
                .accessibilityHint(talking
                    ? "Double tap to send. Or use the Cancel action."
                    : "Touch and hold to talk to everyone on the line. With VoiceOver, double tap to start and double tap again to send.")
                .accessibilityAddTraits(talking ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction {
                    if holding { send() } else if !router.forceTalking { start() }
                }
                .accessibilityActions {
                    if holding {
                        Button("Cancel") { cancel() }
                    }
                }

            Text(talking ? "Talking\u{2026} let go to send" : talkingFriend.map { "\($0.name) is talking" } ?? "Hold to talk")
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.7)
                .font(.nunito(21, .black, relativeTo: .title3))
                .padding(.top, talking ? 6 : 0)
                .accessibilityHidden(true)
            Text(subtitle)
                .font(.meta)
                .foregroundStyle(Theme.inkSecondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
    }

    /// On the branch, whoever else has the line now: the button and its words say so.
    private var talkingFriend: Person? {
        if flocking, case .listening(let t) = line { return t }
        return nil
    }

    private var subtitle: String {
        switch line {
        case .you: "Slide away to cancel"
        case .listening(let t): flocking ? "Talk when it's free." : Self.listeningHint(t.name)
        case .quiet: "The line is quiet."
        }
    }

    /// While a friend talks. The design said "You're up next", but nothing
    /// queues you: a press is refused while the line is taken, and whoever
    /// presses first once it is free gets it (ChirpCore `FloorMachine`).
    static func listeningHint(_ name: String) -> String { "\(name) has the line. Talk when it's free." }

    /// The one warm line after talking to nobody; nil when someone heard, in the demo, or before any hold.
    static func afterTalkingAlone(spokeToNobody: Bool, hearing: Int, inDemo: Bool) -> String? {
        guard spokeToNobody, hearing == 0, !inDemo else { return nil }
        return "Nobody heard that one yet. Invite a friend and say it again."
    }

    /// Press and hold to talk; let go to send; slide 120 pt away to cancel.
    private var holdGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !cancelled, !router.forceTalking else { return }
                if !holding { start() }
                let t = value.translation
                if (t.width * t.width + t.height * t.height).squareRoot() > 120 { cancel() }
            }
            .onEnded { _ in
                if holding { send() }
                cancelled = false
            }
    }

    private func start() {
        holding = true
        spokeToNobody = false
        holdStart = .now
        // Usually already up since Talk appeared; a no-op then.
        transport.start()
        // Asks for the line; the microphone opens only if it is free.
        voice.press()
    }

    private func send() {
        holding = false
        holdStart = nil
        voice.release()
        if birdhouse.hearing.isEmpty, !mesh.inDemo { withAnimation(.snappy(duration: 0.2)) { spokeToNobody = true } }
    }

    private func cancel() {
        holding = false
        holdStart = nil
        cancelled = true
        // Live voice is already out, so a slide-away ends the turn like a
        // release; what matters is that the microphone closes now.
        voice.release()
    }
}

/// The whole Talk screen's sky, down to the morning color the button sits on.
struct FlockSky: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        LinearGradient(stops: [.init(color: Theme.sceneTop, location: 0), .init(color: Theme.sceneMid, location: 0.42),
                               .init(color: Theme.morning, location: 0.80)], startPoint: .top, endPoint: .bottom)
            .overlay { Canvas { ctx, size in FlockDrawing.air(&ctx, size, dark: scheme == .dark) } }
            .accessibilityHidden(true)
    }
}

/// A 10 pt dot with a 3 pt soft ring (`box-shadow: 0 0 0 3px`).
struct TalkDot: View {
    var fill: Color
    var ring: Color
    var body: some View {
        ZStack {
            Circle().fill(ring).frame(width: 16, height: 16)
            Circle().fill(fill).frame(width: 10, height: 10)
        }
        .frame(width: 10, height: 10)
        .accessibilityHidden(true)
    }
}

/// The header's `M6 9l6 6 6-6` chevron in a 24 box, drawn at 20 pt.
struct TalkChevron: Shape {
    func path(in rect: CGRect) -> Path {
        let k = rect.width / 24
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 6 * k, y: rect.minY + 9 * k))
        p.addLine(to: CGPoint(x: rect.minX + 12 * k, y: rect.minY + 15 * k))
        p.addLine(to: CGPoint(x: rect.minX + 18 * k, y: rect.minY + 9 * k))
        return p
    }
}

/// Demo Mode content for Talk, the same words the design files show.
enum TalkDemo {
    static let listenCaption = "We got a table by the fire. Lodge, second floor, come up when you're done."
    static let listenElapsed = "0:06"
    static let holdCaption = "Be there in five. Save me a seat by the fire."
    static let holdElapsed = "0:03"
    static let holdMeter: [CGFloat] = [8, 16, 20, 12, 18, 10, 14, 8, 16, 10, 6]

    static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return "\(s / 60):" + (s % 60 < 10 ? "0" : "") + "\(s % 60)"
    }
}

/// The birdhouse menu under the birdhouse's name: invite by the share sheet
/// (the link carries the birdhouse's key) and leave; with no birdhouse, start
/// or join one. Nothing to change while the demo runs.
///
/// Its own view, drawn again only when an item changes: Talk redraws with the
/// air, and a redraw while the menu is open put a scrolled menu back at its top,
/// so at the largest text Leave slid away from under the finger.
private struct BirdhouseMenu: View, Equatable {
    struct Items: Equatable {
        var title: String
        var channel: Channel?
        var others: [Channel]
        var rollCall, inDemo, started, big, unlocked, offerBig: Bool
        var captions: CaptionCard
    }

    let items: Items
    @Binding var confirmLeave: Bool
    // Used only inside taps, so nothing in them redraws the menu.
    @Environment(Mesh.self) private var mesh
    @Environment(Router.self) private var router
    @Environment(Birdhouse.self) private var birdhouse
    @Environment(LiveCaptions.self) private var captions

    nonisolated static func == (a: Self, b: Self) -> Bool { a.items == b.items }

    var body: some View {
        Menu {
            list
        } label: {
            HStack(spacing: 6) {
                Text(items.title)
                    .font(.screenTitle)
                    .tracking(-0.3)
                    .multilineTextAlignment(.leading)
                TalkChevron()
                    .stroke(style: StrokeStyle(lineWidth: 2.8 * 20 / 24, lineCap: .round, lineJoin: .round))
                    .frame(width: 20, height: 20)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Theme.ink)
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityHint(items.channel == nil ? "Start or join a birdhouse" : (items.others.isEmpty ? "Invite friends or leave the birdhouse" : "Invite friends, switch birdhouses or leave"))
        .accessibilityIdentifier("talk.birdhouseMenu")
    }

    @ViewBuilder private var list: some View {
        if items.rollCall {
            Button { router.overlay = .rollCall } label: {
                Label("Roll call: everyone OK?", systemImage: "person.3")
            }
        }
        if items.inDemo {
            Text("Pretend birdhouse. Leave the demo to use your own.")
        } else if let channel = items.channel, let link = BirdhouseInvite.link(for: channel) {
            // A full free birdhouse you started: Big Birdhouse is offered first. Joiners
            // and owners always share (ChirpCore `BigBirdhouse.invite`).
            if items.offerBig {
                Button { router.bigBirdhouse = .invite } label: {
                    Label("Invite friends", systemImage: "person.badge.plus")
                }
            } else {
                ShareLink(item: link,
                          subject: Text("Join \(channel.name) on ChirpChirps"),
                          message: Text("Join my birdhouse on ChirpChirps, so we can talk with no signal. Open this link on your iPhone.")) {
                    Label("Invite friends", systemImage: "person.badge.plus")
                }
            }
            if items.started || items.unlocked {
                Button { router.bigBirdhouse = .menu } label: {
                    Label(items.unlocked ? "Big Birdhouse: yours" : "Big Birdhouse", systemImage: "bird")
                }
            }
            keptBirdhouses
            if items.big {
                // Big Birdhouse keeps this one when you start or join another.
                Button { router.birdhouseSetup = .start } label: { Label("Start another birdhouse", systemImage: "plus") }
                    .accessibilityIdentifier("talk.startAnother")
                Button { router.birdhouseSetup = .join } label: { Label("Join another birdhouse", systemImage: "link") }
            }
            Button(role: .destructive) { confirmLeave = true } label: {
                Label("Leave \(channel.name)", systemImage: "rectangle.portrait.and.arrow.right")
            }
        } else {
            keptBirdhouses
            Button { router.birdhouseSetup = .start } label: { Label("Start a birdhouse", systemImage: "plus") }
            Button { router.birdhouseSetup = .join } label: { Label("Join a birdhouse", systemImage: "link") }
        }
        // The caption card is on the branch only once captions are on, so they are
        // turned on here. Last, so Leave and Invite come before it at the largest text.
        if items.captions == .offer {
            Button { captions.send(.tappedCaptions) } label: { Label("Turn on captions", systemImage: "captions.bubble") }
        } else if items.captions == .captioning {
            Button { captions.send(.chose(.off)) } label: { Label("Turn off captions", systemImage: "captions.bubble") }
        }
    }

    /// Big Birdhouse keeps the birdhouses you were in: switch back to one
    /// (ChirpCore `SavedBirdhouses`). Nothing shows without it.
    @ViewBuilder private var keptBirdhouses: some View {
        if !items.others.isEmpty {
            Section("Your other birdhouses") {
                ForEach(items.others, id: \.id) { other in
                    Button {
                        router.switchBirdhouse(to: other.id, mesh: mesh, birdhouse: birdhouse)
                    } label: {
                        Label("Switch to \(other.name)", systemImage: "arrow.left.arrow.right")
                    }
                    .accessibilityIdentifier("talk.switchBirdhouse")
                }
            }
        }
    }
}
