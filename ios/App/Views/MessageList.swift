import SwiftUI

/// The conversation.
///
/// A question just sent goes to the top of the screen, with room below it for its reply.
/// The page then stays still while the reply is written, so it can be read from the start.
/// Going to the end, by hand or with the arrow, follows the newest words instead.
struct MessageList: View {
    var chat: Chat

    @Environment(ChatStore.self) private var store
    /// Whether to stay with the newest words.
    @State private var isFollowing = true
    @State private var isTall = false
    @State private var isNearEnd = true
    /// The height that the bars and keyboard leave free.
    @State private var room: CGFloat = 0
    /// The same without the keyboard, which is on its way out when a question is sent.
    @State private var fullRoom: CGFloat = 0
    /// The question held at the top.
    @State private var pinned: String?
    /// Whether that question is still where it was put. The end of its reply doesn't move it, only the reader does.
    @State private var isHeld = false
    /// Whether the question is on its way to the top.
    @State private var isSettling = false
    @State private var place = Place()
    /// Whether the last question and its reply need more than one screen.
    @State private var isLastLong = false
    /// Goes up each time a finger moves the page.
    @State private var drags = 0
    @State private var barHeight: CGFloat = 0
    @State private var highlighted: String?

    private static let end = "end"
    nonisolated private static let page = "page"

    /// A question and everything that follows it.
    private struct Turn: Identifiable {
        var messages: [Message]
        var id: String { "turn " + (messages.first?.id ?? "") }
    }

    private var turns: [Turn] {
        chat.path.reduce(into: []) { turns, message in
            if message.role == .user || turns.isEmpty {
                turns.append(Turn(messages: [message]))
            } else {
                turns[turns.count - 1].messages.append(message)
            }
        }
    }

    private var liveID: String? { store.live[chat.id]?.messageID }

    /// The question being answered right now. One whose reply only carries on stays where it is.
    private struct Asked: Equatable {
        var turn: String
        var reply: String
    }

    private var asked: Asked? {
        guard let live = store.live[chat.id], !live.carriesOn,
              let turn = turns.last(where: { $0.messages.contains { $0.id == live.messageID } }) else { return nil }
        return Asked(turn: turn.id, reply: live.messageID)
    }

    var body: some View {
        ScrollViewReader { reader in
            conversation(reader)
        }
    }

    private func conversation(_ reader: ScrollViewProxy) -> some View {
        let turns = turns
        let lastMessage = turns.last?.messages.last?.id
        return ScrollView {
            LazyVStack(spacing: 16) {
                ForEach(turns) { turn in
                    let isLast = turn.id == turns.last?.id
                    VStack(alignment: .leading, spacing: 24) {
                        if chat.temporary, turn.id == turns.first?.id { temporaryNote }
                        ForEach(turn.messages) { row($0, isLast: $0.id == lastMessage) }
                    }
                    .padding(.vertical, 12)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        if isLast { isLastLong = height > room }
                    }
                    // Room for the reply, so the question can go to the top. One point is for the end.
                    .frame(minHeight: isLast && turn.id == pinned ? max(0, (isSettling ? max(fullRoom, room) : room) - 1) : nil, alignment: .top)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.page)).minY } action: { place.turns[turn.id] = $0 }
                    .id(turn.id)
                }
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .coordinateSpace(.named(Self.page))
            Color.clear.frame(height: 1).id(Self.end)
        }
        // A chat opens at its end. That lasts until it's scrolled, so a new question has to switch it off.
        .defaultScrollAnchor(pinned == nil ? .bottom : .top, for: .initialOffset)
        // A chat that fits on the screen starts at the top, and has nothing to follow.
        .defaultScrollAnchor(isFollowing && isTall ? .bottom : .top, for: .sizeChanges)
        // Words fade out before they reach the title, so the two never overlap.
        .scrollEdgeEffectHidden(true, for: .top)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { barHeight = $0 }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { old, new in
            Trace.log("room \(old) -> \(new) held \(isHeld) settling \(isSettling)")
            room = new.height
            // Turned on its side, everything is measured anew.
            fullRoom = old.width == new.width ? max(fullRoom, new.height) : new.height
            if isHeld, !isSettling, let pinned { bring(pinned, reader) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            Trace.log("keyboard held \(isHeld) live \(liveID != nil) nearEnd \(isNearEnd)")
            // It would hide the end of the reply.
            if isHeld, liveID == nil, isNearEnd {
                isHeld = false
                follow(true)
            }
        }
        .mask {
            VStack(spacing: 0) {
                LinearGradient(stops: [.init(color: .clear, location: 0.86), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: barHeight + 6)
                Rectangle()
            }
            .ignoresSafeArea()
        }
        .scrollDismissesKeyboard(.interactively)
        .simultaneousGesture(TapGesture().onEnded { UIApplication.shared.hideKeyboard() })
        .modifier(MinimizingToolbar(isOn: !isHeld))
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { place.top = $1 }
        .onScrollGeometryChange(for: Fit.self) { Fit($0) } action: { old, new in
            Trace.log("fit h \(new.height) room \(new.room) nearEnd \(new.isNearEnd) layoutRoom \(room) held \(isHeld) following \(isFollowing) live \(liveID != nil) top \(place.top)")
            if isTall != new.isTall { isTall = new.isTall }
            if isNearEnd != new.isNearEnd { withAnimation(.snappy) { isNearEnd = new.isNearEnd } }
            if isHeld, !isSettling, let pinned, let top = place.turns[pinned], abs(top - place.top) > 2 {
                bring(pinned, reader)
            }
            if new.isNearEnd || !new.isTall {
                // While a reply is written, it takes a finger to start following.
                if liveID == nil, !isHeld { follow(true) }
            } else if old.height == new.height, old.room == new.room {
                follow(false)
            } else if isFollowing {
                reader.scrollTo(Self.end, anchor: .bottom)
            }
        }
        .onScrollPhaseChange { old, new in
            Trace.log("phase \(old) -> \(new)")
            if new == .interacting {
                drags += 1
                isHeld = false
                follow(false)
            } else if new == .idle, old == .interacting || old == .decelerating, isNearEnd, isLastLong || liveID == nil {
                follow(true)
            }
        }
        .overlay(alignment: .bottom) {
            if isTall, !isNearEnd, !isFollowing, !isSettling { latestButton(reader) }
        }
        .onChange(of: asked, initial: true) { _, asked in
            if let asked { pin(asked.turn, reader) }
        }
        .onChange(of: liveID) {
            if liveID == nil, isNearEnd, !isHeld { follow(true) }
        }
        .task(id: store.target) { await showTarget(reader) }
    }

    private var temporaryNote: some View {
        Label("This chat won't be saved. It's gone when you leave it.", systemImage: "eye.slash")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
    }

    private func row(_ message: Message, isLast: Bool) -> some View {
        MessageView(message: message, versions: chat.versions(of: message).map(\.id), live: live(message), isLast: isLast)
            .equatable()
            .background {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.highlight.opacity(highlighted == message.id ? 0.18 : 0))
                    .padding(-8)
            }
            .id(message.id)
    }

    private func latestButton(_ reader: ScrollViewProxy) -> some View {
        Button("Scroll to latest message", systemImage: "arrow.down") {
            store.play(.land)
            isHeld = false
            follow(true)
            withAnimation(.snappy) { reader.scrollTo(Self.end, anchor: .bottom) }
        }
        .labelStyle(.iconOnly)
        .font(.body.weight(.semibold))
        .buttonStyle(.glass)
        .tint(.primary)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        // There's more on its way.
        .overlay { if liveID != nil { SpinningArc().transition(.opacity) } }
        .padding(.bottom, 10)
        .transition(.scale(scale: 0.6).combined(with: .opacity))
    }

    /// Brings a question to the top of the screen, with room below it for its reply.
    private func pin(_ turn: String, _ reader: ScrollViewProxy) {
        pinned = turn
        isHeld = true
        follow(false)
        bring(turn, reader)
    }

    /// Moves a question to the top, and makes sure that it gets there.
    ///
    /// The keyboard is closing at the same time, and a page that changes size can stop a scroll halfway.
    private func bring(_ turn: String, _ reader: ScrollViewProxy) {
        let drags = drags
        isSettling = true
        place.settling?.cancel()
        place.settling = Task {
            var timesRight = 0
            // The first wait lets the room be made.
            for wait in [40] + Array(repeating: 400, count: 11) {
                try? await Task.sleep(for: .milliseconds(wait))
                // Another question has taken over.
                if Task.isCancelled { return }
                guard isHeld, pinned == turn, self.drags == drags, timesRight < 2 else { break }
                Trace.log("bring turn at \(place.turns[turn] ?? -1) top \(place.top) right \(timesRight)")
                if let top = place.turns[turn], abs(top - place.top) < 2 {
                    timesRight += 1
                } else {
                    timesRight = 0
                    withAnimation(.smooth(duration: 0.35)) { reader.scrollTo(turn, anchor: .top) }
                }
            }
            isSettling = false
        }
    }

    private func follow(_ follows: Bool) {
        if isFollowing != follows { withAnimation(.snappy) { isFollowing = follows } }
    }

    private func live(_ message: Message) -> LiveReply? {
        store.live[chat.id].flatMap { $0.messageID == message.id ? $0 : nil }
    }

    private func showTarget(_ reader: ScrollViewProxy) async {
        guard let target = store.target, let turn = turns.first(where: { $0.messages.contains { $0.id == target } }) else { return }
        try? await Task.sleep(for: .milliseconds(150))
        isHeld = false
        follow(false)
        // The message itself can only be found once its turn is on screen.
        reader.scrollTo(turn.id, anchor: .top)
        try? await Task.sleep(for: .milliseconds(60))
        reader.scrollTo(target, anchor: .center)
        withAnimation { highlighted = target }
        store.target = nil
        // Not tied to this task, which ends as soon as the target is cleared.
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation { highlighted = nil }
        }
    }
}

/// Where things are on the page. It changes with every step of a scroll, so it doesn't redraw anything.
@MainActor
private final class Place {
    /// What is at the top of the screen, right below the bar.
    var top: CGFloat = 0
    /// Where each turn starts.
    var turns: [String: CGFloat] = [:]
    var settling: Task<Void, Never>?
}

/// How the conversation fits on the screen.
private struct Fit: Equatable {
    var height: CGFloat
    /// What the bars and keyboard leave free.
    var room: CGFloat
    var isNearEnd: Bool
    var isTall: Bool { height > room + 1 }

    init(_ geometry: ScrollGeometry) {
        height = geometry.contentSize.height
        // The insets have already been taken off.
        room = geometry.containerSize.height
        isNearEnd = geometry.contentOffset.y + geometry.contentInsets.top + room >= height - 60
    }
}

/// On iOS 27 the bar at the top makes room while you read. It stays when the page moves by itself.
private struct MinimizingToolbar: ViewModifier {
    var isOn: Bool

    func body(content: Content) -> some View {
        #if compiler(>=6.4)
        if #available(iOS 27, *) {
            content.toolbarMinimizationBehavior(isOn ? .onScrollDown : .never, for: .navigationBar)
        } else {
            content
        }
        #else
        // Xcode 26 is only used to test on iOS 26.
        content
        #endif
    }
}
