import Foundation
import NotefoldCore

// MARK: - Ink Tool System (All 14 instruments + active utility tools per §2.2)

public enum InkEngineBackend: String, CaseIterable, Codable, Sendable, Identifiable {
    case pencilKit = "PencilKit (P0–P2 Default)"
    case metal3 = "Custom Metal 3 (Phase 3)"

    public var id: String { rawValue }
}

public enum InkToolKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case ballpoint
    case gel
    case fountain
    case graphitePencil
    case mechanicalPencil
    case smartHighlighter
    case softHighlighter
    case calligraphyBrush
    case fineliner
    case marker
    case crayon
    case watercolor
    case dashed
    case neon
    case laserPointer

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .ballpoint: return "Ballpoint"
        case .gel: return "Gel / Monoline"
        case .fountain: return "Fountain"
        case .graphitePencil: return "Shading Pencil"
        case .mechanicalPencil: return "Mech Pencil"
        case .smartHighlighter: return "Highlighter"
        case .softHighlighter: return "Soft Highlighter"
        case .calligraphyBrush: return "Brush Pen"
        case .fineliner: return "Fineliner"
        case .marker: return "Marker"
        case .crayon: return "Crayon"
        case .watercolor: return "Watercolor"
        case .dashed: return "Dashed"
        case .neon: return "Neon Glow"
        case .laserPointer: return "Laser Pointer"
        }
    }

    public var isHighlighter: Bool {
        self == .smartHighlighter || self == .softHighlighter
    }

    public var isEphemeral: Bool {
        self == .laserPointer
    }

    public var isPencilLike: Bool {
        self == .graphitePencil || self == .mechanicalPencil || self == .crayon
    }

    public var assetIconName: String? {
        switch self {
        case .fountain: return "nf_fountain_pen"
        case .calligraphyBrush: return "nf_brush_pen"
        case .graphitePencil, .mechanicalPencil: return "nf_graphite_pencil"
        case .smartHighlighter, .softHighlighter: return "nf_chisel_highlighter"
        default: return nil
        }
    }
}

public enum ActiveCanvasTool: String, CaseIterable, Codable, Sendable, Identifiable {
    case ink
    case eraser
    case lasso
    case tape
    case stickyNote
    case ruler
    case textBox
    case shape
    case stamp

    public var id: String { rawValue }
}

public enum EraserMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case wholeStroke = "Stroke"
    case partial = "Pixel"
    case object = "Object"
    case lassoDelete = "Lasso Delete"

    public var id: String { rawValue }
}

public enum EraserFilter: String, CaseIterable, Codable, Sendable, Identifiable {
    case all = "All"
    case highlighterOnly = "Highlighter Only"
    case pencilOnly = "Pencil Only"
    case inkOnly = "Ink Only"
    case keepShapes = "Keep Shapes"

    public var id: String { rawValue }
}

public enum TipStyle: String, Codable, Sendable {
    case round
    case flatChisel
}

public struct PenPreset: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var name: String
    public var tool: InkToolKind
    public var widthPt: Double
    public var opacity: Double
    public var colorHex: String
    public var pressureSensitivity: Bool
    public var pressureCurveExponent: Double
    public var tiltResponse: Double
    public var barrelRollEnabled: Bool
    /// Stabilization slider [0.0, 1.0] driving 1-Euro Filter in Metal 3 engine.
    public var stabilization: Double
    public var tipStyle: TipStyle
    public var taperStart: Double
    public var taperEnd: Double
    public var isPinned: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        tool: InkToolKind,
        widthPt: Double = 2.5,
        opacity: Double = 1.0,
        colorHex: String = "#0F172A",
        pressureSensitivity: Bool = true,
        pressureCurveExponent: Double = 1.0,
        tiltResponse: Double = 0.5,
        barrelRollEnabled: Bool = true,
        stabilization: Double = 0.25,
        tipStyle: TipStyle = .round,
        taperStart: Double = 0.15,
        taperEnd: Double = 0.2,
        isPinned: Bool = true
    ) {
        self.id = id
        self.name = name
        self.tool = tool
        self.widthPt = min(max(widthPt, 0.1), 20.0)
        self.opacity = min(max(opacity, 0.05), 1.0)
        self.colorHex = colorHex
        self.pressureSensitivity = pressureSensitivity
        self.pressureCurveExponent = min(max(pressureCurveExponent, 0.3), 3.0)
        self.tiltResponse = min(max(tiltResponse, 0), 1)
        self.barrelRollEnabled = barrelRollEnabled
        self.stabilization = min(max(stabilization, 0), 1)
        self.tipStyle = tipStyle
        self.taperStart = min(max(taperStart, 0), 1)
        self.taperEnd = min(max(taperEnd, 0), 1)
        self.isPinned = isPinned
    }

    /// 12 reorderable quick-access slots mirroring §2.2.
    public static let defaultSlots: [PenPreset] = [
        PenPreset(name: "Daily Fountain", tool: .fountain, widthPt: 2.2, colorHex: "#0F172A", stabilization: 0.22, tipStyle: .flatChisel),
        PenPreset(name: "Navy Ballpoint", tool: .ballpoint, widthPt: 1.8, colorHex: "#1D1B4B", stabilization: 0.15),
        PenPreset(name: "Royal Gel", tool: .gel, widthPt: 2.0, colorHex: "#2563EB", pressureSensitivity: false, stabilization: 0.10),
        PenPreset(name: "Brush Callig", tool: .calligraphyBrush, widthPt: 4.5, colorHex: "#6D28D9", stabilization: 0.35, tipStyle: .flatChisel),
        PenPreset(name: "2B Graphite", tool: .graphitePencil, widthPt: 3.0, opacity: 0.85, colorHex: "#334155", tiltResponse: 0.9),
        PenPreset(name: "Yellow Chisel", tool: .smartHighlighter, widthPt: 16.0, opacity: 0.38, colorHex: "#FDE047", pressureSensitivity: false, tipStyle: .flatChisel),
        PenPreset(name: "Mint Chisel", tool: .smartHighlighter, widthPt: 16.0, opacity: 0.38, colorHex: "#6EE7B7", pressureSensitivity: false, tipStyle: .flatChisel),
        PenPreset(name: "Tech Fineliner", tool: .fineliner, widthPt: 1.0, colorHex: "#0E7490", pressureSensitivity: false, stabilization: 0.12),
        PenPreset(name: "Crimson Grade", tool: .ballpoint, widthPt: 2.2, colorHex: "#DC2626", stabilization: 0.15),
        PenPreset(name: "0.5 Mech", tool: .mechanicalPencil, widthPt: 0.8, opacity: 0.9, colorHex: "#475569", pressureSensitivity: false),
        PenPreset(name: "Dashed Guide", tool: .dashed, widthPt: 1.5, colorHex: "#2563EB", pressureSensitivity: false),
        PenPreset(name: "Laser", tool: .laserPointer, widthPt: 8.0, opacity: 0.95, colorHex: "#DC2626", pressureSensitivity: false, isPinned: false),
    ]
}

// MARK: - Touch Sample & Vector Stroke Models

public struct StrokeSample: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var timestamp: Double
    public var force: Double
    public var altitudeAngle: Double
    public var azimuthAngle: Double
    public var rollAngle: Double
    public var estimationUpdateIndex: Int?
    public var isPredicted: Bool

    public init(
        x: Double,
        y: Double,
        timestamp: Double,
        force: Double = 0.5,
        altitudeAngle: Double = Double.pi / 2,
        azimuthAngle: Double = 0,
        rollAngle: Double = 0,
        estimationUpdateIndex: Int? = nil,
        isPredicted: Bool = false
    ) {
        self.x = x
        self.y = y
        self.timestamp = timestamp
        self.force = force
        self.altitudeAngle = altitudeAngle
        self.azimuthAngle = azimuthAngle
        self.rollAngle = rollAngle
        self.estimationUpdateIndex = estimationUpdateIndex
        self.isPredicted = isPredicted
    }

    public var isFinite: Bool {
        x.isFinite && y.isFinite && timestamp.isFinite && force.isFinite && altitudeAngle.isFinite && azimuthAngle.isFinite && rollAngle.isFinite
    }
}

public struct CubicBezierSegment: Codable, Sendable, Equatable {
    public let p0: NFPoint
    public let c1: NFPoint
    public let c2: NFPoint
    public let p3: NFPoint

    public init(p0: NFPoint, c1: NFPoint, c2: NFPoint, p3: NFPoint) {
        self.p0 = p0
        self.c1 = c1
        self.c2 = c2
        self.p3 = p3
    }

    public func evaluate(t: Double) -> NFPoint {
        let u = 1.0 - t
        let tt = t * t
        let uu = u * u
        let uuu = uu * u
        let ttt = tt * t
        return NFPoint(
            x: uuu * p0.x + 3 * uu * t * c1.x + 3 * u * tt * c2.x + ttt * p3.x,
            y: uuu * p0.y + 3 * uu * t * c1.y + 3 * u * tt * c2.y + ttt * p3.y
        )
    }
}

public struct VectorStroke: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var layerID: UUID?
    public var tool: InkToolKind
    public var color: NFColor
    public var baseWidth: Double
    public var opacity: Double
    public var points: [StrokeSample]
    public var bounds: NFRect
    public var isShape: Bool
    public var createdAt: Date
    public var modifiedAt: Date
    public var audioOffsetSeconds: Double?
    public var tombstone: Bool
    public var clock: HybridLogicalClock?

    public init(
        id: UUID = UUID(),
        layerID: UUID? = nil,
        tool: InkToolKind = .ballpoint,
        color: NFColor = .inkBlack,
        baseWidth: Double = 2.2,
        opacity: Double = 1.0,
        points: [StrokeSample],
        isShape: Bool = false,
        createdAt: Date = Date(),
        modifiedAt: Date = Date(),
        audioOffsetSeconds: Double? = nil,
        tombstone: Bool = false,
        clock: HybridLogicalClock? = nil
    ) {
        self.id = id
        self.layerID = layerID
        self.tool = tool
        self.color = color
        self.baseWidth = baseWidth
        self.opacity = opacity
        // Never persist predicted samples.
        let committed = points.filter { !$0.isPredicted && $0.isFinite }
        self.points = committed
        self.bounds = Self.computeBounds(points: committed, padding: max(baseWidth * 2.0, 2.0))
        self.isShape = isShape
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.audioOffsetSeconds = audioOffsetSeconds
        self.tombstone = tombstone
        self.clock = clock
    }

    public static func computeBounds(points: [StrokeSample], padding: Double) -> NFRect {
        guard let first = points.first else { return .zero }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for p in points.dropFirst() {
            if p.x < minX { minX = p.x }
            if p.x > maxX { maxX = p.x }
            if p.y < minY { minY = p.y }
            if p.y > maxY { maxY = p.y }
        }
        return NFRect(
            x: minX - padding,
            y: minY - padding,
            width: (maxX - minX) + padding * 2,
            height: (maxY - minY) + padding * 2
        )
    }

    public func matchesEraserFilter(_ filter: EraserFilter) -> Bool {
        switch filter {
        case .all: return true
        case .highlighterOnly: return tool.isHighlighter
        case .pencilOnly: return tool.isPencilLike
        case .inkOnly: return !tool.isHighlighter && !tool.isPencilLike
        case .keepShapes: return !isShape
        }
    }
}

// MARK: - InkEngine Protocol (Phase 0-2 PencilKit, Phase 3 Metal 3)

public protocol InkEngineProtocol: Sendable {
    var backend: InkEngineBackend { get }
    var supportsStabilization: Bool { get }
    var supportsPartialEraser: Bool { get }
    var supportsBarrelRoll: Bool { get }
    var targetFrameRate: Int { get }
}

// MARK: - Dynamic 120Hz / 60Hz Battery Saver Controller (ST-13)

public struct FrameRateController: Sendable {
    public init() {}

    public func preferredFPS(
        mode: BatterySaverMode,
        isLowPowerMode: Bool,
        thermalState: ProcessInfo.ThermalState
    ) -> Int {
        switch mode {
        case .saver60Hz:
            return 60
        case .performance:
            // Protect hardware if critical thermal throttling occurs.
            return thermalState == .critical ? 60 : 120
        case .adaptive:
            if isLowPowerMode { return 60 }
            switch thermalState {
            case .serious, .critical:
                return 60
            default:
                return 120
            }
        }
    }
}
