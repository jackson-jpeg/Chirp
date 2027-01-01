import ChirpCore
import SwiftUI

/// Make your bird (`v2/design/MakeBird`): your bird on the wire in the colors
/// you pick, your name, your feathers and your chirp, then onto the line.
struct MakeBirdView: View {
    /// Opened again from Talk's "You and settings" (a sheet): "Done" instead
    /// of "Hop on the line".
    var editing = false
    @Environment(Birdhouse.self) private var birdhouse
    @Environment(Router.self) private var router
    @Environment(Store.self) private var store
    @Environment(Mesh.self) private var mesh
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    /// Its own sheet: Make your bird may itself be a sheet (editing), and one
    /// view cannot present two.
    @State private var bigBirdhouseSheet: BigBirdhouseReason?

    private static let chirps = ChirpSound.names
    private static let maxNameLength = 24

    private var trimmedName: String { birdhouse.you.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canHop: Bool { !trimmedName.isEmpty }

    var body: some View {
        @Bindable var editable = birdhouse
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.horizontal, 20)
                    .padding(.top, 9)   // 56 from the top of the screen, under a 47 pt status bar

                // While the keyboard is up the picture steps aside, so the name and
                // every colour sit above the keyboard (the lead, 2026-12-24: the
                // keyboard hid the colours and Hop on the line rode on it).
                if !nameFocused {
                    SceneCard(cornerRadius: 26) { scene }
                        .padding(.horizontal, 16)
                        .padding(.top, 14)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                Card(padding: EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)) {
                    VStack(alignment: .leading, spacing: 14) {
                        nameField(text: $editable.you.name)
                        feathers
                        chirpPicker
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)

                if editing, !mesh.inDemo, let back = mesh.saved.wayBack { wayBack(to: back.name) }
            }
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(editing ? "Done" : "Hop on the line", action: hop)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canHop)
                .opacity(canHop ? 1 : 0.4)
                .accessibilityHint(canHop ? Text("") : Text("Type a name first"))
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 6)  // 40 from the screen edge with the 34 pt home indicator
                .background(Theme.morning.ignoresSafeArea())
        }
        // Hop on the line stays at the bottom of the screen and never rides on
        // the keyboard; Done on the keyboard brings it back in view.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .animation(.snappy(duration: 0.25), value: nameFocused)
        .screenBackground()
        .sheet(item: $bigBirdhouseSheet) { reason in
            BigBirdhouseView(reason: reason).presentationDetents([.medium, .large])
        }
        .onAppear { if !editing { birdhouse.forgetDemoName() } }
        .onChange(of: birdhouse.you.name) { _, new in
            if new.count > Self.maxNameLength { birdhouse.you.name = String(new.prefix(Self.maxNameLength)) }
        }
    }

    // MARK: - Parts

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Eyebrow(text: eyebrow)
            Text("Make your bird")
                .font(.pageTitle)
                .tracking(-0.32)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var eyebrow: String {
        if editing || birdhouse.birdhouseName.isEmpty { return "Your bird" }
        return router.startedBirdhouse ? "Starting \(birdhouse.birdhouseName)" : "Joining \(birdhouse.birdhouseName)"
    }

    private var scene: some View {
        WireScene(designSize: CGSize(width: 358, height: 200),
                  wire: (start: CGPoint(x: -4, y: 168), control: CGPoint(x: 179, y: 192), end: CGPoint(x: 362, y: 164)),
                  wireWidth: 4,
                  glow: (center: CGPoint(x: 179, y: 70), radius: 140),
                  birds: [SceneBird(palette: birdhouse.you.palette, center: CGPoint(x: 172, y: 126), scale: 0.42)])
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Your bird: \(birdhouse.you.palette.name.lowercased())")
            .accessibilityAddTraits(.isImage)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.nunito(14, .black, relativeTo: .subheadline))
            .foregroundStyle(Theme.inkSecondary)
    }

    /// The birdhouse this phone held before you joined this one from Welcome: one tap, no new invite.
    private func wayBack(to name: String) -> some View {
        Button {
            router.goBackToBirdhouse(mesh: mesh, birdhouse: birdhouse)
            dismiss()
        } label: {
            Text("Go back to \(name)")
                .font(.bodyHeavy)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings.goBack")
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    private func nameField(text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel("Name")
                .accessibilityHidden(true)
            TextField("Name", text: text, prompt: Text("Your name").foregroundStyle(Theme.inkSecondary))
                .font(.bodyHeavy)
                .foregroundStyle(Theme.ink)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .textContentType(.givenName)
                .submitLabel(.done)
                .focused($nameFocused)
                .onSubmit { nameFocused = false }
                .accessibilityIdentifier("makeBird.name")
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(minHeight: 46)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(nameFocused ? Theme.solid : Theme.hairline, lineWidth: 2))
        }
    }

    private var feathers: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Feathers")
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 10) {
                ForEach(BirdPalette.all, id: \.name) { palette in
                    swatch(palette)
                }
            }
        }
    }

    private func swatch(_ palette: BirdPalette) -> some View {
        let selected = birdhouse.you.palette == palette
        // Big Birdhouse colors show with a lock and open its sheet (ChirpCore `BigBirdhouse`).
        let locked = !store.unlocked && !BigBirdhouse.paletteIsFree(palette.index)
        return Button {
            if locked { bigBirdhouseSheet = .bird; return }
            withAnimation(.snappy(duration: 0.2)) { birdhouse.you.palette = palette }
        } label: {
            Circle()
                .fill(palette.swatch)
                .frame(width: 36, height: 36)
                // box-shadow: 0 0 0 3px #FFFFFF, 0 0 0 5px #14233F
                .background {
                    ZStack {
                        Circle().fill(Theme.solid).padding(-5)
                        Circle().fill(Theme.card).padding(-3)
                    }
                    .opacity(selected ? 1 : 0)
                }
                .overlay {
                    if locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 13, weight: .black))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.35), radius: 1)
                    }
                }
                .contentShape(Circle().inset(by: -5))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("makeBird.swatch")
        .accessibilityLabel(locked ? "\(palette.name), comes with Big Birdhouse" : palette.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var chirpPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(Text("Your chirp").font(.nunito(14, .black, relativeTo: .subheadline)))\(Text(" · plays when you start talking").font(.nunito(14, .bold, relativeTo: .subheadline)))")
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { chirpPills }
                VStack(spacing: 8) { chirpPills }
            }
        }
    }

    @ViewBuilder private var chirpPills: some View {
        ForEach(Self.chirps.indices, id: \.self) { i in
            let locked = !store.unlocked && !BigBirdhouse.chirpIsFree(i)
            ChoicePill(title: Self.chirps[i], systemImage: locked ? "lock.fill" : "play.fill", selected: birdhouse.you.chirp == i) {
                // A locked chirp still plays, so you hear what Big Birdhouse adds.
                ChirpPlayer.play(i)
                if locked { bigBirdhouseSheet = .bird; return }
                birdhouse.you.chirp = i
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityHint(locked ? "Plays this chirp. It comes with Big Birdhouse" : "Plays this chirp")
        }
    }

    // MARK: - Actions

    private func hop() {
        guard canHop else { return }
        birdhouse.you.name = trimmedName
        if editing { dismiss(); return }
        UserDefaults.standard.set(true, forKey: "onboarded")
        router.onboarded = true
    }
}
