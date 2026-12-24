import ImageIO
import PDFKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct LoadedFile: Sendable {
    var attachment: Attachment
    var data: Data
}

enum FileProblem: Error, Equatable {
    case tooBig(String), badImage(String), unsupported(String), locked(String), damaged(String), empty(String), tooLong(String)

    var text: String {
        switch self {
        case .tooBig(let name): String(localized: "\(name) is too big. The limit is 8 MB.")
        case .badImage(let name): String(localized: "\(name) couldn't be opened. Try a JPG or PNG.")
        case .unsupported(let name): String(localized: "\(name) can't be attached. Use an image, PDF, Word, Excel, PowerPoint or text file.")
        case .locked(let name): String(localized: "\(name) has a password or is in an old format. Remove the password, or save it in a newer format.")
        case .damaged(let name): String(localized: "\(name) couldn't be read. It may be damaged.")
        case .empty(let name): String(localized: "\(name) has no text to read.")
        case .tooLong(let name): String(localized: "\(name) has too much text. Attach a smaller part of it.")
        }
    }
}

/// Gets files ready to send: photos are made smaller, and Office files become text.
enum FileLoader {
    static let maxText = 400_000
    static let office = ["docx", "xlsx", "pptx"]
    static let types: [UTType] = [.image, .pdf, .text, .sourceCode, .json, .xml, .yaml] + office.compactMap { UTType(filenameExtension: $0) }

    static func load(_ item: PhotosPickerItem) async throws -> LoadedFile {
        let name = String(localized: "Photo") + ".jpg"
        guard let data = try await item.loadTransferable(type: Data.self) else { throw FileProblem.badImage(name) }
        return try picture(data, name: name)
    }

    static func load(_ photo: UIImage) async throws -> LoadedFile {
        let name = String(localized: "Photo") + ".jpg"
        guard let data = photo.jpegData(compressionQuality: 0.95) else { throw FileProblem.badImage(name) }
        return try picture(data, name: name)
    }

    /// A file from the Files app, which has to be asked for each time.
    static func load(_ url: URL) async throws -> LoadedFile {
        let isGuarded = url.startAccessingSecurityScopedResource()
        defer { if isGuarded { url.stopAccessingSecurityScopedResource() } }
        let name = url.lastPathComponent
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        // Photos shrink, so they may start out larger.
        guard size <= 60_000_000 else { throw FileProblem.tooBig(name) }
        return try load(Data(contentsOf: url), name: name)
    }

    static func load(_ data: Data, name: String) throws -> LoadedFile {
        let ending = (name as NSString).pathExtension.lowercased()
        let type = UTType(filenameExtension: ending)
        if type?.conforms(to: .image) == true, ending != "svg" { return try picture(data, name: name) }
        guard data.count <= ChatStore.maxBytes else { throw FileProblem.tooBig(name) }

        if type?.conforms(to: .pdf) == true {
            guard let document = PDFDocument(data: data), document.pageCount > 0 else { throw FileProblem.damaged(name) }
            guard !document.isLocked else { throw FileProblem.locked(name) }
            return LoadedFile(attachment: Attachment(name: name, kind: .pdf, type: "application/pdf", size: data.count), data: data)
        }
        if office.contains(ending) {
            // A password turns the file into another kind altogether.
            guard data.starts(with: Array("PK".utf8)) else { throw FileProblem.locked(name) }
            guard let words = try? OfficeText.read(data) else { throw FileProblem.damaged(name) }
            return try text(words, name: name)
        }
        guard !["doc", "xls", "ppt"].contains(ending) else { throw FileProblem.locked(name) }
        guard !data.prefix(8000).contains(0) || data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) else { throw FileProblem.unsupported(name) }
        guard let words = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) ?? String(data: data, encoding: .windowsCP1252) else {
            throw FileProblem.unsupported(name)
        }
        return try text(words, name: name)
    }

    private static func text(_ words: String, name: String) throws -> LoadedFile {
        guard words.contains(where: { !$0.isWhitespace }) else { throw FileProblem.empty(name) }
        guard words.count <= maxText else { throw FileProblem.tooLong(name) }
        let data = Data(words.utf8)
        return LoadedFile(attachment: Attachment(name: name, kind: .text, type: "text/plain", size: data.count), data: data)
    }

    /// At most 1600 pixels a side, as JPEG, the right way up, and without its location.
    private static func picture(_ data: Data, name: String) throws -> LoadedFile {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600,
        ] as CFDictionary
        let result = NSMutableData()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
              let output = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil) else { throw FileProblem.badImage(name) }
        CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        guard CGImageDestinationFinalize(output) else { throw FileProblem.badImage(name) }
        let jpeg = result as Data
        let newName = (name as NSString).deletingPathExtension + ".jpg"
        return LoadedFile(attachment: Attachment(name: newName, kind: .image, type: "image/jpeg", size: jpeg.count), data: jpeg)
    }
}
