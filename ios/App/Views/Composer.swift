import PhotosUI
import SwiftUI

/// Everything needed to write a message, on one piece of glass at the bottom.
struct Composer: View {
    @Environment(ChatStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @FocusState private var isFocused: Bool
    @State private var dictation = Dictation()
    /// What was in the box before speaking began.
    @State private var typedBefore = ""
    @State private var photos: [PhotosPickerItem] = []
    @State private var isAdding = false
    /// What to open once the sheet has closed.
    @State private var source: AddSheet.Source?
    @State private var isPickingPhotos = false
    @State private var isPickingFiles = false
    @State private var isUsingCamera = false
    /// The icons beside the text. They grow with it, up to a point.
    @ScaledMetric(relativeTo: .body) private var iconHeight = 19.0
    @ScaledMetric(relativeTo: .body) private var lineHeight = 22.0

    /// As tall as a single line, so the icons are level with it.
    private var rowHeight: CGFloat { max(46, lineHeight + 24) }

    var body: some View {
        VStack(spacing: 8) {
            if let left = store.messagesLeft, left <= 5, store.liveReply == nil {
                Text("Messages left today: \(left)").font(.caption).foregroundStyle(.secondary)
            }
            bar
            if store.current == nil, !isFocused {
                Text("Almail AI can make mistakes. Don't share anything confidential.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .animation(.smooth, value: action)
        .animation(.smooth, value: store.draft.files)
        .animation(.smooth, value: store.draft.editing)
        .animation(.smooth, value: store.thinkLonger)
        .animation(.smooth, value: dictation.state)
        .animation(.smooth, value: isFocused)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: 780)
        .sheet(isPresented: $isAdding, onDismiss: openSource) { AddSheet(source: $source) }
        .photosPicker(isPresented: $isPickingPhotos, selection: $photos, maxSelectionCount: ChatStore.maxFiles, matching: .images)
        .fileImporter(isPresented: $isPickingFiles, allowedContentTypes: FileLoader.types, allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { load(urls.map { url in { try await FileLoader.load(url) } }) }
        }
        .fullScreenCover(isPresented: $isUsingCamera) {
            CameraPicker { image in load([{ try await FileLoader.load(image) }]) }.ignoresSafeArea()
        }
        .onChange(of: photos) {
            guard !photos.isEmpty else { return }
            let picked = photos
            photos = []
            load(picked.map { item in { try await FileLoader.load(item) } })
        }
        .onChange(of: store.focusRequests) { isFocused = true }
        .onChange(of: store.currentID) { dictation.cancel() }
        .onChange(of: dictation.state) { old, new in
            if new == .listening { store.play(.listening) }
            // Sending has a feel of its own.
            if old == .listening, store.liveReply == nil { store.play(.heard) }
        }
    }

    // MARK: Adding

    private func openSource() {
        switch source {
        case .camera: isUsingCamera = true
        case .photos: isPickingPhotos = true
        case .files: isPickingFiles = true
        case nil: break
        }
        source = nil
    }

    /// Loads one after another, and says which ones couldn't be used.
    private func load(_ loaders: [@Sendable () async throws -> LoadedFile]) {
        Task {
            var problems: [String] = []
            for loader in loaders {
                do {
                    store.attach(try await loader())
                } catch {
                    problems.append((error as? FileProblem)?.text ?? String(localized: "That file couldn't be opened."))
                }
            }
            if !problems.isEmpty {
                store.show(problems.joined(separator: "\n"))
                store.play(.error)
            }
        }
    }

    // MARK: Writing

    private var bar: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 6) {
            if store.draft.editing != nil {
                HStack {
                    Label("Edit message", systemImage: "pencil").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel") { store.cancelEditing() }.font(.footnote.weight(.semibold)).foregroundStyle(Color.highlight)
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .transition(.opacity)
            }
            if !store.draft.files.isEmpty {
                AttachmentRow(files: store.draft.files) { store.removeFile($0) }
                    .padding(.horizontal, 8)
                    .padding(.top, 8)
                    .transition(.scale(scale: 0.9, anchor: .bottomLeading).combined(with: .opacity))
            }
            if store.thinkLonger {
                thinkLongerChip.transition(.scale(scale: 0.7, anchor: .leading).combined(with: .opacity))
            }
            HStack(alignment: .bottom, spacing: 0) {
                Button { isAdding = true; store.play(.lift) } label: {
                    // Its middle is the middle of the bar's round end, like the microphone's at the other.
                    PlusIcon().frame(height: min(iconHeight, 28)).foregroundStyle(Color.ink).frame(width: 46, height: rowHeight).contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Add files and tools")
                TextField(text: $store.draft.text, prompt: prompt, axis: .vertical) { Text("Message") }
                    // Small again once it's left alone.
                    .lineLimit(1...(isFocused || dictation.state != .idle ? 7 : 2))
                    .focused($isFocused)
                    .padding(.vertical, 12)
                    .padding(.leading, 3)
                    .accessibilityLabel("Message")
                    .accessibilityIdentifier("message")
                    .submitLabel(.return)
                    // Last, so the ideas don't become part of the field for VoiceOver.
                    .background(alignment: .leading) { if hasIdeas { IdeasView().padding(.leading, 3) } }
                microphone
                if let action { actionButton(action).transition(.scale(scale: 0.3).combined(with: .opacity)) }
            }
        }
        .padding(5)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 28))
        .snow(on: 28, depth: 7, seed: 8)
    }

    /// Ideas take the prompt's place in a chat that hasn't begun.
    private var hasIdeas: Bool {
        store.current == nil && !store.isTemporary && store.draft.text.isEmpty && dictation.state == .idle
    }

    private var prompt: Text {
        (hasIdeas ? Text(verbatim: "") : Text(dictation.state == .listening ? "Listening…" : "Ask anything"))
            .foregroundStyle(Color.ink.opacity(IdeasView.opacity))
    }

    private var thinkLongerChip: some View {
        Button { store.thinkLonger = false; store.play(.off) } label: {
            HStack(spacing: 6) {
                Image(systemName: "brain")
                Text("Think longer")
                Image(systemName: "xmark").font(.caption2.weight(.bold)).opacity(0.7)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.highlight)
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .background(Color.brand.opacity(0.28), in: .capsule)
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle(scale: 0.95))
        .accessibilityLabel("Turn off Think longer")
        .padding(.leading, 6)
    }

    private var microphone: some View {
        Button(action: toggleDictation) {
            MicrophoneIcon()
                .frame(height: min(iconHeight, 28))
                .foregroundStyle(dictation.state == .idle ? Color.ink : .highlight)
                .opacity(dictation.state == .preparing ? 0.5 : 1)
                .frame(width: 46, height: rowHeight)
                .background { if dictation.state == .listening { ListeningRings().transition(.opacity) } }
                .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(dictation.state == .idle ? "Voice typing" : "Stop voice typing")
    }

    private func toggleDictation() {
        store.play(.tap)
        guard dictation.state == .idle else { return dictation.stop() }
        typedBefore = store.draft.text
        dictation.start(in: VoiceLanguage.locale(for: settings.voiceLanguage)) { words in
            let gap = typedBefore.isEmpty || typedBefore.last!.isWhitespace ? "" : " "
            store.draft.text = typedBefore + gap + words
        } onProblem: { problem in
            store.show(problem)
            store.play(.error)
        }
    }

    // MARK: Sending

    private enum Action { case send, stop }

    private var action: Action? {
        store.liveReply != nil ? .stop : store.draft.isEmpty ? nil : .send
    }

    private func actionButton(_ action: Action) -> some View {
        Button {
            if action == .stop {
                store.stop()
            } else {
                dictation.cancel()
                // Makes room for the reply. On an iPad there's plenty.
                if UIDevice.current.userInterfaceIdiom == .phone {
                    isFocused = false
                    // The first message also swaps the screen, and then the line above isn't enough.
                    UIApplication.shared.hideKeyboard()
                }
                withAnimation(.smooth) { store.send() }
            }
        } label: {
            Image(systemName: action == .stop ? "stop.fill" : "arrow.up")
                .font(.system(size: action == .stop ? 15 : 19, weight: .bold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Color.brand, in: .circle)
                .overlay { if action == .stop { SpinningArc().transition(.opacity) } }
                .frame(width: 46, height: rowHeight)
                .contentShape(.circle)
        }
        .buttonStyle(PressableStyle(scale: 0.86))
        .keyboardShortcut(action == .stop ? "." : .return, modifiers: .command)
        .accessibilityLabel(action == .stop ? "Stop reply" : "Send message")
    }
}

/// Faint examples of what to ask, one after another.
private struct IdeasView: View {
    static let opacity = 0.5

    private static let ideas: [LocalizedStringKey] = [
        "Ask anything", "Plan a weekend trip…", "Write a polite email…", "Explain it in simple words…",
        "Summarize a long document…", "Find the bug in my code…", "Give me ideas for dinner…",
    ]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0

    var body: some View {
        ZStack(alignment: .leading) {
            Text(Self.ideas[index]).lineLimit(1).id(index).transition(.blurReplace)
        }
        .foregroundStyle(Color.ink.opacity(Self.opacity))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            // Holding still is what was asked for.
            guard !reduceMotion else { return }
            while true {
                do { try await Task.sleep(for: .seconds(3.5)) } catch { return }
                withAnimation(.smooth(duration: 0.7)) { index = (index + 1) % Self.ideas.count }
            }
        }
    }
}

/// What can be added to a message. A sheet, so there's room for big buttons.
private struct AddSheet: View {
    enum Source { case camera, photos, files }

    @Binding var source: Source?
    @Environment(ChatStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 230

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    if CameraPicker.isAvailable { tile("Camera", symbol: "camera", for: .camera) }
                    tile("Photos", symbol: "photo.on.rectangle", for: .photos)
                    tile("Files", symbol: "folder", for: .files)
                }
                Button {
                    store.thinkLonger.toggle()
                    store.play(store.thinkLonger ? .think : .off)
                    dismiss()
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "brain").font(.title3).foregroundStyle(Color.highlight).frame(width: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Think longer").font(.body.weight(.semibold))
                            Text("Slower, but better at hard questions").font(.subheadline).foregroundStyle(.secondary)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if store.thinkLonger { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Color.highlight) }
                    }
                    .padding(16)
                    .background(.fill.tertiary, in: .rect(cornerRadius: 22))
                    .contentShape(.rect)
                }
                .buttonStyle(PressableStyle(scale: 0.97))
                .accessibilityLabel(store.thinkLonger ? "Turn off Think longer" : "Think longer")
            }
            .padding(.horizontal, 18)
            .padding(.top, 30)
            .padding(.bottom, 14)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }

    private func tile(_ title: LocalizedStringKey, symbol: String, for source: Source) -> some View {
        Button {
            self.source = source
            store.play(.tap)
            dismiss()
        } label: {
            VStack(spacing: 10) {
                Image(systemName: symbol).font(.title2).foregroundStyle(Color.highlight).frame(height: 28)
                Text(title).font(.subheadline.weight(.medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(.fill.tertiary, in: .rect(cornerRadius: 22))
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle(scale: 0.95))
    }
}
