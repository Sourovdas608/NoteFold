import Foundation
import NotefoldCore
#if canImport(PencilKit) && canImport(UIKit)
import PencilKit
import UIKit

/// Phase 0–2 PencilKit backend behind InkEngineProtocol.
public struct PencilKitEngineDescriptor: InkEngineProtocol {
    public let backend: InkEngineBackend = .pencilKit
    public let supportsStabilization: Bool = false
    public let supportsPartialEraser: Bool = true
    public let supportsBarrelRoll: Bool = true
    public let targetFrameRate: Int = 120

    public init() {}
}

public enum PencilKitToolFactory {
    public static func makePKTool(
        activeTool: ActiveCanvasTool,
        preset: PenPreset,
        eraserMode: EraserMode
    ) -> PKTool {
        if activeTool == .eraser {
            return PKEraserTool(eraserMode == .wholeStroke ? .vector : .bitmap)
        }
        if activeTool == .lasso {
            return PKLassoTool()
        }
        let nfColor = NFColor(hex: preset.colorHex, alpha: preset.opacity)
        let color = UIColor(red: nfColor.r, green: nfColor.g, blue: nfColor.b, alpha: nfColor.a)
        switch preset.tool {
        case .fountain, .calligraphyBrush:
            if #available(iOS 17.0, *) {
                return PKInkingTool(.fountainPen, color: color, width: CGFloat(preset.widthPt * 1.4))
            }
            return PKInkingTool(.pen, color: color, width: CGFloat(preset.widthPt))
        case .graphitePencil, .mechanicalPencil, .crayon:
            return PKInkingTool(.pencil, color: color, width: CGFloat(preset.widthPt))
        case .smartHighlighter, .softHighlighter, .marker:
            return PKInkingTool(.marker, color: color.withAlphaComponent(CGFloat(min(preset.opacity, 0.42))), width: CGFloat(preset.widthPt))
        case .gel, .fineliner:
            if #available(iOS 17.0, *) {
                return PKInkingTool(.monoline, color: color, width: CGFloat(preset.widthPt))
            }
            return PKInkingTool(.pen, color: color, width: CGFloat(preset.widthPt))
        default:
            return PKInkingTool(.pen, color: color, width: CGFloat(preset.widthPt))
        }
    }

    public static func serialize(drawing: PKDrawing) -> Data {
        drawing.dataRepresentation()
    }

    public static func deserialize(data: Data) -> PKDrawing {
        (try? PKDrawing(data: data)) ?? PKDrawing()
    }
}
#endif
