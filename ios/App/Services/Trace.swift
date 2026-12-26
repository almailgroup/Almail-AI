import Foundation

/// Temporary: writes down what happens on the page, to find out why a question doesn't stay at the top.
enum Trace {
    private static let name = UserDefaults.standard.string(forKey: "trace")
    private static let start = Date()

    static func log(_ text: @autoclosure () -> String) {
        guard let name else { return }
        let line = String(format: "%.2f ", Date().timeIntervalSince(start)) + text() + "\n"
        let path = "/tmp/almail-\(name).txt"
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        guard let file = FileHandle(forWritingAtPath: path) else { return }
        file.seekToEndOfFile()
        file.write(Data(line.utf8))
        try? file.close()
    }
}
