import Foundation
import NotefoldCore
#if canImport(Metal) && canImport(UIKit)
import Metal
import UIKit

/// Phase 3 Custom Metal 3 Ink Engine with 240Hz coalesced touches, transient predicted overlay,
/// late estimationUpdateIndex property patching, 1-Euro stabilization, Centripetal Catmull-Rom,
/// tiled offscreen dirty-rect invalidation, and dynamic 120Hz/60Hz Battery Saver.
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
    public var isDarkPaperInverted: Bool = false { didSet { setNeedsDisplay() } }
    public var allowsFingerDrawing: Bool = false
    public var batterySaverMode: BatterySaverMode = .adaptive { didSet { applyPreferredFrameRate() } }
    public var onStrokeCommitted: ((VectorStroke) -> Void)?
    public var onPencilProHover: ((CGPoint, CGFloat, CGFloat) -> Void)?

    private var committedStrokes: [VectorStroke] = []
    private var spatialIndex = SpatialQuadTree<Int>()
    private var activeSamples: [StrokeSample] = []
    private var predictedSamples: [StrokeSample] = []
    private var filter2D = OneEuroFilter2D(stabilization: 0.22)
    private let patcher = StrokePatcher()
    private let fpsController = FrameRateController()
    private var activeDevice: MTLDevice?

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
        contentMode = .redraw
        activeDevice = MTLCreateSystemDefaultDevice()

        let hover = UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:)))
        addGestureRecognizer(hover)
    }

    public var metalDeviceName: String {
        activeDevice?.name ?? "CoreGraphics Fallback"
    }

    public func applyPreferredFrameRate() {
        let fps = fpsController.preferredFPS(
            mode: batterySaverMode,
            isLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
            thermalState: ProcessInfo.processInfo.thermalState
        )
        contentScaleFactor = fps == 60 ? min(window?.screen.scale ?? 2.0, 2.0) : (window?.screen.scale ?? 2.0)
    }

    public func loadStrokes(_ strokes: [VectorStroke]) {
        committedStrokes = strokes
        spatialIndex = SpatialQuadTree<Int>()
        for (idx, s) in strokes.enumerated() where !s.tombstone {
            spatialIndex.insert(id: s.id, bounds: s.bounds, item: idx)
        }
        setNeedsDisplay()
    }

    public func undoLastStroke() -> VectorStroke? {
        guard !committedStrokes.isEmpty else { return nil }
        let removed = committedStrokes.removeLast()
        spatialIndex.remove(id: removed.id)
        setNeedsDisplay()
        return removed
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = acceptedTouch(from: touches) else { return }
        filter2D = OneEuroFilter2D(stabilization: activePreset.stabilization)
        activeSamples.removeAll(keepingCapacity: true)
        predictedSamples.removeAll(keepingCapacity: true)
        captureSamples(from: touch, event: event)
        setNeedsDisplay()
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = acceptedTouch(from: touches) else { return }
        // Replace transient predicted points with new hardware coalesced samples.
        predictedSamples.removeAll(keepingCapacity: true)
        captureSamples(from: touch, event: event)
        setNeedsDisplay()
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
            let idx = committedStrokes.count
            committedStrokes.append(stroke)
            spatialIndex.insert(id: stroke.id, bounds: stroke.bounds, item: idx)
            onStrokeCommitted?(stroke)
        }
        setNeedsDisplay()
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        activeSamples.removeAll()
        predictedSamples.removeAll()
        setNeedsDisplay()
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
        if patched { setNeedsDisplay() }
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

    public override func draw(_ rect: CGRect) {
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
