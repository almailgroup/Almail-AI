import QuickLook
import SwiftUI

/// The files of a message. Tapping one opens it.
struct AttachmentRow: View {
    var files: [Attachment]
    /// Given while the message is being written.
    var onRemove: ((Attachment) -> Void)?

    @Environment(ChatStore.self) private var store
    @State private var preview: URL?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(files) { file in
                    Button { open(file) } label: { AttachmentTile(file: file, isLarge: onRemove == nil && files.count == 1) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Open \(file.name)")
                        .overlay(alignment: .topTrailing) {
                            if let onRemove {
                                Button { onRemove(file) } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, .black.opacity(0.65))
                                        .frame(width: 32, height: 32)
                                        .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove \(file.name)")
                            }
                        }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .defaultScrollAnchor(onRemove == nil ? .trailing : .leading)
        .fixedSize(horizontal: false, vertical: true)
        .quickLookPreview($preview)
    }

    private func open(_ file: Attachment) {
        guard let data = store.data(of: file) else { return }
        let folder = URL.temporaryDirectory.appending(path: "Preview")
        // Office files are kept as text, so that's how they open.
        let name = file.kind == .text ? (file.name as NSString).deletingPathExtension + ".txt" : file.name
        let url = folder.appending(path: name.replacing("/", with: "-"))
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if (try? data.write(to: url)) != nil { preview = url }
    }
}

private struct AttachmentTile: View {
    var file: Attachment
    var isLarge: Bool

    @Environment(ChatStore.self) private var store
    @State private var picture: UIImage?

    var body: some View {
        if file.kind == .image {
            let side: CGFloat = isLarge ? 220 : 68
            ZStack {
                Rectangle().fill(.fill.tertiary)
                if let picture { Image(uiImage: picture).resizable().scaledToFill() }
            }
            .frame(width: side, height: side)
            .clipShape(.rect(cornerRadius: isLarge ? 20 : 14))
            .task {
                guard let data = store.data(of: file) else { return }
                picture = await UIImage(data: data)?.byPreparingThumbnail(ofSize: CGSize(width: side * 3, height: side * 3))
            }
        } else {
            HStack(spacing: 10) {
                Image(systemName: file.kind == .pdf ? "doc.richtext" : "doc.text").font(.title3)
                Text(file.name).font(.footnote).lineLimit(2).truncationMode(.middle).multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: 200, minHeight: 68, alignment: .leading)
            .background(.fill.tertiary, in: .rect(cornerRadius: 14))
        }
    }
}
