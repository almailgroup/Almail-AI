import ImageIO
import MetalKit
import SwiftUI

/// The chosen background, drawn by the graphics chip.
///
/// Moves by itself. Reduce Motion slows it down, Low Power Mode draws it less often,
/// and the switch in Settings holds it still. Reduce Transparency leaves it out.
struct BackdropView: View {
    var mood: Backdrop.Mood

    @Environment(AppSettings.self) private var settings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        ZStack {
            Color.page
            if !reduceTransparency, settings.backdrop != .plain {
                SceneCanvas(look: look).id(settings.backdrop).transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }

    private var look: SceneLook {
        let backdrop = settings.backdrop
        let speed: Float = switch mood {
        case .home: 1
        case .reading: 0.8
        case .replying: backdrop.haste
        }
        return SceneLook(
            backdrop: backdrop, strength: backdrop.strength(mood), speed: settings.movingBackground ? speed * (reduceMotion ? 0.5 : 1) : 0,
            isLight: colorScheme == .light, tint: settings.tint, framesPerSecond: isLowPower ? 15 : 30)
    }
}

/// A picture of a background, for choosing one.
struct BackdropPreview: View {
    var backdrop: Backdrop
    var isMoving: Bool
    var mood = Backdrop.Mood.home
    /// Whether it shows a whole screen in a small space.
    var isMiniature = true
    /// Aurora's color, if it isn't the one in use.
    var tint: Tint?
    @Environment(AppSettings.self) private var settings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            Color.page
            // On the whole screen, just as it will be.
            if backdrop != .plain, isMiniature || !reduceTransparency {
                SceneCanvas(look: SceneLook(
                    backdrop: backdrop, strength: backdrop.strength(mood), speed: isMoving ? (reduceMotion ? 0.5 : 1) : 0,
                    isLight: colorScheme == .light, tint: tint ?? settings.tint, framesPerSecond: 30, isMiniature: isMiniature))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct SceneLook: Equatable {
    var backdrop: Backdrop
    var strength: Float
    /// Zero holds it still.
    var speed: Float
    var isLight: Bool
    var tint: Tint
    var framesPerSecond: Float
    /// Shows a whole screen in a small space.
    var isMiniature = false
}

private struct SceneCanvas: UIViewRepresentable {
    var look: SceneLook

    func makeUIView(context: Context) -> SceneView { SceneView(look: look) }
    func updateUIView(_ view: SceneView, context: Context) { view.look = look }
}

private final class SceneView: UIView {
    var look: SceneLook {
        didSet {
            guard look != oldValue else { return }
            if look.isLight != oldValue.isLight { loadPicture() }
            refresh()
        }
    }

    /// Takes a moment to get ready the first time.
    private var painter: ScenePainter?
    /// The picture behind the scene, if it has one.
    private var picture: Picture?
    private var link: CADisplayLink?
    /// Starts somewhere new each time. Held still, it's always the same picture.
    private var time = Float.random(in: 40...400)
    private var strength: Float
    private var speed: Float
    private var tint: SIMD3<Float>
    private var last: CFTimeInterval = 0
    private var isDrawing = false
    /// Whether something changed while a picture was being drawn.
    private var isBehind = false

    override class var layerClass: AnyClass { CAMetalLayer.self }

    init(look: SceneLook) {
        self.look = look
        strength = 0
        speed = look.speed
        tint = look.tint.glow
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isOpaque = false
        Task { [weak self] in
            let painter = await ScenePainter.ready(for: look.backdrop)
            self?.begin(with: painter)
        }
    }

    private func begin(with painter: ScenePainter?) {
        guard let painter, let layer = layer as? CAMetalLayer else { return }
        self.painter = painter
        layer.device = painter.device
        layer.pixelFormat = .bgra8Unorm
        loadPicture()
        refresh()
    }

    /// The one that's showing stays until the next one is ready.
    private func loadPicture() {
        guard let painter, look.backdrop.isPicture else { return }
        let (backdrop, isLight, isSmall) = (look.backdrop, look.isLight, look.isMiniature)
        Task { [weak self] in
            let picture = await Picture.load(backdrop, isLight: isLight, isSmall: isSmall, on: painter.device)
            guard let self, look.isLight == isLight else { return }
            self.picture = picture
            draw()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        refresh()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let density = look.isMiniature ? 2 : look.backdrop.density
        (layer as? CAMetalLayer)?.drawableSize = CGSize(
            width: max(1, (bounds.width * density).rounded()), height: max(1, (bounds.height * density).rounded()))
        draw()
    }

    private func refresh() {
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        if look.speed == 0 {
            (time, strength, speed, tint) = (56, look.strength, 0, look.tint.glow)
            draw()
        } else {
            last = 0
            let link = CADisplayLink(target: self, selector: #selector(step))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: look.framesPerSecond, preferred: look.framesPerSecond)
            link.add(to: .main, forMode: .common)
            self.link = link
        }
    }

    @objc private func step(_ link: CADisplayLink) {
        // Capped, so coming back after a pause carries on instead of jumping.
        let passed = last == 0 ? 0 : Float(min(link.timestamp - last, 0.1))
        last = link.timestamp
        let ease = min(1, passed * 1.8)
        speed += (look.speed - speed) * ease
        strength += (look.strength - strength) * ease
        tint += (look.tint.glow - tint) * ease
        time += passed * speed
        draw()
    }

    private func draw() {
        guard let painter, window != nil, bounds.width > 0, let layer = layer as? CAMetalLayer, picture != nil || !look.backdrop.isPicture else { return }
        // How wide the picture is, in points.
        let width = look.isMiniature ? 390 : bounds.width
        // If the chip is still busy with the last picture, this one waits, so they never pile up.
        guard !isDrawing else {
            isBehind = true
            return
        }
        isDrawing = true
        isBehind = false
        layer.isOpaque = true
        let light: Float = (picture?.isLight ?? look.isLight) ? 1 : 0
        painter.draw(in: .init(layer: layer), picture: picture, width: Float(width), time: time, strength: strength, light: light, tint: tint) { [weak self] in
            guard let self else { return }
            isDrawing = false
            // One that moves will be drawn again soon anyway.
            if isBehind, link == nil { draw() }
        }
    }
}

/// A rendered picture, ready for the graphics chip. A graphics texture may be used from any thread.
final class Picture: @unchecked Sendable {
    let texture: any MTLTexture
    let isLight: Bool

    private init(texture: any MTLTexture, isLight: Bool) {
        self.texture = texture
        self.isLight = isLight
    }

    /// The last few, so going back to one is quick.
    @MainActor private static let recent: NSCache<NSString, Picture> = {
        let cache = NSCache<NSString, Picture>()
        cache.countLimit = 12
        cache.totalCostLimit = 60_000_000
        return cache
    }()

    /// One at a time and away from Swift's shared threads, so a page full of them can't hold up anything else.
    private static let line = DispatchQueue(label: "pictures", qos: .userInitiated)

    /// A small one is enough for a tile, and takes a tenth of the memory.
    @MainActor static func load(_ backdrop: Backdrop, isLight: Bool, isSmall: Bool, on device: any MTLDevice) async -> Picture? {
        let key = "\(backdrop.rawValue) \(isLight) \(isSmall)" as NSString
        if let picture = recent.object(forKey: key) { return picture }
        guard let url = backdrop.picture(isLight: isLight) else { return nil }
        let picture: Picture? = await withCheckedContinuation { done in
            line.async { done.resume(returning: read(url, isLight: isLight, side: isSmall ? 640 : 2048, on: device)) }
        }
        if let picture { recent.setObject(picture, forKey: key, cost: isSmall ? 1_300_000 : 13_000_000) }
        return picture
    }

    nonisolated static func read(_ url: URL, isLight: Bool, side: Int, on device: any MTLDevice) -> Picture? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: side, kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: image.width, height: image.height, mipmapped: false)
        guard let dots = context.data, let texture = device.makeTexture(descriptor: shape) else { return nil }
        withExtendedLifetime(context) {
            texture.replace(region: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0, withBytes: dots, bytesPerRow: context.bytesPerRow)
        }
        return Picture(texture: texture, isLight: isLight)
    }
}

/// Keeps what is slow to make, for as long as the app is open.
///
/// Draws on a queue of its own. Waiting for the graphics chip on the main thread would hold up a scroll.
final class ScenePainter: @unchecked Sendable {
    @MainActor private static var painters: [Backdrop: ScenePainter] = [:]

    @MainActor static func painter(for backdrop: Backdrop) -> ScenePainter? {
        if painters[backdrop] == nil { painters[backdrop] = ScenePainter(backdrop) }
        return painters[backdrop]
    }

    @MainActor private static var underWay: [Backdrop: Task<ScenePainter?, Never>] = [:]

    /// The same, made away from the main thread, so a page full of them opens smoothly.
    @MainActor static func ready(for backdrop: Backdrop) async -> ScenePainter? {
        if let painter = painters[backdrop] { return painter }
        let task = underWay[backdrop] ?? Task.detached(priority: .userInitiated) { ScenePainter(backdrop) }
        underWay[backdrop] = task
        let painter = await task.value
        painters[backdrop] = painter
        underWay[backdrop] = nil
        return painter
    }

    let device: any MTLDevice
    private let queue: any MTLCommandQueue
    private let pipeline: any MTLRenderPipelineState
    private let line = DispatchQueue(label: "backdrop", qos: .userInitiated)

    /// The same order as in the shader.
    struct Inputs: Sendable {
        var size: SIMD2<Float>
        var time: Float
        var strength: Float
        var light: Float
        var scale: Float
        var tint: SIMD4<Float>
    }

    private init?(_ backdrop: Backdrop) {
        guard let source = BackdropScenes.source(for: backdrop),
              let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: source, options: nil) else { return nil }
        let description = MTLRenderPipelineDescriptor()
        description.vertexFunction = library.makeFunction(name: "corner")
        description.fragmentFunction = library.makeFunction(name: "paint")
        description.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: description) else { return nil }
        self.device = device
        self.queue = queue
        self.pipeline = pipeline
    }

    /// A layer that may be drawn in from any thread, which Metal allows.
    fileprivate struct Canvas: @unchecked Sendable { let layer: CAMetalLayer }

    fileprivate func draw(
        in canvas: Canvas, picture: Picture?, width: Float, time: Float, strength: Float, light: Float, tint: SIMD3<Float>,
        then: @escaping @MainActor @Sendable () -> Void
    ) {
        line.async { [self] in
            autoreleasepool { paint(canvas.layer, picture: picture, width: width, time: time, strength: strength, light: light, tint: tint) }
            DispatchQueue.main.async { then() }
        }
    }

    private func paint(_ layer: CAMetalLayer, picture: Picture?, width: Float, time: Float, strength: Float, light: Float, tint: SIMD3<Float>) {
        guard let drawable = layer.nextDrawable(), let commands = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        let scale = width / Float(drawable.texture.width)
        let size = SIMD2(Float(drawable.texture.width), Float(drawable.texture.height)) * scale
        var inputs = Inputs(size: size, time: time, strength: strength, light: light, scale: scale, tint: SIMD4(tint, 1))
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&inputs, length: MemoryLayout<Inputs>.stride, index: 0)
        if let picture { encoder.setFragmentTexture(picture.texture, index: 0) }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        commands.present(drawable)
        commands.commit()
    }
}
