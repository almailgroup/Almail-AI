import MetalKit
import SwiftUI

/// Slow silk of pine green light over black, drawn by the graphics chip.
///
/// Moves by itself. Reduce Motion slows it down, Low Power Mode draws it less often,
/// and the switch in Settings holds it still. Reduce Transparency leaves it out.
struct Aurora: View {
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
            if !reduceTransparency {
                AuroraLight(look: look)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }

    private var look: AuroraLook {
        // Quieter behind a conversation, so the words stand out. It wakes up while a reply is written.
        let (strength, speed): (Float, Float) = switch mood {
        case .home: (1, 1)
        case .reading: (0.4, 0.8)
        case .replying: (0.62, 2)
        }
        return AuroraLook(
            strength: strength, speed: settings.movingBackground ? speed * (reduceMotion ? 0.5 : 1) : 0,
            isLight: colorScheme == .light, framesPerSecond: isLowPower ? 15 : 30)
    }
}

private struct AuroraLook: Equatable {
    var strength: Float
    /// Zero holds it still.
    var speed: Float
    var isLight: Bool
    var framesPerSecond: Float
}

private struct AuroraLight: UIViewRepresentable {
    var look: AuroraLook

    func makeUIView(context: Context) -> AuroraView { AuroraView(look: look) }
    func updateUIView(_ view: AuroraView, context: Context) { view.look = look }
}

private final class AuroraView: UIView {
    var look: AuroraLook {
        didSet { if look != oldValue { refresh() } }
    }

    private static let painter = AuroraPainter()
    private var link: CADisplayLink?
    /// Starts somewhere new each time. Held still, it's always the same picture.
    private var time = Float.random(in: 40...400)
    private var strength: Float
    private var speed: Float
    private var last: CFTimeInterval = 0

    override class var layerClass: AnyClass { CAMetalLayer.self }

    init(look: AuroraLook) {
        self.look = look
        strength = 0
        speed = look.speed
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isOpaque = false
        guard let painter = Self.painter, let layer = layer as? CAMetalLayer else { return }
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
        // One dot per point is plenty for something this soft, and saves the battery.
        (layer as? CAMetalLayer)?.drawableSize = CGSize(width: max(1, bounds.width.rounded()), height: max(1, bounds.height.rounded()))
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
        Self.painter?.draw(in: layer, time: time, strength: strength, light: look.isLight ? 1 : 0)
    }
}

/// Keeps what is slow to make, for as long as the app is open.
@MainActor
private final class AuroraPainter {
    let device: any MTLDevice
    private let queue: any MTLCommandQueue
    private let pipeline: any MTLRenderPipelineState

    /// The same order as in the shader.
    private struct Inputs {
        var size: SIMD2<Float>
        var time: Float
        var strength: Float
        var light: Float
        var padding: Float = 0
    }

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: Self.shader, options: nil) else { return nil }
        let description = MTLRenderPipelineDescriptor()
        description.vertexFunction = library.makeFunction(name: "corner")
        description.fragmentFunction = library.makeFunction(name: "aurora")
        description.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: description) else { return nil }
        self.device = device
        self.queue = queue
        self.pipeline = pipeline
    }

    func draw(in layer: CAMetalLayer, time: Float, strength: Float, light: Float) {
        guard let drawable = layer.nextDrawable(), let commands = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        var inputs = Inputs(size: SIMD2(Float(drawable.texture.width), Float(drawable.texture.height)), time: time, strength: strength, light: light)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&inputs, length: MemoryLayout<Inputs>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        commands.present(drawable)
        commands.commit()
    }

    /// Built on the device, so building the app doesn't need Apple's separate Metal tools.
    private static let shader = """
        #include <metal_stdlib>
        using namespace metal;

        struct Inputs { float2 size; float time; float strength; float light; float padding; };

        vertex float4 corner(uint id [[vertex_id]]) {
            return float4(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0, 0.0, 1.0);
        }

        static float hash(float2 p) {
            p = fract(p * float2(123.34, 456.21));
            p += dot(p, p + 45.32);
            return fract(p.x * p.y);
        }

        static float noise(float2 p) {
            float2 i = floor(p), f = fract(p);
            f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
            return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
        }

        static float cloud(float2 p) {
            return noise(p) * 0.65 + noise(float2x2(1.6, 1.2, -1.2, 1.6) * p + 7.3) * 0.35;
        }

        // Bands of light, bent by slow clouds, with darkness between them.
        static float silk(float2 p, float t) {
            float2 bend = float2(cloud(p * 0.95 + float2(t * 0.6, -t * 0.4)), cloud(p * 0.95 + float2(-t * 0.5, t * 0.5) + 5.2)) - 0.5;
            float2 q = p + bend * 0.95;
            float band = cloud(q * float2(1.3, 0.55) + float2(t * 0.3, t * 0.12));
            float fold = smoothstep(0.0, 1.0, 1.0 - abs(2.0 * fract(band * 2.2 + t * 0.1) - 1.0));
            float area = smoothstep(0.34, 0.7, cloud(q * 0.85 + float2(3.7, -t * 0.45)));
            return area * (0.18 + 0.92 * pow(fold, 1.8)) + 0.04;
        }

        fragment float4 aurora(float4 position [[position]], constant Inputs &in [[buffer(0)]]) {
            float2 place = float2(position.x, in.size.y - position.y);
            float2 p = (place - 0.5 * in.size) / clamp(min(in.size.x, in.size.y), 420.0, 900.0);
            // Rounds off the brightest parts, so they never go flat.
            float amount = (1.0 - exp(-1.7 * silk(p, in.time * 0.1))) * 1.12 * in.strength;
            // One pine green and nothing else: only its brightness changes.
            float3 pine = float3(0.004, 0.475, 0.435);
            float3 color = mix(pine * amount, mix(float3(1.0), pine, amount * 0.32), in.light);
            // A trace of grain, too fine to see, keeps slow gradients from banding.
            float grain = (hash(position.xy + fract(in.time)) - 0.5) / 200.0;
            return float4(color + grain, 1.0);
        }
        """
}
