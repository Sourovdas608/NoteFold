import Foundation

// MARK: - Schema Version

public enum NotefoldSchemaVersion {
    public static let current: Int = 1
    public static let minimumSupported: Int = 1

    public static func isSupported(_ version: Int) -> Bool {
        version >= minimumSupported && version <= current
    }
}

// MARK: - Geometry & Color (Platform-Neutral, Sendable)

public struct NFPoint: Codable, Sendable, Equatable, Hashable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = NFPoint(x: 0, y: 0)

    public func distance(to other: NFPoint) -> Double {
        hypot(x - other.x, y - other.y)
    }

    public var isFinite: Bool { x.isFinite && y.isFinite }
}

public struct NFSize: Codable, Sendable, Equatable, Hashable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public static let a4Portrait = NFSize(width: 595.28, height: 841.89)
    public static let a4Landscape = NFSize(width: 841.89, height: 595.28)
    public static let a5Portrait = NFSize(width: 419.53, height: 595.28)
    public static let usLetterPortrait = NFSize(width: 612, height: 792)
    public static let legalPortrait = NFSize(width: 612, height: 1008)
    public static let b5Portrait = NFSize(width: 498.9, height: 708.66)
    public static let whiteboardTile = NFSize(width: 4096, height: 4096)
}

public struct NFRect: Codable, Sendable, Equatable, Hashable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public static let zero = NFRect(x: 0, y: 0, width: 0, height: 0)

    public var minX: Double { x }
    public var minY: Double { y }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var midX: Double { x + width * 0.5 }
    public var midY: Double { y + height * 0.5 }
    public var isEmpty: Bool { width <= 0 || height <= 0 }

    public func contains(_ p: NFPoint) -> Bool {
        p.x >= minX && p.x <= maxX && p.y >= minY && p.y <= maxY
    }

    public func intersects(_ other: NFRect) -> Bool {
        minX < other.maxX && maxX > other.minX && minY < other.maxY && maxY > other.minY
    }

    public func union(_ other: NFRect) -> NFRect {
        if isEmpty { return other }
        if other.isEmpty { return self }
        let nx = min(minX, other.minX)
        let ny = min(minY, other.minY)
        return NFRect(x: nx, y: ny, width: max(maxX, other.maxX) - nx, height: max(maxY, other.maxY) - ny)
    }

    public func insetBy(dx: Double, dy: Double) -> NFRect {
        NFRect(x: x + dx, y: y + dy, width: max(0, width - 2 * dx), height: max(0, height - 2 * dy))
    }

    public func expanded(by margin: Double) -> NFRect {
        NFRect(x: x - margin, y: y - margin, width: width + 2 * margin, height: height + 2 * margin)
    }
}

public struct NFColor: Codable, Sendable, Equatable, Hashable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = min(max(r, 0), 1)
        self.g = min(max(g, 0), 1)
        self.b = min(max(b, 0), 1)
        self.a = min(max(a, 0), 1)
    }

    public init(hex: String, alpha: Double = 1.0) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        if cleaned.count == 6 {
            self.init(
                r: Double((value >> 16) & 0xFF) / 255.0,
                g: Double((value >> 8) & 0xFF) / 255.0,
                b: Double(value & 0xFF) / 255.0,
                a: alpha
            )
        } else if cleaned.count == 8 {
            self.init(
                r: Double((value >> 24) & 0xFF) / 255.0,
                g: Double((value >> 16) & 0xFF) / 255.0,
                b: Double((value >> 8) & 0xFF) / 255.0,
                a: Double(value & 0xFF) / 255.0
            )
        } else {
            self.init(r: 0.06, g: 0.09, b: 0.16, a: alpha)
        }
    }

    public var hexString: String {
        String(
            format: "#%02X%02X%02X",
            Int((r * 255.0).rounded()),
            Int((g * 255.0).rounded()),
            Int((b * 255.0).rounded())
        )
    }

    /// WCAG 2.1 relative luminance.
    public var relativeLuminance: Double {
        func linearize(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
    }

    /// WCAG 2.1 contrast ratio between self and another color.
    public func contrastRatio(against other: NFColor) -> Double {
        let l1 = relativeLuminance
        let l2 = other.relativeLuminance
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    /// Smart Paper Inversion render-time mapper (NEVER mutates stored stroke color).
    /// High-contrast dark ink maps to crisp off-white/ice-blue; highlighters shift to hue-preserving translucent tint.
    public func invertedForDarkPaper(isHighlighter: Bool = false) -> NFColor {
        if isHighlighter {
            // Preserve hue while muting brightness to 38% translucent overlay for sharp inverted white ink.
            return NFColor(r: r * 0.85, g: g * 0.80, b: b * 0.75, a: min(max(a, 0.35), 0.45))
        }
        let lum = relativeLuminance
        if lum < 0.08 {
            // Black / deep charcoal -> crisp off-white #F1F5F9
            return NFColor(r: 0.945, g: 0.961, b: 0.976, a: a)
        } else if lum < 0.25 && b > r + 0.12 {
            // Deep navy / cobalt -> soft ice-blue #93C5FD
            return NFColor(r: 0.576, g: 0.773, b: 0.992, a: a)
        } else if lum < 0.25 && g > r + 0.10 {
            // Dark teal / green -> soft mint-cyan #7DD3FC
            return NFColor(r: 0.490, g: 0.827, b: 0.988, a: a)
        } else if lum < 0.25 {
            // Lift dark crimson/amber/purple gently preserving hue
            return NFColor(r: min(1.0, r + 0.45), g: min(1.0, g + 0.42), b: min(1.0, b + 0.42), a: a)
        }
        return self
    }

    public static let inkBlack = NFColor(hex: "#0F172A")
    public static let inkNavy = NFColor(hex: "#1D1B4B")
    public static let inkRoyalBlue = NFColor(hex: "#2563EB")
    public static let inkTeal = NFColor(hex: "#0E7490")
    public static let inkViolet = NFColor(hex: "#6D28D9")
    public static let inkEmerald = NFColor(hex: "#1E6B47")
    public static let inkCrimson = NFColor(hex: "#DC2626")
    public static let highlightYellow = NFColor(hex: "#FDE047", alpha: 0.38)
    public static let highlightMint = NFColor(hex: "#6EE7B7", alpha: 0.38)
    public static let highlightSky = NFColor(hex: "#7DD3FC", alpha: 0.38)
    public static let highlightLavender = NFColor(hex: "#C4B5FD", alpha: 0.38)
}

// MARK: - Hybrid Logical Clock (HLC) for Clock-Skew Safe Sync

public struct HybridLogicalClock: Codable, Sendable, Equatable, Hashable, Comparable {
    public var physicalMs: Int64
    public var logical: UInt32
    public var nodeID: String

    public init(physicalMs: Int64, logical: UInt32 = 0, nodeID: String) {
        self.physicalMs = physicalMs
        self.logical = logical
        self.nodeID = nodeID
    }

    public static func < (lhs: HybridLogicalClock, rhs: HybridLogicalClock) -> Bool {
        if lhs.physicalMs != rhs.physicalMs { return lhs.physicalMs < rhs.physicalMs }
        if lhs.logical != rhs.logical { return lhs.logical < rhs.logical }
        return lhs.nodeID < rhs.nodeID
    }

    public mutating func tick(nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> HybridLogicalClock {
        if nowMs > physicalMs {
            physicalMs = nowMs
            logical = 0
        } else {
            logical &+= 1
        }
        return self
    }

    public mutating func receive(_ remote: HybridLogicalClock, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> HybridLogicalClock {
        let maxPhys = max(nowMs, max(physicalMs, remote.physicalMs))
        if maxPhys == physicalMs && maxPhys == remote.physicalMs {
            logical = max(logical, remote.logical) &+ 1
        } else if maxPhys == physicalMs {
            logical &+= 1
        } else if maxPhys == remote.physicalMs {
            logical = remote.logical &+ 1
        } else {
            logical = 0
        }
        physicalMs = maxPhys
        return self
    }
}
