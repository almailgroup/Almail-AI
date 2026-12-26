import SwiftUI

struct MessageView: View, Equatable {
    var message: Message
    var versions: [String]
    var live: LiveReply?
    var isLast: Bool

    @Environment(ChatStore.self) private var store
    @Environment(Speaker.self) private var speaker
    /// Whether all of a long question is showing.
    @State private var isWhole = false
    /// Whether the reply was written while on screen, so its buttons can arrive too.
    @State private var wasLive = false

    /// Only a message that changed is drawn again while a reply streams.
    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.message == b.message && a.versions == b.versions && a.live == b.live && a.isLast == b.isLast
    }

    var body: some View {
        if message.role == .user { question } else { answer }
    }

    // MARK: Yours

    /// Cut short, so there's room for its reply on the same screen.
    private var isLong: Bool { message.text.count > 420 || message.text.count(where: \.isNewline) > 8 }

    private var question: some View {
        let isNew = message.at.timeIntervalSinceNow > -1.5
        return VStack(alignment: .trailing, spacing: 6) {
            if !message.files.isEmpty { AttachmentRow(files: message.files) }
            if !message.text.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(message.text).lineLimit(isLong && !isWhole ? 7 : nil)
                    if isLong {
                        Button(isWhole ? "Show less" : "Show more") {
                            store.play(.tap)
                            withAnimation(.smooth) { isWhole.toggle() }
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 32)
                        .buttonStyle(PressableStyle(scale: 0.97))
                    }
                }
                    .environment(\.layoutDirection, PlainText.isRightToLeft(message.text) ? .rightToLeft : .leftToRight)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .foregroundStyle(.white)
                    .background(Color.bubble, in: .rect(cornerRadius: 22))
                    .snow(on: 22, depth: 9, seed: message.id.unicodeScalars.reduce(0) { $0 + Int($1.value) }, isNew: isNew)
                    .contentShape(.contextMenuPreview, .rect(cornerRadius: 22))
                    .unless("menu") { $0.contextMenu { questionMenu } }
                    .accessibilityActions { questionMenu }
            }
            HStack(spacing: 4) {
                if message.thinkLonger {
                    Label("Think longer", systemImage: "brain").font(.caption).foregroundStyle(.secondary)
                }
                VersionPicker(message: message, versions: versions)
            }
        }
        .padding(.leading, 44)
        .frame(maxWidth: .infinity, alignment: .trailing)
        // Just sent.
        .entrance(when: isNew)
    }

    @ViewBuilder
    private var questionMenu: some View {
        Button("Copy", systemImage: "doc.on.doc") { store.copy(message.text) }
        Button("Edit", systemImage: "pencil") { withAnimation(.smooth) { store.edit(message) } }.disabled(store.liveReply != nil)
    }

    // MARK: Its

    private var answer: some View {
        let typed = live == nil ? message.text.count : store.typed[message.id] ?? 0
        let text = live == nil ? message.text : Typing.visible(message.text, count: typed)
        return VStack(alignment: .leading, spacing: 12) {
            if !text.allSatisfy(\.isWhitespace) {
                MarkdownView(markdown: text, isArriving: live != nil)
                    .modifier(ReplyCard())
                    .environment(\.layoutDirection, PlainText.isRightToLeft(message.text) ? .rightToLeft : .leftToRight)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("answer")
            }
            if let live {
                // It may stop to calculate halfway through as well.
                if text.allSatisfy(\.isWhitespace) || live.state != nil && typed >= message.text.count {
                    WaitingView(live: live, isThinkingLonger: message.thinkLonger).entrance(delay: 0.3)
                }
            } else {
                ending
                if !message.text.isEmpty { actions.entrance(when: wasLive) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: live != nil, initial: true) { if live != nil { wasLive = true } }
    }

    /// Says so when a reply didn't finish.
    @ViewBuilder
    private var ending: some View {
        switch message.status {
        case .done, .streaming: EmptyView()
        case .stopped:
            Label("This reply was stopped.", systemImage: "stop.circle").font(.subheadline).foregroundStyle(.secondary)
        case .interrupted:
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { interruption }
                VStack(alignment: .leading, spacing: 10) { interruption }
            }
        case .failed:
            VStack(alignment: .leading, spacing: 10) {
                Label((message.problem ?? .failed).text, systemImage: "exclamationmark.triangle").font(.subheadline)
                if message.text.isEmpty { RetryButton(message: message) }
            }
        }
    }

    @ViewBuilder
    private var interruption: some View {
        Label("This reply was interrupted.", systemImage: "bolt.horizontal.circle").font(.subheadline).foregroundStyle(.secondary)
        if isLast { Button("Continue") { store.carryOn(message) }.buttonStyle(.glass).tint(.primary) }
    }

    private var actions: some View {
        HStack(spacing: 2) {
            CopyButton(text: message.text)
            let isSpeaking = speaker.speakingID == message.id
            IconButton(isSpeaking ? "Stop reading" : "Read aloud", symbol: isSpeaking ? "stop.circle" : "speaker.wave.2") {
                store.play(isSpeaking ? .off : .on)
                if !speaker.toggle(message) { store.show(String(localized: "This device has no voice for that language.")) }
            }
            IconButton("Try again", symbol: "arrow.clockwise") { store.tryAgain(message) }.disabled(store.liveReply != nil)
            ShareLink(item: message.text) {
                Label("Share", systemImage: "square.and.arrow.up").labelStyle(.iconOnly).frame(width: 40, height: 44).contentShape(.rect)
            }
            VersionPicker(message: message, versions: versions)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .buttonStyle(PressableStyle())
        .padding(.leading, -10)
        .environment(\.layoutDirection, UIApplication.shared.userInterfaceLayoutDirection == .rightToLeft ? .rightToLeft : .leftToRight)
    }
}

/// Puts a reply on a card of its own, for backgrounds that are too busy to write on.
private struct ReplyCard: ViewModifier {
    @Environment(AppSettings.self) private var settings

    func body(content: Content) -> some View {
        if let card = settings.backdrop.palette.card {
            content
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                // Light words, whatever the theme.
                .environment(\.colorScheme, .dark)
                .background(card, in: .rect(cornerRadius: 22))
        } else {
            content
        }
    }
}

/// Counts down if the server said how long to wait.
private struct RetryButton: View {
    var message: Message
    @Environment(ChatStore.self) private var store

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let wait = message.retryAt.map { Int($0.timeIntervalSince(context.date).rounded(.up)) } ?? 0
            Button { store.tryAgain(message) } label: {
                // A wait of hours isn't worth counting.
                if (1...600).contains(wait) {
                    Text("Try again in \(Duration.seconds(wait).formatted(.time(pattern: .minuteSecond)))").monospacedDigit()
                } else {
                    Text("Try again")
                }
            }
            .buttonStyle(.glass).tint(.primary)
            .disabled(wait > 0 || message.problem == .daily && message.retryAt == nil)
        }
    }
}

private struct WaitingView: View {
    var live: LiveReply
    var isThinkingLonger: Bool

    var body: some View {
        TimelineView(.periodic(from: live.since, by: 1)) { context in
            let seconds = Int(context.date.timeIntervalSince(live.since))
            HStack(spacing: 10) {
                Orb(isDeep: isDeep)
                // A quick reply needs no words.
                if isDeep || live.state != nil || seconds >= 2 {
                    ShimmeringText(text: label).font(.body.weight(.medium)).id(label).transition(.blurReplace)
                }
                if seconds >= 5 {
                    Text("\(seconds) s").monospacedDigit().foregroundStyle(.secondary).contentTransition(.numericText(value: Double(seconds))).transition(.opacity)
                }
            }
            .frame(minHeight: 36)
            .animation(.smooth, value: seconds)
            .animation(.smooth, value: live.state)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private var isDeep: Bool { isThinkingLonger || live.state == .calculating || live.state == .searching }

    private var label: String {
        switch live.state {
        case .searching: String(localized: "Searching the web")
        case .calculating: String(localized: "Calculating")
        case .waiting: String(localized: "Waiting for a free moment")
        default: isThinkingLonger ? String(localized: "Thinking longer") : String(localized: "Thinking")
        }
    }
}

/// ‹ 2/3 ›
private struct VersionPicker: View {
    var message: Message
    var versions: [String]
    @Environment(ChatStore.self) private var store

    var body: some View {
        if versions.count > 1, let index = versions.firstIndex(of: message.id) {
            HStack(spacing: 0) {
                IconButton("Previous version", symbol: "chevron.backward") { store.showVersion(of: message, by: -1) }
                    .disabled(index == 0 || store.liveReply != nil)
                Text(verbatim: "\((index + 1).formatted())/\(versions.count.formatted())")
                    .monospacedDigit()
                    .accessibilityLabel("Version \(index + 1) of \(versions.count)")
                IconButton("Next version", symbol: "chevron.forward") { store.showVersion(of: message, by: 1) }
                    .disabled(index == versions.count - 1 || store.liveReply != nil)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .buttonStyle(PressableStyle())
        }
    }
}

struct IconButton: View {
    var title: LocalizedStringKey
    var symbol: String
    var action: () -> Void

    init(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 40, height: 44)
                .contentShape(.rect)
        }
    }
}

/// Shows a tick for a moment.
struct CopyButton: View {
    var text: String
    @Environment(ChatStore.self) private var store
    @State private var copies = 0
    @State private var isDone = false

    var body: some View {
        IconButton(isDone ? "Copied" : "Copy", symbol: isDone ? "checkmark" : "doc.on.doc") {
            store.copy(text)
            copies += 1
        }
        .task(id: copies) {
            guard copies > 0 else { return }
            isDone = true
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { isDone = false }
        }
    }
}
