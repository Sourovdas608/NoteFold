import Foundation
import NotefoldCore
#if canImport(Metal) && canImport(UIKit)
import Metal
import QuartzCore
import simd
import UIKit

private struct MetalStrokeVertex {
    var position: SIMD2<Float>
    var pad0: SIMD2<Float> = .zero
    var color: SIMD4<Float>
    var edgeDist: Float
    var pressure: Float
    var flags: Float
    var pad1: Float = 0
}

private struct MetalInkUniforms {
    var viewProjection: simd_float4x4
    var darkPaperEnabled: Float
    var time: Float
    var pixelScale: Float
    var padding: Float = 0
}

/// Phase 3 Custom Metal 3 Ink Engine with real GPU shader rendering (`InkShaders.metal`),
/// 240Hz coalesced touches, transient predicted overlay, late `estimationUpdateIndex` patching,
/// 1-Euro stabilization, Centripetal Catmull-Rom, Undo/Redo stacks, and dynamic 120Hz/60Hz Battery Saver.
public struct MetalInkEngineDescriptor: InkEngineProtocol {
    public let backend: InkEngineBackend = .metal3
    public let supportsStabilization: Bool = true
    public let supportsPartialEraser: Bool = true
    public let supportsBarrelRoll: Bool = true
    public let targetFrameRate: Int

    public init(targetFrameRate: Int = 120) {
        self.targetFrameRate = targetFrameRate
    }
}

public final class MetalInkCanvasView: UIView {
    public var activePreset: PenPreset = PenPreset.defaultSlots[0]
    public var isDarkPaperInverted: Bool = false { didSet { renderFrame() } }
    public var allowsFingerDrawing: Bool = false
    public var batterySaverMode: BatterySaverMode = .adaptive { didSet { applyPreferredFrameRate() } }
    public var onStrokeCommitted: ((VectorStroke) -> Void)?
    public var onStrokesChanged: (([VectorStroke]) -> Void)?
    public var onPencilProHover: ((CGPoint, CGFloat, CGFloat) -> Void)?

    public private(set) var committedStrokes: [VectorStroke] = []
    private var redoStrokes: [VectorStroke] = []
    private var undoFloorCount: Int = 0
    private var spatialIndex = SpatialQuadTree<Int>()
    private var activeSamples: [StrokeSample] = []
    private var predictedSamples: [StrokeSample] = []
    private var filter2D = OneEuroFilter2D(stabilization: 0.22)
    private let patcher = StrokePatcher()
    private let fpsController = FrameRateController()

    private var activeDevice: MTLDevice?
    private var commandQueue: MTLCommandQueue?
    private var pipelineState: MTLRenderPipelineState?
    private var highlighterPipelineState: MTLRenderPipelineState?
    private var metalLayer: CAMetalLayer?
    private var startTime: CFTimeInterval = CACurrentMediaTime()

    public var isUsingMetalGPU: Bool { pipelineState != nil && metalLayer != nil }
    public var canUndo: Bool { committedStrokes.count > undoFloorCount }
    public var canRedo: Bool { !redoStrokes.isEmpty }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        setupMetalPipeline()

        let hover = UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:)))
        addGestureRecognizer(hover)
    }

    private func setupMetalPipeline() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else {
            return
        }
        self.activeDevice = device
        self.commandQueue = queue

        let library: MTLLibrary?
        if let shaderURL = Bundle.module.url(forResource: "InkShaders", withExtension: "metal"),
           let source = try? String(contentsOf: shaderURL, encoding: .utf8) {
            library = try? device.makeLibrary(source: source, options: nil)
        } else {
            library = device.makeDefaultLibrary()
        }
        guard let lib = library,
              let vfn = lib.makeFunction(name: "ink_vertex_main"),
              let ffn = lib.makeFunction(name: "ink_fragment_main") else {
            return
        }

        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = vfn
        desc.fragmentFunction = ffn
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        desc.colorAttachments[0].isBlendingEnabled = true
        desc.colorAttachments[0].rgbBlendOperation = .add
        desc.colorAttachments[0].alphaBlendOperation = .add
        desc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        desc.colorAttachments[0].sourceAlphaBlendFactor = .one
        desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

        let vdesc = MTLVertexDescriptor()
        vdesc.attributes[0].format = .float2
        vdesc.attributes[0].offset = 0
        vdesc.attributes[0].bufferIndex = 0
        vdesc.attributes[1].format = .float4
        vdesc.attributes[1].offset = 16
        vdesc.attributes[1].bufferIndex = 0
        vdesc.attributes[2].format = .float
        vdesc.attributes[2].offset = 32
        vdesc.attributes[2].bufferIndex = 0
        vdesc.attributes[3].format = .float
        vdesc.attributes[3].offset = 36
        vdesc.attributes[3].bufferIndex = 0
        vdesc.attributes[4].format = .float
        vdesc.attributes[4].offset = 40
        vdesc.attributes[4].bufferIndex = 0
        vdesc.layouts[0].stride = MemoryLayout<MetalStrokeVertex>.stride
        desc.vertexDescriptor = vdesc

        guard let state = try? device.makeRenderPipelineState(descriptor: desc) else { return }
        self.pipelineState = state

        // Dedicated highlighter blend pipeline (max alpha blend preserves legibility behind opaque ink).
        let hiDesc = desc.copy() as! MTLRenderPipelineDescriptor
        hiDesc.colorAttachments[0].rgbBlendOperation = .max
        hiDesc.colorAttachments[0].alphaBlendOperation = .max
        hiDesc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        hiDesc.colorAttachments[0].destinationRGBBlendFactor = .destinationAlpha
        hiDesc.colorAttachments[0].sourceAlphaBlendFactor = .sourceAlpha
        hiDesc.colorAttachments[0].destinationAlphaBlendFactor = .one
        self.highlighterPipelineState = try? device.makeRenderPipelineState(descriptor: hiDesc)

        let ml = CAMetalLayer()
        ml.device = device
        ml.pixelFormat = .bgra8Unorm
        ml.framebufferOnly = true
        ml.isOpaque = false
        ml.backgroundColor = UIColor.clear.cgColor
        ml.contentsScale = window?.screen.scale ?? 2.0
        layer.addSublayer(ml)
        self.metalLayer = ml
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            applyPreferredFrameRate()
        }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        if let ml = metalLayer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            ml.frame = bounds
            let scale = window?.screen.scale ?? 2.0
            ml.contentsScale = scale
            ml.drawableSize = CGSize(width: max(1, bounds.width * scale), height: max(1, bounds.height * scale))
            CATransaction.commit()
        }
        renderFrame()
    }

    public var metalDeviceName: String {
        isUsingMetalGPU ? (activeDevice?.name ?? "Metal GPU") : "CoreGraphics Fallback"
    }

    public func applyPreferredFrameRate() {
        let fps = fpsController.preferredFPS(
            mode: batterySaverMode,
            isLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
            thermalState: ProcessInfo.processInfo.thermalState
        )
        let targetScale: CGFloat = fps == 60 ? min(window?.screen.scale ?? 2.0, 2.0) : (window?.screen.scale ?? 2.0)
        contentScaleFactor = targetScale
        if let ml = metalLayer {
            ml.contentsScale = targetScale
            ml.drawableSize = CGSize(width: max(1, bounds.width * targetScale), height: max(1, bounds.height * targetScale))
        }
        renderFrame()
    }

    public func loadStrokes(_ strokes: [VectorStroke]) {
        committedStrokes = strokes
        redoStrokes.removeAll()
        undoFloorCount = 0
        rebuildSpatialIndex()
        renderFrame()
    }

    public func clearUndoRedo() {
        redoStrokes.removeAll()
        undoFloorCount = committedStrokes.count
    }

    private func rebuildSpatialIndex() {
        spatialIndex = SpatialQuadTree<Int>()
        for (idx, s) in committedStrokes.enumerated() where !s.tombstone {
            spatialIndex.insert(id: s.id, bounds: s.bounds, item: idx)
        }
    }

    @discardableResult
    public func undoLastStroke() -> VectorStroke? {
        guard committedStrokes.count > undoFloorCount else { return nil }
        let removed = committedStrokes.removeLast()
        redoStrokes.append(removed)
        spatialIndex.remove(id: removed.id)
        onStrokesChanged?(committedStrokes)
        renderFrame()
        return removed
    }

    @discardableResult
    public func redoLastStroke() -> VectorStroke? {
        guard let restored = redoStrokes.popLast() else { return nil }
        let idx = committedStrokes.count
        committedStrokes.append(restored)
        spatialIndex.insert(id: restored.id, bounds: restored.bounds, item: idx)
        onStrokesChanged?(committedStrokes)
        renderFrame()
        return restored
    }

    private func renderFrame() {
        if isUsingMetalGPU {
            renderMetal()
        } else {
            setNeedsDisplay()
        }
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = acceptedTouch(from: touches) else { return }
        filter2D = OneEuroFilter2D(stabilization: activePreset.stabilization)
        activeSamples.removeAll(keepingCapacity: true)
        predictedSamples.removeAll(keepingCapacity: true)
        captureSamples(from: touch, event: event)
        renderFrame()
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = acceptedTouch(from: touches) else { return }
        predictedSamples.removeAll(keepingCapacity: true)
        captureSamples(from: touch, event: event)
        renderFrame()
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = acceptedTouch(from: touches) else { return }
        predictedSamples.removeAll(keepingCapacity: true)
        captureSamples(from: touch, event: event)

        let stroke = VectorStroke(
            tool: activePreset.tool,
            color: NFColor(hex: activePreset.colorHex, alpha: activePreset.opacity),
            baseWidth: activePreset.widthPt,
            opacity: activePreset.opacity,
            points: activeSamples
        )
        activeSamples.removeAll()
        if !stroke.points.isEmpty {
            redoStrokes.removeAll()
            let idx = committedStrokes.count
            committedStrokes.append(stroke)
            spatialIndex.insert(id: stroke.id, bounds: stroke.bounds, item: idx)
            onStrokeCommitted?(stroke)
            onStrokesChanged?(committedStrokes)
        }
        renderFrame()
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        activeSamples.removeAll()
        predictedSamples.removeAll()
        renderFrame()
    }

    public override func touchesEstimatedPropertiesUpdated(_ touches: Set<UITouch>) {
        // Late property patching 1-2 frames after hardware delivery.
        var patched = false
        for touch in touches {
            if let num = touch.estimationUpdateIndex {
                let maxForce = max(touch.maximumPossibleForce, 0.001)
                var roll: Double = 0
                if #available(iOS 17.5, *) {
                    roll = Double(touch.rollAngle)
                }
                if patcher.patch(
                    samples: &activeSamples,
                    updateIndex: num.intValue,
                    force: Double(touch.force / maxForce),
                    altitudeAngle: Double(touch.altitudeAngle),
                    azimuthAngle: Double(touch.azimuthAngle(in: self)),
                    rollAngle: roll
                ) {
                    patched = true
                }
            }
        }
        if patched { renderFrame() }
    }

    @objc private func handleHover(_ recognizer: UIHoverGestureRecognizer) {
        let loc = recognizer.location(in: self)
        let alt = recognizer.altitudeAngle
        var roll: CGFloat = 0
        if #available(iOS 17.5, *) {
            roll = recognizer.rollAngle
        }
        onPencilProHover?(loc, alt, roll)
    }

    private func acceptedTouch(from touches: Set<UITouch>) -> UITouch? {
        if let pencil = touches.first(where: { $0.type == .pencil }) {
            return pencil
        }
        if allowsFingerDrawing {
            return touches.first
        }
        return nil
    }

    private func captureSamples(from touch: UITouch, event: UIEvent?) {
        let coalesced = event?.coalescedTouches(for: touch) ?? [touch]
        for t in coalesced {
            let loc = t.preciseLocation(in: self)
            let maxForce = max(t.maximumPossibleForce, 0.001)
            let normalizedForce = t.type == .pencil ? Double(t.force / maxForce) : 0.5
            var roll: Double = 0
            if #available(iOS 17.5, *) {
                roll = Double(t.rollAngle)
            }
            let raw = StrokeSample(
                x: Double(loc.x),
                y: Double(loc.y),
                timestamp: t.timestamp,
                force: normalizedForce,
                altitudeAngle: Double(t.altitudeAngle),
                azimuthAngle: Double(t.azimuthAngle(in: self)),
                rollAngle: roll,
                estimationUpdateIndex: t.estimationUpdateIndex?.intValue,
                isPredicted: false
            )
            let smoothed = filter2D.filter(raw, enabled: activePreset.stabilization > 0.01)
            activeSamples.append(smoothed)
        }

        if let predicted = event?.predictedTouches(for: touch) {
            for t in predicted {
                let loc = t.preciseLocation(in: self)
                predictedSamples.append(
                    StrokeSample(
                        x: Double(loc.x),
                        y: Double(loc.y),
                        timestamp: t.timestamp,
                        force: activeSamples.last?.force ?? 0.5,
                        isPredicted: true
                    )
                )
            }
        }
    }

    private func renderMetal() {
        guard let ml = metalLayer,
              let queue = commandQueue,
              let pipeline = pipelineState,
              let device = activeDevice,
              bounds.width > 1, bounds.height > 1,
              let drawable = ml.nextDrawable() else { return }

        var highlighterVertices: [MetalStrokeVertex] = []
        var inkVertices: [MetalStrokeVertex] = []
        let query = NFRect(x: 0, y: 0, width: bounds.width, height: bounds.height)
        let visibleIndices = spatialIndex.query(rect: query).map(\.item).sorted()

        for idx in visibleIndices where idx < committedStrokes.count {
            let s = committedStrokes[idx]
            if s.tool.isHighlighter && !s.tombstone { appendRibbonVertices(for: s, into: &highlighterVertices) }
        }
        for idx in visibleIndices where idx < committedStrokes.count {
            let s = committedStrokes[idx]
            if !s.tool.isHighlighter && !s.tombstone { appendRibbonVertices(for: s, into: &inkVertices) }
        }
        if !activeSamples.isEmpty {
            let preview = VectorStroke(
                tool: activePreset.tool,
                color: NFColor(hex: activePreset.colorHex, alpha: activePreset.opacity),
                baseWidth: activePreset.widthPt,
                opacity: activePreset.opacity,
                points: (activeSamples + predictedSamples).map { var c = $0; c.isPredicted = false; return c }
            )
            if preview.tool.isHighlighter {
                appendRibbonVertices(for: preview, into: &highlighterVertices)
            } else {
                appendRibbonVertices(for: preview, into: &inkVertices)
            }
        }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)

        guard let cmd = queue.makeCommandBuffer(),
              let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else { return }

        let w = Float(bounds.width), h = Float(bounds.height)
        let ortho = simd_float4x4(columns: (
            SIMD4<Float>(2.0 / w, 0, 0, 0),
            SIMD4<Float>(0, -2.0 / h, 0, 0),
            SIMD4<Float>(0, 0, 1, 0),
            SIMD4<Float>(-1, 1, 0, 1)
        ))
        var uniforms = MetalInkUniforms(
            viewProjection: ortho,
            darkPaperEnabled: isDarkPaperInverted ? 1.0 : 0.0,
            time: Float(CACurrentMediaTime() - startTime),
            pixelScale: Float(ml.contentsScale)
        )

        if !highlighterVertices.isEmpty,
           let hiBuf = device.makeBuffer(bytes: highlighterVertices, length: highlighterVertices.count * MemoryLayout<MetalStrokeVertex>.stride, options: .storageModeShared) {
            enc.setRenderPipelineState(highlighterPipelineState ?? pipeline)
            enc.setVertexBuffer(hiBuf, offset: 0, index: 0)
            enc.setVertexBytes(&uniforms, length: MemoryLayout<MetalInkUniforms>.stride, index: 1)
            enc.setFragmentBytes(&uniforms, length: MemoryLayout<MetalInkUniforms>.stride, index: 1)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: highlighterVertices.count)
        }
        if !inkVertices.isEmpty,
           let inkBuf = device.makeBuffer(bytes: inkVertices, length: inkVertices.count * MemoryLayout<MetalStrokeVertex>.stride, options: .storageModeShared) {
            enc.setRenderPipelineState(pipeline)
            enc.setVertexBuffer(inkBuf, offset: 0, index: 0)
            enc.setVertexBytes(&uniforms, length: MemoryLayout<MetalInkUniforms>.stride, index: 1)
            enc.setFragmentBytes(&uniforms, length: MemoryLayout<MetalInkUniforms>.stride, index: 1)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: inkVertices.count)
        }
        enc.endEncoding()
        cmd.present(drawable)
        cmd.commit()
    }

    private func appendRibbonVertices(for stroke: VectorStroke, into vertices: inout [MetalStrokeVertex]) {
        guard !stroke.points.isEmpty else { return }
        let nfPts = stroke.points.map { NFPoint(x: $0.x, y: $0.y) }
        let segments = CatmullRomSpline.fitCubicBeziers(points: nfPts)
        var poly: [NFPoint] = []
        var pressures: [Double] = []
        for (segIdx, seg) in segments.enumerated() {
            let pA = stroke.points[min(segIdx, stroke.points.count - 1)].force
            let pB = stroke.points[min(segIdx + 1, stroke.points.count - 1)].force
            for step in 0...4 {
                let t = Double(step) / 4.0
                poly.append(seg.evaluate(t: t))
                pressures.append(pA + (pB - pA) * t)
            }
        }
        guard poly.count >= 2 else { return }
        let baseHalfW = Float(max(0.75, stroke.baseWidth * 0.5))
        let baseAlpha = stroke.tool.isHighlighter ? min(stroke.color.a * stroke.opacity, 0.40) : stroke.color.a * stroke.opacity
        let col = SIMD4<Float>(Float(stroke.color.r), Float(stroke.color.g), Float(stroke.color.b), Float(baseAlpha))
        var flagBits = 0
        if stroke.tool.isHighlighter { flagBits |= 1 }
        if stroke.tool.isPencilLike { flagBits |= 2 }
        if stroke.tool == .neon { flagBits |= 4 }
        let flags = Float(flagBits)

        let dashOn = Float(max(stroke.baseWidth * 3.0, 6.0))
        let dashPeriod = dashOn + Float(max(stroke.baseWidth * 2.2, 4.5))
        var arcDist: Float = 0

        for i in 0..<(poly.count - 1) {
            let a = poly[i], b = poly[i + 1]
            let dx = Float(b.x - a.x), dy = Float(b.y - a.y)
            let len = hypot(dx, dy)
            guard len > 0.0001 else { continue }
            defer { arcDist += len }
            if stroke.tool == .dashed && (arcDist.truncatingRemainder(dividingBy: dashPeriod)) > dashOn {
                continue
            }
            let prA = Float(min(max(pressures[i], 0.05), 1.0))
            let prB = Float(min(max(pressures[i + 1], 0.05), 1.0))
            let wA: Float = stroke.tool.isHighlighter ? baseHalfW : baseHalfW * (0.55 + prA * 0.90)
            let wB: Float = stroke.tool.isHighlighter ? baseHalfW : baseHalfW * (0.55 + prB * 0.90)
            let ux = -dy / len, uy = dx / len
            let p0L = MetalStrokeVertex(position: SIMD2(Float(a.x) + ux * wA, Float(a.y) + uy * wA), color: col, edgeDist: -1, pressure: prA, flags: flags)
            let p0R = MetalStrokeVertex(position: SIMD2(Float(a.x) - ux * wA, Float(a.y) - uy * wA), color: col, edgeDist: 1, pressure: prA, flags: flags)
            let p1L = MetalStrokeVertex(position: SIMD2(Float(b.x) + ux * wB, Float(b.y) + uy * wB), color: col, edgeDist: -1, pressure: prB, flags: flags)
            let p1R = MetalStrokeVertex(position: SIMD2(Float(b.x) - ux * wB, Float(b.y) - uy * wB), color: col, edgeDist: 1, pressure: prB, flags: flags)
            vertices.append(contentsOf: [p0L, p0R, p1L, p1L, p0R, p1R])
        }
    }

    public override func draw(_ rect: CGRect) {
        if isUsingMetalGPU { return }
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let query = NFRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height)
        let visibleIndices = spatialIndex.query(rect: query).map(\.item).sorted()

        // Sub-layer 1: Highlighters behind opaque ink
        for idx in visibleIndices where idx < committedStrokes.count {
            let stroke = committedStrokes[idx]
            if stroke.tool.isHighlighter && !stroke.tombstone {
                drawStroke(stroke, in: ctx)
            }
        }
        // Sub-layer 2: Opaque ink strokes
        for idx in visibleIndices where idx < committedStrokes.count {
            let stroke = committedStrokes[idx]
            if !stroke.tool.isHighlighter && !stroke.tombstone {
                drawStroke(stroke, in: ctx)
            }
        }
        // Active in-flight + predicted overlay
        if !activeSamples.isEmpty {
            let combined = activeSamples + predictedSamples
            let preview = VectorStroke(
                tool: activePreset.tool,
                color: NFColor(hex: activePreset.colorHex, alpha: activePreset.opacity),
                baseWidth: activePreset.widthPt,
                opacity: activePreset.opacity,
                points: combined.map { s in
                    var c = s; c.isPredicted = false; return c
                }
            )
            drawStroke(preview, in: ctx)
        }
    }

    private func drawStroke(_ stroke: VectorStroke, in ctx: CGContext) {
        guard !stroke.points.isEmpty else { return }
        let displayColor = isDarkPaperInverted
            ? stroke.color.invertedForDarkPaper(isHighlighter: stroke.tool.isHighlighter)
            : stroke.color
        let uiColor = UIColor(
            red: displayColor.r,
            green: displayColor.g,
            blue: displayColor.b,
            alpha: displayColor.a * stroke.opacity
        )

        ctx.saveGState()
        if stroke.tool.isHighlighter {
            ctx.setBlendMode(isDarkPaperInverted ? .screen : .multiply)
        }
        ctx.setLineCap(stroke.tool.isHighlighter ? .square : .round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(uiColor.cgColor)
        if stroke.tool == .dashed {
            ctx.setLineDash(phase: 0, lengths: [stroke.baseWidth * 3.0, stroke.baseWidth * 2.2])
        }

        let nfPts = stroke.points.map { NFPoint(x: $0.x, y: $0.y) }
        let segments = CatmullRomSpline.fitCubicBeziers(points: nfPts)
        guard let first = segments.first else { ctx.restoreGState(); return }

        ctx.setLineWidth(stroke.baseWidth)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: first.p0.x, y: first.p0.y))
        for seg in segments {
            ctx.addCurve(
                to: CGPoint(x: seg.p3.x, y: seg.p3.y),
                control1: CGPoint(x: seg.c1.x, y: seg.c1.y),
                control2: CGPoint(x: seg.c2.x, y: seg.c2.y)
            )
        }
        ctx.strokePath()
        ctx.restoreGState()
    }
}
#endif
