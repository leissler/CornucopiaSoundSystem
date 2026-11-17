import AppKit
import CornucopiaCore
import Metal
import MetalKit
import QuartzCore
import SwiftUI

private let oscilloscopeLogger = Cornucopia.Core.Logger(
    subsystem: "Paulinche",
    category: "Oscilloscope"
)

/// Live phosphor-style oscilloscope placed opposite the VU meters in the
/// transport bar. Renders the realtime stereo mix as a P31-green trace with
/// exponential phosphor persistence and a bloom glow, driven by Metal so it
/// stays smooth at display refresh rate without touching the main thread's
/// hot paths.
struct OscilloscopeView: NSViewRepresentable {
    var model: PaulincheAppModel
    var sampleCount: Int = 1024
    var phosphorPersistenceSeconds: Double

    func makeNSView(context: Context) -> OscilloscopeContainerView {
        let view = OscilloscopeContainerView()
        oscilloscopeLogger.debug(
            "makeNSView container=\(view.logIdentifier), model=\(ObjectIdentifier(model)), sampleCount=\(sampleCount)"
        )
        view.configure(model: model, sampleCount: sampleCount, phosphorPersistenceSeconds: phosphorPersistenceSeconds)
        return view
    }

    func updateNSView(_ nsView: OscilloscopeContainerView, context: Context) {
        oscilloscopeLogger.trace(
            "updateNSView container=\(nsView.logIdentifier), model=\(ObjectIdentifier(model)), sampleCount=\(sampleCount)"
        )
        nsView.updateSampleCount(sampleCount)
        nsView.updatePhosphorPersistence(phosphorPersistenceSeconds)
    }

    static func dismantleNSView(_ nsView: OscilloscopeContainerView, coordinator: ()) {
        oscilloscopeLogger.debug("dismantleNSView container=\(nsView.logIdentifier)")
        nsView.tearDown()
    }
}

/// Plain `NSView` container that hosts a `MTKView` with auto-layout.
/// Separated from the SwiftUI representable so the Metal renderer lifetime
/// is tied to the view, not to SwiftUI's structural identity.
final class OscilloscopeContainerView: NSView {
    private let mtkView = MTKView()
    private var renderer: OscilloscopeRenderer?
    private var displayLink: CADisplayLink?
    private var isRendering = false
    var logIdentifier: String {
        String(describing: Unmanaged.passUnretained(self).toOpaque())
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupSubviews()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupSubviews()
    }

    deinit {
        let identifier = String(describing: Unmanaged.passUnretained(self).toOpaque())
        oscilloscopeLogger.debug("container deinit id=\(identifier)")
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        logState("viewDidMoveToWindow")
        observeWindowLifecycle()
    }

    private func setupSubviews() {
        mtkView.translatesAutoresizingMaskIntoConstraints = false
        mtkView.enableSetNeedsDisplay = false
        // Draw explicitly from an NSView-bound display link. MTKView's internal
        // timer does not reliably restart when SwiftUI reuses this view after
        // the document window has been closed and reopened.
        mtkView.isPaused = true
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.clearColor = MTLClearColor(red: 0.003, green: 0.010, blue: 0.005, alpha: 1)
        addSubview(mtkView)
        NSLayoutConstraint.activate([
            mtkView.leadingAnchor.constraint(equalTo: leadingAnchor),
            mtkView.trailingAnchor.constraint(equalTo: trailingAnchor),
            mtkView.topAnchor.constraint(equalTo: topAnchor),
            mtkView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    func configure(model: PaulincheAppModel, sampleCount: Int, phosphorPersistenceSeconds: Double) {
        guard let device = MTLCreateSystemDefaultDevice() else {
            oscilloscopeLogger.error("configure failed container=\(logIdentifier): no Metal device")
            return
        }
        mtkView.device = device
        let renderer = OscilloscopeRenderer(
            device: device,
            sampleCount: sampleCount,
            sampleProvider: { model.consumeWaveformSnapshot(frameCount: sampleCount) },
            modelIdentifier: String(describing: ObjectIdentifier(model))
        )
        renderer.setPhosphorPersistenceSeconds(phosphorPersistenceSeconds)
        mtkView.delegate = renderer
        self.renderer = renderer
        oscilloscopeLogger.debug(
            "configured container=\(logIdentifier) renderer=\(renderer.logIdentifier) model=\(ObjectIdentifier(model))"
        )
        synchronizeRenderingState()
    }

    func updateSampleCount(_ count: Int) {
        renderer?.sampleCount = count
    }

    func updatePhosphorPersistence(_ seconds: Double) {
        renderer?.setPhosphorPersistenceSeconds(seconds)
    }

    func tearDown() {
        logState("tearDown begin")
        NotificationCenter.default.removeObserver(self)
        pauseRendering()
        mtkView.delegate = nil
        renderer = nil
        logState("tearDown end")
    }

    private func observeWindowLifecycle() {
        let center = NotificationCenter.default
        center.removeObserver(self)

        guard let window else {
            oscilloscopeLogger.debug("observe lifecycle container=\(logIdentifier): no window")
            pauseRendering()
            return
        }

        let visibilityNotifications: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.didChangeOcclusionStateNotification,
            NSWindow.didDeminiaturizeNotification,
            NSWindow.didMiniaturizeNotification,
            NSWindow.didResignKeyNotification,
        ]
        for name in visibilityNotifications {
            center.addObserver(
                self,
                selector: #selector(windowVisibilityDidChange(_:)),
                name: name,
                object: window
            )
        }
        center.addObserver(
            self,
            selector: #selector(windowWillClose(_:)),
            name: NSWindow.willCloseNotification,
            object: window
        )

        logState("observe lifecycle")
        synchronizeRenderingState()
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, self.window === window else { return }
            self.logState("deferred lifecycle sync")
            self.synchronizeRenderingState()
        }
    }

    @objc private func windowVisibilityDidChange(_ notification: Notification) {
        logState("window notification \(notification.name.rawValue)")
        synchronizeRenderingState()
    }

    @objc private func windowWillClose(_ notification: Notification) {
        logState("window notification \(notification.name.rawValue)")
        pauseRendering()
    }

    private func synchronizeRenderingState() {
        guard let window,
              window.isVisible,
              !window.isMiniaturized,
              window.occlusionState.contains(.visible)
        else {
            logState("sync -> pause")
            pauseRendering()
            return
        }
        logState("sync -> resume")
        resumeRendering()
    }

    private func resumeRendering() {
        guard !isRendering, let renderer else {
            logState("resume skipped rendering=\(isRendering) renderer=\(renderer != nil)")
            return
        }
        isRendering = true

        let size = mtkView.drawableSize
        if size.width > 0 && size.height > 0 {
            renderer.rebuildPersistenceTextures(size: size)
        }

        let displayLink = mtkView.displayLink(
            target: self,
            selector: #selector(displayLinkDidFire(_:))
        )
        displayLink.preferredFrameRateRange = CAFrameRateRange(
            minimum: 60,
            maximum: 60,
            preferred: 60
        )
        displayLink.add(to: .main, forMode: .common)
        self.displayLink = displayLink
        mtkView.draw()
        logState("resume completed renderer=\(renderer.logIdentifier)")
    }

    private func pauseRendering() {
        guard isRendering || displayLink != nil else {
            logState("pause skipped")
            return
        }
        isRendering = false
        displayLink?.invalidate()
        displayLink = nil
        mtkView.isPaused = true
        logState("pause completed")
    }

    @objc private func displayLinkDidFire(_ displayLink: CADisplayLink) {
        guard isRendering, self.displayLink === displayLink else { return }
        mtkView.draw()
    }

    private func logState(_ event: String) {
        let windowState: String
        if let window {
            windowState = "window=\(window.windowNumber) visible=\(window.isVisible) key=\(window.isKeyWindow) mini=\(window.isMiniaturized) occlusion=\(window.occlusionState.rawValue)"
        } else {
            windowState = "window=nil"
        }
        let size = mtkView.drawableSize
        oscilloscopeLogger.debug(
            "\(event) container=\(logIdentifier) \(windowState) rendering=\(isRendering) displayLink=\(displayLink != nil) paused=\(mtkView.isPaused) drawable=\(Int(size.width))x\(Int(size.height))"
        )
    }
}

// MARK: - Renderer

private final class OscilloscopeRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    var sampleCount: Int
    private let sampleProvider: () -> [Float]
    private let modelIdentifier: String

    private let decayPipeline: MTLRenderPipelineState
    private let tracePipeline: MTLRenderPipelineState
    private let compositePipeline: MTLRenderPipelineState
    private let sampleBuffer: MTLBuffer
    private let uniformsBuffer: MTLBuffer
    private let decayFactorBuffer: MTLBuffer
    private let texelSizeBuffer: MTLBuffer

    private var persistenceTextures: [MTLTexture] = []
    private var persistenceIndex = 0
    private var drawableSize = CGSize(width: 1, height: 1)
    private var drawAttemptCount: UInt64 = 0
    private var presentedFrameCount: UInt64 = 0
    private var consecutiveDrawFailureCount: UInt64 = 0
    var logIdentifier: String {
        String(describing: Unmanaged.passUnretained(self).toOpaque())
    }

    /// Phosphor persistence in seconds. Converted to a per-frame decay factor
    /// at 60 fps: `decayFactor = 0.01^(1 / (seconds * 60))`, so the trace fades
    /// from full brightness to ~1% over exactly this duration. 0 = no
    /// afterglow (each frame is fresh).
    private var phosphorPersistenceSeconds = Design.Oscilloscope.defaultPersistenceSeconds

    /// Derived per-frame decay factor, updated when
    /// `phosphorPersistenceSeconds` changes. Written to `decayFactorBuffer`
    /// which the decay fragment reads.
    private var decayFactor: Float {
        let frames = max(1, phosphorPersistenceSeconds * 60)
        return pow(0.01, 1.0 / Float(frames))
    }

    /// Target peak amplitude as a fraction of the vertical viewport. The
    /// adaptive gain scales each frame so the waveform peak reaches this.
    private let targetAmplitude: Float = 0.7

    /// Smoothed adaptive gain — updated per frame toward the ideal gain.
    /// Asymmetric like a limiter: fast attack (gain drops instantly when a
    /// peak arrives) and slow release (gain creeps up during quiet passages).
    private var smoothedGain: Float = 4.0

    /// Minimum gain to keep silence from looking dead-flat; maximum caps
    /// noise amplification during quiet passages.
    private let minGain: Float = 2.0
    private let maxGain: Float = 8.0

    init(
        device: MTLDevice,
        sampleCount: Int,
        sampleProvider: @escaping () -> [Float],
        modelIdentifier: String
    ) {
        self.device = device
        self.commandQueue = device.makeCommandQueue()!
        self.sampleCount = sampleCount
        self.sampleProvider = sampleProvider
        self.modelIdentifier = modelIdentifier

        let library = OscilloscopeRenderer.makeShaderLibrary(device: device)
        let quadVertex = library.makeFunction(name: "quad_vertex")!
        let decayFragment = library.makeFunction(name: "decay_fragment")!
        let traceVertex = library.makeFunction(name: "waveform_vertex")!
        let traceFragment = library.makeFunction(name: "waveform_fragment")!
        let compositeFragment = library.makeFunction(name: "composite_fragment")!

        let compositeDescriptor = MTLRenderPipelineDescriptor()
        compositeDescriptor.vertexFunction = quadVertex
        compositeDescriptor.fragmentFunction = compositeFragment
        compositeDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        compositePipeline = try! device.makeRenderPipelineState(descriptor: compositeDescriptor)

        let decayDescriptor = MTLRenderPipelineDescriptor()
        decayDescriptor.vertexFunction = quadVertex
        decayDescriptor.fragmentFunction = decayFragment
        decayDescriptor.colorAttachments[0].pixelFormat = .rgba16Float
        decayPipeline = try! device.makeRenderPipelineState(descriptor: decayDescriptor)

        let traceDescriptor = MTLRenderPipelineDescriptor()
        traceDescriptor.vertexFunction = traceVertex
        traceDescriptor.fragmentFunction = traceFragment
        traceDescriptor.colorAttachments[0].pixelFormat = .rgba16Float
        let traceAttachment = traceDescriptor.colorAttachments[0]!
        traceAttachment.isBlendingEnabled = true
        traceAttachment.rgbBlendOperation = .add
        traceAttachment.sourceRGBBlendFactor = .one
        traceAttachment.destinationRGBBlendFactor = .one
        traceAttachment.alphaBlendOperation = .add
        traceAttachment.sourceAlphaBlendFactor = .one
        traceAttachment.destinationAlphaBlendFactor = .one
        tracePipeline = try! device.makeRenderPipelineState(descriptor: traceDescriptor)

        let floatSize = MemoryLayout<Float>.size
        sampleBuffer = device.makeBuffer(
            length: sampleCount * 2 * floatSize,
            options: [.storageModeShared]
        )!
        uniformsBuffer = device.makeBuffer(
            length: max(16, MemoryLayout<WaveformUniforms>.size),
            options: [.storageModeShared]
        )!
        decayFactorBuffer = device.makeBuffer(
            length: floatSize,
            options: [.storageModeShared]
        )!
        texelSizeBuffer = device.makeBuffer(
            length: MemoryLayout<SIMD2<Float>>.size,
            options: [.storageModeShared]
        )!

        super.init()

        var decay = decayFactor
        decayFactorBuffer.contents().copyMemory(from: &decay, byteCount: floatSize)
        oscilloscopeLogger.debug(
            "renderer init id=\(logIdentifier), model=\(modelIdentifier), sampleCount=\(sampleCount)"
        )
    }

    deinit {
        oscilloscopeLogger.debug(
            "renderer deinit id=\(logIdentifier), model=\(modelIdentifier), attempts=\(drawAttemptCount), frameCount=\(presentedFrameCount)"
        )
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        oscilloscopeLogger.debug(
            "drawable size changed renderer=\(logIdentifier) size=\(Int(size.width))x\(Int(size.height))"
        )
        rebuildPersistenceTextures(size: size)
    }

    func rebuildPersistenceTextures(size: CGSize) {
        drawableSize = size
        let width = max(1, Int(size.width))
        let height = max(1, Int(size.height))
        let textureDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: width,
            height: height,
            mipmapped: false
        )
        textureDescriptor.usage = [.shaderRead, .renderTarget]
        textureDescriptor.storageMode = .private
        persistenceTextures = (0..<2).map { _ in
            device.makeTexture(descriptor: textureDescriptor)!
        }
        persistenceIndex = 0
        var texelSize = SIMD2<Float>(1.0 / Float(width), 1.0 / Float(height))
        texelSizeBuffer.contents().copyMemory(
            from: &texelSize,
            byteCount: MemoryLayout<SIMD2<Float>>.size
        )
        oscilloscopeLogger.debug(
            "textures rebuilt renderer=\(logIdentifier) size=\(width)x\(height)"
        )
    }

    func setPhosphorPersistenceSeconds(_ seconds: Double) {
        phosphorPersistenceSeconds = seconds
        var decay = decayFactor
        decayFactorBuffer.contents().copyMemory(
            from: &decay,
            byteCount: MemoryLayout<Float>.size
        )
    }

    func draw(in view: MTKView) {
        drawAttemptCount &+= 1
        if drawAttemptCount == 1 {
            oscilloscopeLogger.debug(
                "first draw renderer=\(logIdentifier) model=\(modelIdentifier) paused=\(view.isPaused) drawable=\(Int(view.drawableSize.width))x\(Int(view.drawableSize.height))"
            )
        }

        // Keep a lazy fallback for unexpected delegate/drawable callback order.
        if persistenceTextures.count != 2 {
            let size = view.drawableSize
            if size.width > 0 && size.height > 0 {
                rebuildPersistenceTextures(size: size)
            }
        }

        guard persistenceTextures.count == 2 else {
            logDrawFailure("persistence textures unavailable")
            return
        }
        guard let drawable = view.currentDrawable else {
            logDrawFailure("currentDrawable unavailable")
            return
        }
        guard let passDescriptor = view.currentRenderPassDescriptor else {
            logDrawFailure("render pass descriptor unavailable")
            return
        }
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            logDrawFailure("command buffer unavailable")
            return
        }

        let samplePeak = uploadSamples()

        let sourceTexture = persistenceTextures[persistenceIndex]
        let destTexture = persistenceTextures[1 - persistenceIndex]

        // Pass 1: decay the previous persistence + draw the new trace (additive)
        let decayDescriptor = MTLRenderPassDescriptor()
        decayDescriptor.colorAttachments[0].texture = destTexture
        decayDescriptor.colorAttachments[0].loadAction = .clear
        decayDescriptor.colorAttachments[0].clearColor = MTLClearColor(
            red: 0, green: 0, blue: 0, alpha: 1
        )
        decayDescriptor.colorAttachments[0].storeAction = .store

        guard let decayEncoder = commandBuffer.makeRenderCommandEncoder(
            descriptor: decayDescriptor
        ) else { return }

        // Decay: full-screen quad samples old persistence × decayFactor
        decayEncoder.setRenderPipelineState(decayPipeline)
        decayEncoder.setFragmentTexture(sourceTexture, index: 0)
        decayEncoder.setFragmentBuffer(decayFactorBuffer, offset: 0, index: 0)
        decayEncoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

        // Trace: waveform line strip with additive blending
        decayEncoder.setRenderPipelineState(tracePipeline)
        decayEncoder.setVertexBuffer(sampleBuffer, offset: 0, index: 0)
        decayEncoder.setVertexBuffer(uniformsBuffer, offset: 0, index: 1)
        decayEncoder.drawPrimitives(
            type: .lineStrip,
            vertexStart: 0,
            vertexCount: sampleCount
        )
        decayEncoder.endEncoding()

        // Pass 2: composite persistence + bloom to the drawable
        passDescriptor.colorAttachments[0].clearColor = MTLClearColor(
            red: 0.003, green: 0.010, blue: 0.005, alpha: 1
        )

        guard let compositeEncoder = commandBuffer.makeRenderCommandEncoder(
            descriptor: passDescriptor
        ) else { return }
        compositeEncoder.setRenderPipelineState(compositePipeline)
        compositeEncoder.setFragmentTexture(destTexture, index: 0)
        compositeEncoder.setFragmentBuffer(texelSizeBuffer, offset: 0, index: 0)
        compositeEncoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        compositeEncoder.endEncoding()

        commandBuffer.present(drawable)
        commandBuffer.commit()

        persistenceIndex = 1 - persistenceIndex
        consecutiveDrawFailureCount = 0
        presentedFrameCount &+= 1
        if presentedFrameCount == 1 || presentedFrameCount.isMultiple(of: 60) {
            oscilloscopeLogger.trace(
                "render heartbeat renderer=\(logIdentifier), model=\(modelIdentifier), attempts=\(drawAttemptCount), frameCount=\(presentedFrameCount), peak=\(String(format: "%.5f", samplePeak)), gain=\(String(format: "%.3f", smoothedGain)), paused=\(view.isPaused)"
            )
        }
    }

    private func logDrawFailure(_ reason: String) {
        consecutiveDrawFailureCount &+= 1
        if consecutiveDrawFailureCount == 1 || consecutiveDrawFailureCount.isMultiple(of: 60) {
            oscilloscopeLogger.debug(
                "draw failed renderer=\(logIdentifier), reason=\(reason), attempts=\(drawAttemptCount), frameCount=\(presentedFrameCount), consecutive=\(consecutiveDrawFailureCount)"
            )
        }
    }

    private func uploadSamples() -> Float {
        var samples = sampleProvider()
        let needed = sampleCount * 2
        if samples.count < needed {
            samples.append(contentsOf: Array(repeating: 0, count: needed - samples.count))
        } else if samples.count > needed {
            samples = Array(samples.suffix(needed))
        }
        sampleBuffer.contents().copyMemory(
            from: samples,
            byteCount: needed * MemoryLayout<Float>.size
        )

        // Adaptive gain with asymmetric smoothing (limiter-style):
        // Fast attack so peaks never overshoot the viewport, slow release so
        // the trace gently grows during quiet passages without jumping.
        var peak: Float = 0.001
        samples.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return }
            for i in 0..<sampleCount {
                let mono = abs(base[i * 2] + base[i * 2 + 1]) * 0.5
                if mono > peak { peak = mono }
            }
        }
        let idealGain = targetAmplitude / peak
        if idealGain < smoothedGain {
            // Attack: drop gain immediately toward the needed value
            smoothedGain += (idealGain - smoothedGain) * 0.6
        } else {
            // Release: creep up slowly
            smoothedGain += (idealGain - smoothedGain) * 0.03
        }
        smoothedGain = min(maxGain, max(minGain, smoothedGain))

        var uniforms = WaveformUniforms(
            sampleCount: UInt32(sampleCount),
            amplitude: smoothedGain
        )
        uniformsBuffer.contents().copyMemory(
            from: &uniforms,
            byteCount: MemoryLayout<WaveformUniforms>.size
        )
        return peak
    }

    // MARK: - Shader Library

    private static func makeShaderLibrary(device: MTLDevice) -> MTLLibrary {
        let source = """
        #include <metal_stdlib>
        using namespace metal;

        struct QuadVertexOut {
            float4 position [[position]];
            float2 texCoord;
        };

        vertex QuadVertexOut quad_vertex(uint vid [[vertex_id]]) {
            float2 positions[4] = {
                float2(-1, -1), float2(1, -1),
                float2(-1,  1), float2(1,  1)
            };
            float2 pos = positions[vid];
            QuadVertexOut out;
            out.position = float4(pos, 0, 1);
            out.texCoord = float2((pos.x + 1) * 0.5, (1.0 - pos.y) * 0.5);
            return out;
        }

        fragment float4 decay_fragment(
            QuadVertexOut in [[stage_in]],
            texture2d<float> persistence [[texture(0)]],
            constant float& decayFactor [[buffer(0)]]
        ) {
            constexpr sampler s(address::clamp_to_edge, filter::linear);
            return persistence.sample(s, in.texCoord) * decayFactor;
        }

        struct WaveformUniforms {
            uint sampleCount;
            float amplitude;
        };

        vertex float4 waveform_vertex(
            uint vid [[vertex_id]],
            constant float* samples [[buffer(0)]],
            constant WaveformUniforms& uniforms [[buffer(1)]]
        ) {
            uint index = vid;
            float x = (float(index) / float(max(1u, uniforms.sampleCount - 1u))) * 2.0 - 1.0;
            float left = samples[index * 2u];
            float right = samples[index * 2u + 1u];
            float mono = (left + right) * 0.5;
            float y = clamp(mono * uniforms.amplitude, -0.95, 0.95);
            return float4(x, y, 0, 1);
        }

        fragment float4 waveform_fragment() {
            return float4(0.12, 1.0, 0.38, 1.0);
        }

        fragment float4 composite_fragment(
            QuadVertexOut in [[stage_in]],
            texture2d<float> persistence [[texture(0)]],
            constant float2& texelSize [[buffer(0)]]
        ) {
            constexpr sampler s(address::clamp_to_edge, filter::linear);
            float2 uv = in.texCoord;

            float4 center = persistence.sample(s, uv);

            // Compact 8-tap bloom ring: adjacent texels keep the phosphor
            // halo connected to the trace instead of producing parallel lines.
            float4 bloom = 0;
            float r = 1.0;
            float2 offsets[8] = {
                float2( r,  0), float2(-r,  0),
                float2( 0,  r), float2( 0, -r),
                float2( r,  r), float2(-r, -r),
                float2(-r,  r), float2( r, -r),
            };
            for (int i = 0; i < 8; i++) {
                bloom += persistence.sample(s, uv + offsets[i] * texelSize);
            }
            bloom /= 8.0;

            float4 result = center + bloom * 0.55;

            // Graticule: 10 × 8 divisions, very faint so it never dominates
            // the idle screen. Thin lines (0.49→0.50) and low green tint.
            float2 grid = abs(fract(uv * float2(10.0, 8.0) + 0.5) - 0.5);
            float gridLine = smoothstep(0.49, 0.50, max(grid.x, grid.y));
            result.rgb += float3(0.002, 0.010, 0.005) * gridLine;

            // Center axes: Gaussian falloff with a slightly cyan tint so they
            // graduate smoothly from brighter-at-center to grid-level without
            // reading as a thick hard line on top of the green grid.
            float2 centerAxes = abs(uv - 0.5);
            float axisGaussian = exp(-min(centerAxes.x, centerAxes.y) * 700.0);
            result.rgb += float3(0.003, 0.018, 0.012) * axisGaussian;

            // Soft tone map so the trace core saturates to white-green
            result.rgb = 1.0 - exp(-result.rgb * 1.4);
            return float4(result.rgb, 1.0);
        }
        """
        return try! device.makeLibrary(source: source, options: nil)
    }
}

// MARK: - Uniforms

private struct WaveformUniforms {
    var sampleCount: UInt32 = 0
    var amplitude: Float = 0
}
