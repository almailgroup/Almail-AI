#if DEBUG
import SwiftUI

/// Temporary: leaves parts out, to find what makes scrolling slow.
enum Without {
    static let parts = Set((UserDefaults.standard.string(forKey: "without") ?? "").split(separator: ",").map(String.init))
    static func has(_ part: String) -> Bool { parts.contains(part) }
}

extension View {
    @ViewBuilder
    func unless<Changed: View>(_ part: String, _ change: (Self) -> Changed) -> some View {
        if Without.has(part) { self } else { change(self) }
    }
}

/// Temporary: measures how smoothly pages scroll.
@MainActor
final class ScrollTrace: NSObject {
    private static var shared: ScrollTrace?

    static func start() {
        guard UserDefaults.standard.bool(forKey: "scrollTrace"), shared == nil else { return }
        shared = ScrollTrace()
        log("without \(Without.parts.sorted())\n")
    }

    private var views: [UIScrollView] = []
    private var refreshed: CFTimeInterval = 0
    private var last: CFTimeInterval = 0
    private var woke: CFTimeInterval = 0
    private var moving: (name: String, y: CGFloat, height: CGFloat, delta: CGFloat)?
    private var name = ""
    private var ticks = 0, late = 0, turns = 0, over8 = 0, over16 = 0, over33 = 0, resizes = 0, back = 0
    private var busy = 0.0, worst = 0.0, gap = 0.0, moved = 0.0, began = 0.0

    override private init() {
        super.init()
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue, true, 1_000_000_000) { _, activity in
            MainActor.assumeIsolated { self.turn(activity) }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    private func turn(_ activity: CFRunLoopActivity) {
        let now = CACurrentMediaTime()
        if activity == .afterWaiting { woke = now; return }
        if woke > 0, moving == nil, now - woke > 0.12 { Self.log(String(format: "at rest, busy for %.0fms\n", (now - woke) * 1000)) }
        guard woke > 0, moving != nil else { return }
        let took = (now - woke) * 1000
        turns += 1
        busy += took
        worst = max(worst, took)
        if took > 8 { over8 += 1 }
        if took > 16 { over16 += 1 }
        if took > 33 { over33 += 1 }
    }

    @objc private func tick(_ link: CADisplayLink) {
        let passed = last == 0 ? 0 : (link.timestamp - last) * 1000
        last = link.timestamp
        if link.timestamp - refreshed > 0.5, moving == nil { find(); refreshed = link.timestamp }
        guard let view = views.first(where: { $0.isTracking || $0.isDragging || $0.isDecelerating }) else {
            if moving != nil { report() }
            return
        }
        let y = view.contentOffset.y, height = view.contentSize.height
        guard let before = moving else {
            name = "\(Int(view.bounds.width))x\(Int(height))"
            began = link.timestamp
            moving = (name, y, height, 0)
            return
        }
        ticks += 1
        gap = max(gap, passed)
        if passed > link.duration * 1000 * 1.6 { late += 1 }
        if abs(height - before.height) > 0.5 { resizes += 1 }
        let delta = y - before.y
        if delta * before.delta < 0, abs(delta) > 2 { back += 1 }
        moved += abs(delta)
        moving = (name, y, height, delta == 0 ? before.delta : delta)
    }

    private func find() {
        var found: [UIScrollView] = []
        func look(_ view: UIView) {
            if let scroll = view as? UIScrollView, scroll.bounds.height > 300 { found.append(scroll) }
            view.subviews.forEach(look)
        }
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).forEach(look)
        views = found
    }

    private func report() {
        let line = String(
            format: "%@ moved=%.0f in %.1fs frames=%d late=%d worstGap=%.0fms | main: mean=%.1fms worst=%.0fms over8=%d over16=%d over33=%d of %d | resized=%d turnedBack=%d\n",
            name, moved, last - began, ticks, late, gap, busy / Double(max(turns, 1)), worst, over8, over16, over33, turns, resizes, back)
        Self.log(line)
        moving = nil
        (ticks, late, turns, over8, over16, over33, resizes, back) = (0, 0, 0, 0, 0, 0, 0, 0)
        (busy, worst, gap, moved) = (0, 0, 0, 0)
    }

    static func log(_ line: String) {
        let path = "/tmp/almail-scroll.txt"
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        guard let file = FileHandle(forWritingAtPath: path) else { return }
        file.seekToEndOfFile()
        file.write(Data(line.utf8))
        try? file.close()
    }
}
#endif
