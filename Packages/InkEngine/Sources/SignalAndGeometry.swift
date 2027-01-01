import Foundation
import NotefoldCore

// MARK: - 1-Euro Adaptive Low-Pass Filter (Velocity-Adaptive Stabilization)

public struct OneEuroFilter: Sendable {
    private let minCutoff: Double
    private let beta: Double
    private let dCutoff: Double
    private var xPrev: Double?
    private var dxPrev: Double = 0
    private var tPrev: Double?

    public init(minCutoff: Double = 1.2, beta: Double = 0.04, dCutoff: Double = 1.0) {
        self.minCutoff = max(0.05, minCutoff)
        self.beta = max(0.0, beta)
        self.dCutoff = max(0.05, dCutoff)
    }

    public mutating func reset() {
        xPrev = nil
        dxPrev = 0
        tPrev = nil
    }

    public mutating func filter(value: Double, timestamp: Double) -> Double {
        guard value.isFinite, timestamp.isFinite else { return xPrev ?? 0 }
        guard let prevX = xPrev, let prevT = tPrev else {
            xPrev = value
            tPrev = timestamp
            dxPrev = 0
            return value
        }
        let dt = max(timestamp - prevT, 1.0 / 1000.0)
        let dx = (value - prevX) / dt
        let edx = lowPass(current: dx, previous: dxPrev, alpha: smoothingFactor(dt: dt, cutoff: dCutoff))
        let cutoff = minCutoff + beta * abs(edx)
        let filtered = lowPass(current: value, previous: prevX, alpha: smoothingFactor(dt: dt, cutoff: cutoff))
        xPrev = filtered
        dxPrev = edx
        tPrev = timestamp
        return filtered
    }

    private func smoothingFactor(dt: Double, cutoff: Double) -> Double {
        let r = 2.0 * Double.pi * cutoff * dt
        return r / (r + 1.0)
    }

    private func lowPass(current: Double, previous: Double, alpha: Double) -> Double {
        alpha * current + (1.0 - alpha) * previous
    }
}

public struct OneEuroFilter2D: Sendable {
    private var fx: OneEuroFilter
    private var fy: OneEuroFilter

    /// Maps stabilization slider [0.0, 1.0] to tuned 1-Euro parameters.
    public init(stabilization: Double) {
        let s = min(max(stabilization, 0), 1)
        // Lower minCutoff = smoother slow strokes; higher beta = crisp fast cursive response.
        let minCutoff = 4.0 - s * 3.4   // 4.0 (raw) -> 0.6 (very smooth)
        let beta = 0.08 - s * 0.06      // 0.08 -> 0.02
        self.fx = OneEuroFilter(minCutoff: minCutoff, beta: beta)
        self.fy = OneEuroFilter(minCutoff: minCutoff, beta: beta)
    }

    public mutating func filter(_ sample: StrokeSample, enabled: Bool) -> StrokeSample {
        guard enabled, sample.isFinite else { return sample }
        var copy = sample
        copy.x = fx.filter(value: sample.x, timestamp: sample.timestamp)
        copy.y = fy.filter(value: sample.y, timestamp: sample.timestamp)
        return copy
    }

    public mutating func reset() {
        fx.reset()
        fy.reset()
    }
}

// MARK: - Centripetal Catmull-Rom Spline with Cusp Detection -> Cubic Bézier

public enum CatmullRomSpline {
    /// Converts polyline points to C1-continuous cubic Bézier segments using centripetal parametrization (alpha = 0.5).
    /// Handles empty, single-tap, zero-length, duplicate, and NaN/Inf inputs cleanly.
    public static func fitCubicBeziers(
        points rawPoints: [NFPoint],
        cuspAngleRadians: Double = Double.pi * 0.48
    ) -> [CubicBezierSegment] {
        // Filter non-finite and consecutive duplicate points
        var pts: [NFPoint] = []
        pts.reserveCapacity(rawPoints.count)
        for p in rawPoints where p.isFinite {
            if let last = pts.last, last.distance(to: p) < 1e-4 { continue }
            pts.append(p)
        }
        guard pts.count >= 2 else {
            if let only = pts.first {
                return [CubicBezierSegment(p0: only, c1: only, c2: only, p3: only)]
            }
            return []
        }
        if pts.count == 2 {
            let p0 = pts[0], p3 = pts[1]
            let c1 = NFPoint(x: p0.x + (p3.x - p0.x) / 3.0, y: p0.y + (p3.y - p0.y) / 3.0)
            let c2 = NFPoint(x: p0.x + (p3.x - p0.x) * 2.0 / 3.0, y: p0.y + (p3.y - p0.y) * 2.0 / 3.0)
            return [CubicBezierSegment(p0: p0, c1: c1, c2: c2, p3: p3)]
        }

        // Virtual endpoints mirrored cleanly
        let firstMirror = NFPoint(x: 2 * pts[0].x - pts[1].x, y: 2 * pts[0].y - pts[1].y)
        let last = pts[pts.count - 1], prev = pts[pts.count - 2]
        let lastMirror = NFPoint(x: 2 * last.x - prev.x, y: 2 * last.y - prev.y)
        let ext = [firstMirror] + pts + [lastMirror]

        var segments: [CubicBezierSegment] = []
        segments.reserveCapacity(pts.count - 1)

        for i in 1..<(ext.count - 2) {
            let p0 = ext[i - 1], p1 = ext[i], p2 = ext[i + 1], p3 = ext[i + 2]

            // Cusp detection prevents overshooting sharp corners (e.g., 'M', 'W', 'V', triangles).
            let sharpStart = turnAngle(p0, p1, p2) > cuspAngleRadians
            let sharpEnd = turnAngle(p1, p2, p3) > cuspAngleRadians
            if sharpStart && sharpEnd {
                let c1 = NFPoint(x: p1.x + (p2.x - p1.x) / 3.0, y: p1.y + (p2.y - p1.y) / 3.0)
                let c2 = NFPoint(x: p1.x + (p2.x - p1.x) * 2.0 / 3.0, y: p1.y + (p2.y - p1.y) * 2.0 / 3.0)
                segments.append(CubicBezierSegment(p0: p1, c1: c1, c2: c2, p3: p2))
                continue
            }

            let d1 = max(pow(p0.distance(to: p1), 0.5), 1e-4)
            let d2 = max(pow(p1.distance(to: p2), 0.5), 1e-4)
            let d3 = max(pow(p2.distance(to: p3), 0.5), 1e-4)

            let c1: NFPoint
            if sharpStart {
                c1 = NFPoint(x: p1.x + (p2.x - p1.x) / 3.0, y: p1.y + (p2.y - p1.y) / 3.0)
            } else {
                let denom = 3.0 * d1 * (d1 + d2)
                c1 = NFPoint(
                    x: (d1 * d1 * p2.x - d2 * d2 * p0.x + (2 * d1 * d1 + 3 * d1 * d2 + d2 * d2) * p1.x) / denom,
                    y: (d1 * d1 * p2.y - d2 * d2 * p0.y + (2 * d1 * d1 + 3 * d1 * d2 + d2 * d2) * p1.y) / denom
                )
            }

            let c2: NFPoint
            if sharpEnd {
                c2 = NFPoint(x: p1.x + (p2.x - p1.x) * 2.0 / 3.0, y: p1.y + (p2.y - p1.y) * 2.0 / 3.0)
            } else {
                let denom = 3.0 * d3 * (d3 + d2)
                c2 = NFPoint(
                    x: (d3 * d3 * p1.x - d2 * d2 * p3.x + (2 * d3 * d3 + 3 * d3 * d2 + d2 * d2) * p2.x) / denom,
                    y: (d3 * d3 * p1.y - d2 * d2 * p3.y + (2 * d3 * d3 + 3 * d3 * d2 + d2 * d2) * p2.y) / denom
                )
            }

            let safeC1 = c1.isFinite ? c1 : p1
            let safeC2 = c2.isFinite ? c2 : p2
            segments.append(CubicBezierSegment(p0: p1, c1: safeC1, c2: safeC2, p3: p2))
        }
        return segments
    }

    private static func turnAngle(_ a: NFPoint, _ b: NFPoint, _ c: NFPoint) -> Double {
        let v1x = b.x - a.x, v1y = b.y - a.y
        let v2x = c.x - b.x, v2y = c.y - b.y
        let l1 = hypot(v1x, v1y), l2 = hypot(v2x, v2y)
        guard l1 > 1e-5 && l2 > 1e-5 else { return 0 }
        let dot = max(-1.0, min(1.0, (v1x * v2x + v1y * v2y) / (l1 * l2)))
        return acos(dot)
    }
}

// MARK: - Late Estimation Property Patcher (estimationUpdateIndex)

public struct StrokePatcher: Sendable {
    public init() {}

    public func patch(
        samples: inout [StrokeSample],
        updateIndex: Int,
        force: Double? = nil,
        altitudeAngle: Double? = nil,
        azimuthAngle: Double? = nil,
        rollAngle: Double? = nil
    ) -> Bool {
        guard let idx = samples.firstIndex(where: { $0.estimationUpdateIndex == updateIndex }) else {
            return false
        }
        if let f = force, f.isFinite { samples[idx].force = f }
        if let a = altitudeAngle, a.isFinite { samples[idx].altitudeAngle = a }
        if let az = azimuthAngle, az.isFinite { samples[idx].azimuthAngle = az }
        if let r = rollAngle, r.isFinite { samples[idx].rollAngle = r }
        return true
    }
}

// MARK: - Spatial QuadTree Index (10,000–50,000 Objects Fast Culling)

public struct SpatialQuadTree<Item: Sendable>: Sendable {
    public struct Entry: Sendable {
        public let id: UUID
        public let bounds: NFRect
        public let item: Item
    }

    private final class Node: @unchecked Sendable {
        let bounds: NFRect
        let depth: Int
        var entries: [Entry] = []
        var children: [Node]?

        init(bounds: NFRect, depth: Int) {
            self.bounds = bounds
            self.depth = depth
        }

        func deepCopy() -> Node {
            let copy = Node(bounds: bounds, depth: depth)
            copy.entries = entries
            copy.children = children?.map { $0.deepCopy() }
            return copy
        }
    }

    private var root: Node
    private var overflow: [Entry] = []
    private let maxEntriesPerNode = 16
    private let maxDepth = 8
    private var idMap: [UUID: NFRect] = [:]

    public init(worldBounds: NFRect = NFRect(x: -50_000, y: -50_000, width: 100_000, height: 100_000)) {
        self.root = Node(bounds: worldBounds, depth: 0)
    }

    public var count: Int { idMap.count }

    private mutating func ensureUniqueRoot() {
        if !isKnownUniquelyReferenced(&root) {
            root = root.deepCopy()
        }
    }

    public mutating func insert(id: UUID, bounds: NFRect, item: Item) {
        ensureUniqueRoot()
        if let oldBounds = idMap.removeValue(forKey: id) {
            remove(id: id, bounds: oldBounds, from: root)
            overflow.removeAll { $0.id == id }
        }
        idMap[id] = bounds
        let entry = Entry(id: id, bounds: bounds, item: item)
        if root.bounds.intersects(bounds) {
            insert(entry, into: root)
        } else {
            overflow.append(entry)
        }
    }

    public mutating func remove(id: UUID) {
        guard let bounds = idMap.removeValue(forKey: id) else { return }
        ensureUniqueRoot()
        remove(id: id, bounds: bounds, from: root)
        overflow.removeAll { $0.id == id }
    }

    public func query(rect: NFRect) -> [Entry] {
        var found: [Entry] = []
        query(rect: rect, in: root, out: &found)
        for e in overflow where e.bounds.intersects(rect) {
            found.append(e)
        }
        return found
    }

    private func insert(_ entry: Entry, into node: Node) {
        guard node.bounds.intersects(entry.bounds) else { return }
        if node.children == nil && (node.entries.count < maxEntriesPerNode || node.depth >= maxDepth) {
            node.entries.append(entry)
            return
        }
        if node.children == nil {
            subdivide(node)
        }
        if let children = node.children, let child = fittingChild(for: entry.bounds, in: children) {
            insert(entry, into: child)
        } else {
            node.entries.append(entry)
        }
    }

    private func fittingChild(for bounds: NFRect, in children: [Node]) -> Node? {
        for child in children {
            if child.bounds.minX <= bounds.minX &&
               child.bounds.maxX >= bounds.maxX &&
               child.bounds.minY <= bounds.minY &&
               child.bounds.maxY >= bounds.maxY {
                return child
            }
        }
        return nil
    }

    private func subdivide(_ node: Node) {
        let hw = node.bounds.width * 0.5
        let hh = node.bounds.height * 0.5
        let x = node.bounds.x, y = node.bounds.y
        let children = [
            Node(bounds: NFRect(x: x, y: y, width: hw, height: hh), depth: node.depth + 1),
            Node(bounds: NFRect(x: x + hw, y: y, width: hw, height: hh), depth: node.depth + 1),
            Node(bounds: NFRect(x: x, y: y + hh, width: hw, height: hh), depth: node.depth + 1),
            Node(bounds: NFRect(x: x + hw, y: y + hh, width: hw, height: hh), depth: node.depth + 1),
        ]
        node.children = children
        // Redistribute existing entries into fitting children while keeping straddlers on parent.
        let existing = node.entries
        node.entries.removeAll(keepingCapacity: true)
        for e in existing {
            if let child = fittingChild(for: e.bounds, in: children) {
                insert(e, into: child)
            } else {
                node.entries.append(e)
            }
        }
    }

    private func remove(id: UUID, bounds: NFRect, from node: Node) {
        node.entries.removeAll { $0.id == id }
        guard let children = node.children else { return }
        for child in children where child.bounds.intersects(bounds) {
            remove(id: id, bounds: bounds, from: child)
        }
    }

    private func query(rect: NFRect, in node: Node, out: inout [Entry]) {
        guard node.bounds.intersects(rect) else { return }
        for e in node.entries where e.bounds.intersects(rect) {
            out.append(e)
        }
        if let children = node.children {
            for child in children {
                query(rect: rect, in: child, out: &out)
            }
        }
    }
}

// MARK: - Smart Shape Recognizer (~300ms hold snap + 15° angle snap)

public enum RecognizedShape: Sendable, Equatable {
    case line(start: NFPoint, end: NFPoint)
    case rectangle(rect: NFRect)
    case circle(center: NFPoint, radius: Double)
    case ellipse(rect: NFRect)
    case triangle(a: NFPoint, b: NFPoint, c: NFPoint)
    case arrow(start: NFPoint, end: NFPoint)
}

public enum SmartShapeRecognizer {
    public static func recognize(points: [NFPoint], snapAngleDegrees: Double = 15.0) -> RecognizedShape? {
        let valid = points.filter(\.isFinite)
        guard valid.count >= 4, let first = valid.first, let last = valid.last else { return nil }

        let totalLength = pathLength(valid)
        guard totalLength > 20 else { return nil }

        let chord = first.distance(to: last)
        let straightness = chord / totalLength

        // Straight line (with optional 15-degree angle snap)
        if straightness > 0.90 {
            let snappedEnd = snapAngle(from: first, to: last, incrementDegrees: snapAngleDegrees)
            return .line(start: first, end: snappedEnd)
        }

        // Closed shapes (start near end)
        let closedDistance = first.distance(to: last)
        if closedDistance < totalLength * 0.16 {
            let bounds = boundingRect(valid)
            let cx = bounds.midX, cy = bounds.midY
            let rx = max(bounds.width * 0.5, 1e-4)
            let ry = max(bounds.height * 0.5, 1e-4)
            let aspect = min(rx, ry) / max(rx, ry)

            // Normalized ellipse fit error
            var radialErrors: [Double] = []
            for p in valid {
                let norm = hypot((p.x - cx) / rx, (p.y - cy) / ry)
                radialErrors.append(abs(norm - 1.0))
            }
            let meanEllipseErr = radialErrors.reduce(0, +) / Double(radialErrors.count)
            if meanEllipseErr < 0.18 {
                if aspect > 0.80 {
                    return .circle(center: NFPoint(x: cx, y: cy), radius: (rx + ry) * 0.5)
                }
                return .ellipse(rect: bounds)
            }

            // Detect dominant corners for rectangle / triangle
            let corners = simplifyCorners(valid, epsilon: max(bounds.width, bounds.height) * 0.08)
            if corners.count == 3 {
                return .triangle(a: corners[0], b: corners[1], c: corners[2])
            }
            if corners.count >= 4 && corners.count <= 5 {
                return .rectangle(rect: bounds)
            }
        }
        return nil
    }

    public static func snapAngle(from start: NFPoint, to end: NFPoint, incrementDegrees: Double) -> NFPoint {
        guard incrementDegrees > 0 else { return end }
        let dx = end.x - start.x, dy = end.y - start.y
        let len = hypot(dx, dy)
        guard len > 1e-4 else { return end }
        let rad = atan2(dy, dx)
        let inc = incrementDegrees * Double.pi / 180.0
        let snapped = (rad / inc).rounded() * inc
        return NFPoint(x: start.x + cos(snapped) * len, y: start.y + sin(snapped) * len)
    }

    private static func pathLength(_ pts: [NFPoint]) -> Double {
        var total = 0.0
        for i in 1..<pts.count { total += pts[i - 1].distance(to: pts[i]) }
        return total
    }

    private static func boundingRect(_ pts: [NFPoint]) -> NFRect {
        var minX = pts[0].x, maxX = pts[0].x, minY = pts[0].y, maxY = pts[0].y
        for p in pts.dropFirst() {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        return NFRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private static func simplifyCorners(_ pts: [NFPoint], epsilon: Double) -> [NFPoint] {
        var out = rdp(pts, epsilon: epsilon)
        if out.count >= 2, let f = out.first, let l = out.last, f.distance(to: l) < epsilon * 1.5 {
            out.removeLast()
        }
        return out
    }

    private static func rdp(_ pts: [NFPoint], epsilon: Double) -> [NFPoint] {
        guard pts.count > 2 else { return pts }
        let start = pts[0], end = pts[pts.count - 1]
        var maxDist = 0.0
        var index = 0
        for i in 1..<(pts.count - 1) {
            let d = perpendicularDistance(pts[i], lineStart: start, lineEnd: end)
            if d > maxDist {
                maxDist = d
                index = i
            }
        }
        if maxDist > epsilon {
            let left = rdp(Array(pts[0...index]), epsilon: epsilon)
            let right = rdp(Array(pts[index..<pts.count]), epsilon: epsilon)
            return Array(left.dropLast()) + right
        }
        return [start, end]
    }

    private static func perpendicularDistance(_ p: NFPoint, lineStart a: NFPoint, lineEnd b: NFPoint) -> Double {
        let dx = b.x - a.x, dy = b.y - a.y
        let denom = hypot(dx, dy)
        guard denom > 1e-6 else { return p.distance(to: a) }
        return abs(dy * p.x - dx * p.y + b.x * a.y - b.y * a.x) / denom
    }
}

// MARK: - Lasso Hit-Testing & Scribble-to-Erase Detection

public enum LassoHitTester {
    public static func pointInPolygon(_ p: NFPoint, polygon: [NFPoint]) -> Bool {
        guard polygon.count >= 3 else { return false }
        var inside = false
        var j = polygon.count - 1
        for i in 0..<polygon.count {
            let a = polygon[i], b = polygon[j]
            if (a.y > p.y) != (b.y > p.y) {
                let ix = (b.x - a.x) * (p.y - a.y) / ((b.y - a.y) == 0 ? 1e-9 : (b.y - a.y)) + a.x
                if p.x < ix { inside.toggle() }
            }
            j = i
        }
        return inside
    }

    public static func strokeIntersectsLasso(_ stroke: VectorStroke, polygon: [NFPoint]) -> Bool {
        guard !stroke.tombstone, polygon.count >= 3 else { return false }
        let sampleStep = max(1, stroke.points.count / 24)
        var i = 0
        while i < stroke.points.count {
            let pt = NFPoint(x: stroke.points[i].x, y: stroke.points[i].y)
            if pointInPolygon(pt, polygon: polygon) { return true }
            i += sampleStep
        }
        return false
    }

    /// Detects back-and-forth zigzag scratch gesture for Scribble-to-Erase.
    public static func isScribbleEraseGesture(_ points: [NFPoint]) -> Bool {
        guard points.count >= 12 else { return false }
        var reversals = 0
        var lastSign = 0
        for i in 1..<points.count {
            let dx = points[i].x - points[i - 1].x
            if abs(dx) < 2.0 { continue }
            let sign = dx > 0 ? 1 : -1
            if lastSign != 0 && sign != lastSign {
                reversals += 1
            }
            lastSign = sign
        }
        return reversals >= 4
    }
}

// MARK: - Compact Binary .strokes Codec (Magic Header NFST + Version)

public enum StrokeBinaryCodec {
    private static let magic: [UInt8] = [0x4E, 0x46, 0x53, 0x54] // "NFST"

    public enum Error: Swift.Error, Sendable {
        case invalidHeader
        case unsupportedVersion(UInt8)
        case corruptPayload
    }

    public static func encode(_ strokes: [VectorStroke]) throws -> Data {
        let json = try JSONEncoder().encode(strokes)
        var out = Data(capacity: 5 + 4 + json.count)
        out.append(contentsOf: magic)
        out.append(UInt8(NotefoldSchemaVersion.current))
        var lenLE = UInt32(json.count).littleEndian
        withUnsafeBytes(of: &lenLE) { out.append(contentsOf: $0) }
        out.append(json)
        return out
    }

    public static func decode(_ data: Data) throws -> [VectorStroke] {
        guard data.count >= 9 else { throw Error.invalidHeader }
        let bytes = [UInt8](data.prefix(9))
        guard Array(bytes[0..<4]) == magic else { throw Error.invalidHeader }
        let version = bytes[4]
        guard NotefoldSchemaVersion.isSupported(Int(version)) else {
            throw Error.unsupportedVersion(version)
        }
        var lenLE: UInt32 = 0
        _ = withUnsafeMutableBytes(of: &lenLE) {
            data.copyBytes(to: $0, from: 5..<9)
        }
        let payloadLen = Int(UInt32(littleEndian: lenLE))
        guard 9 + payloadLen <= data.count else { throw Error.corruptPayload }
        let slice = data.subdata(in: 9..<(9 + payloadLen))
        return try JSONDecoder().decode([VectorStroke].self, from: slice)
    }
}
