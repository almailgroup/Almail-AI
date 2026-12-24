import PhotosUI
import SwiftUI

/// The message box and its buttons, floating on glass at the bottom.
struct Composer: View {
    @Environment(ChatStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isFocused: Bool
    @Namespace private var glass
    @State private var dictation = Dictation()
    /// What was in the box before speaking began.
    @State private var typedBefore = ""
    @State private var photos: [PhotosPickerItem] = []
    @State private var isPickingPhotos = false
    @State private var isPickingFiles = false
    @State private var isUsingCamera = false

    var body: some View {
        VStack(spacing: 8) {
            if let left = store.messagesLeft, left <= 5, store.liveReply == nil {
                Text("Messages left today: \(left)").font(.caption).foregroundStyle(.secondary)
            }
            HStack(alignment: .bottom, spacing: 8) {
                // On its own, because iOS 27 ignores taps in a menu that opens from a shared piece of glass.
                addMenu
                GlassEffectContainer(spacing: 10) {
                    HStack(alignment: .bottom, spacing: 8) {
                        field
                        if let action {
                            actionButton(action)
                        }
                    }
                }
            }
            if store.current == nil, !isFocused {
                Text("Almail AI can make mistakes. Don't share anything confidential.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .animation(.snappy(duration: 0.3), value: action)
        .animation(.snappy(duration: 0.3), value: store.draft.files)
        .animation(.snappy(duration: 0.3), value: store.draft.editing)
        .animation(.snappy(duration: 0.3), value: store.thinkLonger)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: 780)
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
    }

    // MARK: Adding

    private var addMenu: some View {
        Menu {
            Section {
                Button("Photos", systemImage: "photo.on.rectangle") { isPickingPhotos = true }
                if CameraPicker.isAvailable {
                    Button("Camera", systemImage: "camera") { isUsingCamera = true }
                }
                Button("Files", systemImage: "folder") { isPickingFiles = true }
            }
            Section {
                Button(store.thinkLonger ? "Turn off Think longer" : "Think longer", systemImage: "brain") {
                    store.thinkLonger.toggle()
                    store.play(.toggle)
                }
            }
        } label: {
            Image(systemName: "plus")
                .font(.title3.weight(.medium))
                .frame(width: 18, height: 18)
        }
        .menuOrder(.fixed)
        .tint(.primary)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .accessibilityLabel("Add files and tools")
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

    private var field: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 8) {
            if store.draft.editing != nil {
                HStack {
                    Label("Edit message", systemImage: "pencil").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel") { store.cancelEditing() }.font(.footnote.weight(.semibold))
                }
                .padding(.top, 12)
            }
            if !store.draft.files.isEmpty {
                AttachmentRow(files: store.draft.files) { store.removeFile($0) }.padding(.top, 12)
            }
            HStack(alignment: .bottom, spacing: 4) {
                TextField(dictation.state == .listening ? "Listening…" : "Ask anything", text: $store.draft.text, axis: .vertical)
                    .lineLimit(1...7)
                    .focused($isFocused)
                    .padding(.vertical, 13)
                    .accessibilityLabel("Message")
                    .accessibilityIdentifier("message")
                    .submitLabel(.return)
                microphone
            }
            if store.thinkLonger {
                Button { store.thinkLonger = false; store.play(.toggle) } label: {
                    Label("Think longer", systemImage: "brain")
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.highlight.opacity(0.18), in: .capsule)
                        .foregroundStyle(Color.highlight)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Turn off Think longer")
                .padding(.bottom, 10)
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 6)
        .frame(minHeight: 48)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .glassEffectID("field", in: glass)
    }

    private var microphone: some View {
        Button(action: toggleDictation) {
            Image(systemName: dictation.state == .idle ? "microphone" : "microphone.fill")
                .symbolEffect(.variableColor.iterative, isActive: dictation.state == .listening)
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(dictation.state == .idle ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.highlight))
                .frame(width: 40, height: 48)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dictation.state == .idle ? "Voice typing" : "Stop voice typing")
    }

    private func toggleDictation() {
        store.play(.toggle)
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
                withAnimation(.snappy) { store.send() }
                // Makes room for the reply. On an iPad there's plenty.
                if UIDevice.current.userInterfaceIdiom == .phone { isFocused = false }
            }
        } label: {
            Image(systemName: action == .stop ? "stop.fill" : "arrow.up")
                .font(.title3.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(colorScheme == .dark ? .black : .white)
                .frame(width: 48, height: 48)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(.primary).interactive(), in: .circle)
        .glassEffectID("action", in: glass)
        .keyboardShortcut(action == .stop ? "." : .return, modifiers: .command)
        .accessibilityLabel(action == .stop ? "Stop reply" : "Send message")
    }
}
