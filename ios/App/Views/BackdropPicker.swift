import SwiftUI

/// Small moving pictures of every background, with messages in its colors.
struct BackdropPicker: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ChatStore.self) private var store

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96, maximum: 150), spacing: 12)], spacing: 16) {
            ForEach(Array(Backdrop.allCases.enumerated()), id: \.element) { index, backdrop in
                BackdropTile(backdrop: backdrop, isSelected: settings.backdrop == backdrop, isMoving: settings.movingBackground, order: index) {
                    guard settings.backdrop != backdrop else { return }
                    withAnimation(.smooth(duration: 0.6)) { settings.backdrop = backdrop }
                    store.play(backdrop.isSnowy ? .bells : .scene)
                }
            }
        }
    }
}

private struct BackdropTile: View {
    var backdrop: Backdrop
    var isSelected: Bool
    var isMoving: Bool
    /// They're drawn one after another, so opening the page stays smooth.
    var order: Int
    var choose: () -> Void
    @State private var isReady = false

    var body: some View {
        let palette = backdrop.palette
        Button(action: choose) {
            VStack(spacing: 8) {
                ZStack {
                    Color.page
                    if isReady { BackdropPreview(backdrop: backdrop, isMoving: isSelected && isMoving).transition(.opacity) }
                    VStack(spacing: 7) {
                        Capsule().fill(palette.bubble).frame(width: 46, height: 15).frame(maxWidth: .infinity, alignment: .trailing)
                        RoundedRectangle(cornerRadius: 8).fill(palette.card ?? Color.card.opacity(0.9)).frame(width: 60, height: 26)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(10)
                }
                .frame(height: 140)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(backdrop.name))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .task {
            try? await Task.sleep(for: .milliseconds(320 + 50 * order))
            withAnimation(.easeOut(duration: 0.3)) { isReady = true }
        }
    }
}
