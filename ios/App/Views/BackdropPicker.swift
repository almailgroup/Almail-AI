import SwiftUI

/// Small pictures of every theme. Tapping one shows it on the whole screen first.
struct BackdropPicker: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ChatStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @State private var previewed: Backdrop?

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96, maximum: 150), spacing: 12)], spacing: 16) {
            ForEach(Array(Backdrop.allCases.enumerated()), id: \.element) { index, backdrop in
                BackdropTile(backdrop: backdrop, isSelected: settings.backdrop == backdrop, isMoving: settings.movingBackground && previewed == nil, order: index) {
                    previewed = backdrop
                    store.play(.lift)
                }
            }
        }
        .fullScreenCover(item: $previewed) { ThemePreview(first: $0, tint: settings.tint, isDark: colorScheme == .dark) }
    }
}

private struct BackdropTile: View {
    var backdrop: Backdrop
    var isSelected: Bool
    var isMoving: Bool
    /// They're drawn one after another, so opening the page stays smooth.
    var order: Int
    var open: () -> Void
    @Environment(AppSettings.self) private var settings
    @State private var isReady = false

    var body: some View {
        let palette = backdrop.palette(tint: settings.tint)
        Button(action: open) {
            VStack(spacing: 8) {
                ZStack {
                    Color.page
                    if isReady { BackdropPreview(backdrop: backdrop, isMoving: isSelected && isMoving).transition(.opacity) }
                    VStack(spacing: 7) {
                        Capsule().fill(palette.bubble).frame(width: 46, height: 15).frame(maxWidth: .infinity, alignment: .trailing)
                        RoundedRectangle(cornerRadius: 8).fill(palette.card ?? Color.card.opacity(0.9)).frame(width: 60, height: 26)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                }
                .frame(height: 172)
                .clipShape(.rect(cornerRadius: 20))
                .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(Color.primary.opacity(0.14), lineWidth: 1) }
                .overlay {
                    if isSelected { RoundedRectangle(cornerRadius: 24).strokeBorder(palette.highlight, lineWidth: 2.5).padding(-4).transition(.scale(scale: 1.06).combined(with: .opacity)) }
                }
                HStack(spacing: 4) {
                    if isSelected { Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(palette.highlight).transition(.scale) }
                    Text(backdrop.name).font(.footnote.weight(isSelected ? .semibold : .medium)).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle(scale: 0.95))
        .accessibilityLabel(Text(backdrop.name))
        .accessibilityHint("Preview")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .task {
            try? await Task.sleep(for: .milliseconds(320 + 50 * order))
            withAnimation(.easeOut(duration: 0.3)) { isReady = true }
        }
    }
}

/// A theme on the whole screen, with something to read in its colors. Swiping shows the next one.
/// Nothing changes until it's chosen.
private struct ThemePreview: View {
    private enum Sample { case home, chat }

    @Environment(AppSettings.self) private var settings
    @Environment(ChatStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var shown: Backdrop?
    @State private var scene = Sample.home
    /// The color to try on Aurora.
    @State private var tint: Tint
    @State private var isDark: Bool

    init(first: Backdrop, tint: Tint, isDark: Bool) {
        _shown = State(initialValue: first)
        _tint = State(initialValue: tint)
        _isDark = State(initialValue: isDark)
    }

    private var backdrop: Backdrop { shown ?? settings.backdrop }
    private var palette: Palette { backdrop.palette(tint: tint) }

    var body: some View {
        ZStack {
            pages
            VStack(spacing: 14) {
                header
                Picker("Preview", selection: $scene) {
                    Text("Home").tag(Sample.home)
                    Text("Chat").tag(Sample.chat)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 260)
                sample
                    .frame(maxWidth: 560, maxHeight: .infinity)
                    // Swipes go through to the pages.
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                footer
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(Color.page)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .preferredColorScheme(isDark ? .dark : .light)
        .onChange(of: shown) { store.play(.tap) }
        .onChange(of: scene) { store.play(.tap) }
    }

    private var pages: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Backdrop.allCases) { page in
                    BackdropPreview(
                        backdrop: page, isMoving: settings.movingBackground && page == backdrop,
                        mood: scene == .home ? .home : .reading, isMiniature: false, tint: tint)
                        .containerRelativeFrame([.horizontal, .vertical])
                        .clipped()
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $shown)
        .scrollIndicators(.hidden)
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack {
            RoundButton("Close preview", symbol: "xmark") { dismiss() }
            Spacer(minLength: 8)
            Text(backdrop.name)
                .font(.headline)
                .lineLimit(1)
                .padding(.horizontal, 18)
                .frame(height: 46)
                .glassEffect(.regular, in: .capsule)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            RoundButton(isDark ? "Show in light mode" : "Show in dark mode", symbol: isDark ? "sun.max" : "moon") {
                store.play(.tap)
                isDark.toggle()
            }
        }
    }

    private var sample: some View {
        ZStack {
            VStack(spacing: 0) {
                Group {
                    switch scene {
                    case .home:
                        VStack(spacing: 16) {
                            LogoMark.adaptive.frame(width: 104)
                            Text("How can I help?").font(.title2.weight(.bold))
                        }
                    case .chat: conversation
                    }
                }
                .transition(.opacity)
                .frame(maxHeight: .infinity, alignment: scene == .home ? .center : .top)
                bar
            }
            // One theme's colors fade into the next one's.
            .id(backdrop)
            .transition(.opacity)
        }
        .animation(.smooth(duration: 0.35), value: backdrop)
        .animation(.smooth(duration: 0.3), value: scene)
    }

    private var conversation: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("What can I cook with eggs and tomatoes?")
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .foregroundStyle(.white)
                .background(palette.bubble, in: .rect(cornerRadius: 22))
                .snow(on: 22, depth: 9, seed: 5, in: backdrop)
                .padding(.leading, 44)
                .frame(maxWidth: .infinity, alignment: .trailing)
            let reply = Text("**Shakshuka** is a good choice. Simmer the tomatoes, crack in the eggs, then cover for five minutes.").lineSpacing(3)
            if let card = palette.card {
                reply
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .foregroundStyle(.white)
                    .background(card, in: .rect(cornerRadius: 22))
            } else {
                reply
            }
        }
        .padding(.top, 14)
    }

    /// Looks like the place to write, without being one.
    private var bar: some View {
        HStack(spacing: 0) {
            PlusIcon().frame(height: 21).frame(width: 46, height: 46)
            Text("Ask anything").opacity(0.6).padding(.leading, 3)
            Spacer(minLength: 0)
            MicrophoneIcon().frame(height: 21).frame(width: 46, height: 46)
        }
        .foregroundStyle(Color.ink)
        .padding(5)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
        .snow(on: 28, depth: 7, seed: 8, in: backdrop)
    }

    private var footer: some View {
        let isInUse = backdrop == settings.backdrop && (backdrop != .aurora || tint == settings.tint)
        return VStack(spacing: 12) {
            if backdrop == .aurora {
                TintPicker(tint: $tint)
                    .padding(.vertical, 9)
                    .glassEffect(.regular, in: .capsule)
                    .transition(.opacity.combined(with: .offset(y: 10)))
            }
            HStack(spacing: 7) {
                ForEach(Backdrop.allCases) { page in
                    Capsule().fill(Color.ink.opacity(page == backdrop ? 0.9 : 0.3)).frame(width: page == backdrop ? 18 : 6, height: 6)
                }
            }
            .animation(.smooth(duration: 0.3), value: backdrop)
            .accessibilityHidden(true)
            Button(action: use) {
                Text(isInUse ? "In use" : "Use this theme").font(.headline).frame(maxWidth: .infinity, minHeight: 38)
            }
            .buttonStyle(.glassProminent)
            .tint(palette.brand)
            .disabled(isInUse)
            .frame(maxWidth: 420)
        }
        .animation(.smooth(duration: 0.3), value: backdrop)
    }

    private func use() {
        let chosen = backdrop
        withAnimation(.smooth(duration: 0.6)) {
            if chosen == .aurora { settings.tint = tint }
            settings.backdrop = chosen
        }
        store.play(chosen.isSnowy ? .bells : .scene)
        dismiss()
    }
}

/// Colors for Aurora, and a way to pick any other.
struct TintPicker: View {
    @Binding var tint: Tint
    @Environment(ChatStore.self) private var store
    @Environment(\.self) private var environment

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Tint.choices) { choice in
                let isSelected = choice.tint == tint
                Button {
                    guard !isSelected else { return }
                    tint = choice.tint
                    store.play(.tap)
                } label: {
                    Circle()
                        .fill(choice.tint.color)
                        .overlay { Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1) }
                        .frame(width: 26, height: 26)
                        .padding(4)
                        .overlay { if isSelected { Circle().strokeBorder(Color.ink, lineWidth: 2).transition(.scale(scale: 1.2).combined(with: .opacity)) } }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(Text(choice.name))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            ColorPicker("Any color", selection: custom, supportsOpacity: false)
                .labelsHidden()
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(.horizontal, 8)
        .animation(.quick, value: tint)
    }

    private var custom: Binding<Color> {
        Binding { tint.color } set: { tint = Tint($0, in: environment) }
    }
}
