import MetalKit
import SwiftUI

/// The chosen background, drawn by the graphics chip.
///
/// Moves by itself. Reduce Motion slows it down, Low Power Mode draws it less often,
/// and the switch in Settings holds it still. Reduce Transparency leaves it out.
struct BackdropView: View {
    enum Mood { case home, reading, replying }

    var mood: Mood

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
        // Quieter behind a conversation, so the words stand out. It wakes up while a reply is written.
        let (strength, speed): (Float, Float) = switch mood {
        case .home: (1, 1)
        case .reading: (backdrop.quiet.reading, 0.8)
        case .replying: (backdrop.quiet.replying, backdrop.haste)
        }
        return SceneLook(
            backdrop: backdrop, strength: strength, speed: settings.movingBackground ? speed * (reduceMotion ? 0.5 : 1) : 0,
            isLight: colorScheme == .light, framesPerSecond: isLowPower ? 15 : 30)
    }
}

/// A small picture of a background, for choosing one.
struct BackdropPreview: View {
    var backdrop: Backdrop
    var isMoving: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Color.page
            if backdrop != .plain {
                SceneCanvas(look: SceneLook(
                    backdrop: backdrop, strength: 1, speed: isMoving ? 1 : 0, isLight: colorScheme == .light, framesPerSecond: 30, isMiniature: true))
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
        didSet { if look != oldValue { refresh() } }
    }

    private let painter: ScenePainter?
    private var link: CADisplayLink?
    /// Starts somewhere new each time. Held still, it's always the same picture.
    private var time = Float.random(in: 40...400)
    private var strength: Float
    private var speed: Float
    private var last: CFTimeInterval = 0
    private var isDrawing = false
    /// Whether something changed while a picture was being drawn.
    private var isBehind = false

    override class var layerClass: AnyClass { CAMetalLayer.self }

    init(look: SceneLook) {
        self.look = look
        strength = 0
        speed = look.speed
        painter = ScenePainter.painter(for: look.backdrop)
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isOpaque = false
        guard let painter, let layer = layer as? CAMetalLayer else { return }
        layer.device = painter.device
        layer.pixelFormat = .bgra8Unorm
        layer.isOpaque = true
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
            (time, strength, speed) = (56, look.strength, 0)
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
        time += passed * speed
        draw()
    }

    private func draw() {
        guard window != nil, bounds.width > 0, let layer = layer as? CAMetalLayer else { return }
        // How wide the picture is, in points.
        let width = look.isMiniature ? 390 : bounds.width
        // If the chip is still busy with the last picture, this one waits, so they never pile up.
        guard !isDrawing else {
            isBehind = true
            return
        }
        isDrawing = true
        isBehind = false
        painter?.draw(in: .init(layer: layer), width: Float(width), time: time, strength: strength, light: look.isLight ? 1 : 0) { [weak self] in
            guard let self else { return }
            isDrawing = false
            // One that moves will be drawn again soon anyway.
            if isBehind, link == nil { draw() }
        }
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

    fileprivate func draw(in canvas: Canvas, width: Float, time: Float, strength: Float, light: Float, then: @escaping @MainActor @Sendable () -> Void) {
        line.async { [self] in
            autoreleasepool { paint(canvas.layer, width: width, time: time, strength: strength, light: light) }
            DispatchQueue.main.async { then() }
        }
    }

    private func paint(_ layer: CAMetalLayer, width: Float, time: Float, strength: Float, light: Float) {
        guard let drawable = layer.nextDrawable(), let commands = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        let scale = width / Float(drawable.texture.width)
        let size = SIMD2(Float(drawable.texture.width), Float(drawable.texture.height)) * scale
        var inputs = Inputs(size: size, time: time, strength: strength, light: light, scale: scale)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&inputs, length: MemoryLayout<Inputs>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        commands.present(drawable)
        commands.commit()
    }
}
