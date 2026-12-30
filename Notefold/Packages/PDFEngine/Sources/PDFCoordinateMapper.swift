import Foundation
import NotefoldCore

/// Exact bi-directional PDF page-space <-> view-space coordinate mapper.
/// Guarantees annotations NEVER drift across device rotations, split-view resizes,
/// non-zero mediaBox origins, or arbitrary zoom scales (§5.3 / ST-12).
public struct PDFCoordinateMapper: Sendable {
    public init() {}

    public func viewPointToPDFPage(
        viewPoint: NFPoint,
        viewBounds: NFRect,
        mediaBox: NFRect,
        rotationDegrees: Int
    ) -> NFPoint {
        let nx = (viewPoint.x - viewBounds.x) / max(viewBounds.width, 1e-6)
        let ny = (viewPoint.y - viewBounds.y) / max(viewBounds.height, 1e-6)
        // UIKit / SwiftUI view origin is top-left; PDF page origin is bottom-left.
        let r = ((rotationDegrees % 360) + 360) % 360
        let px: Double
        let py: Double
        switch r {
        case 90:
            px = mediaBox.x + (1.0 - ny) * mediaBox.width
            py = mediaBox.y + (1.0 - nx) * mediaBox.height
        case 180:
            px = mediaBox.x + (1.0 - nx) * mediaBox.width
            py = mediaBox.y + ny * mediaBox.height
        case 270:
            px = mediaBox.x + ny * mediaBox.width
            py = mediaBox.y + nx * mediaBox.height
        default:
            px = mediaBox.x + nx * mediaBox.width
            py = mediaBox.y + (1.0 - ny) * mediaBox.height
        }
        return NFPoint(x: px, y: py)
    }

    public func pdfPagePointToView(
        pdfPoint: NFPoint,
        viewBounds: NFRect,
        mediaBox: NFRect,
        rotationDegrees: Int
    ) -> NFPoint {
        let fx = (pdfPoint.x - mediaBox.x) / max(mediaBox.width, 1e-6)
        let fy = (pdfPoint.y - mediaBox.y) / max(mediaBox.height, 1e-6)
        let r = ((rotationDegrees % 360) + 360) % 360
        let nx: Double
        let ny: Double
        switch r {
        case 90:
            nx = 1.0 - fy
            ny = 1.0 - fx
        case 180:
            nx = 1.0 - fx
            ny = fy
        case 270:
            nx = fy
            ny = fx
        default:
            nx = fx
            ny = 1.0 - fy
        }
        return NFPoint(x: viewBounds.x + nx * viewBounds.width, y: viewBounds.y + ny * viewBounds.height)
    }

    public func viewRectToPDFPage(
        viewRect: NFRect,
        viewBounds: NFRect,
        mediaBox: NFRect,
        rotationDegrees: Int
    ) -> NFRect {
        let p1 = viewPointToPDFPage(
            viewPoint: NFPoint(x: viewRect.minX, y: viewRect.minY),
            viewBounds: viewBounds,
            mediaBox: mediaBox,
            rotationDegrees: rotationDegrees
        )
        let p2 = viewPointToPDFPage(
            viewPoint: NFPoint(x: viewRect.maxX, y: viewRect.maxY),
            viewBounds: viewBounds,
            mediaBox: mediaBox,
            rotationDegrees: rotationDegrees
        )
        let minX = min(p1.x, p2.x), minY = min(p1.y, p2.y)
        return NFRect(x: minX, y: minY, width: abs(p2.x - p1.x), height: abs(p2.y - p1.y))
    }

    public func pdfPageRectToView(
        pdfRect: NFRect,
        viewBounds: NFRect,
        mediaBox: NFRect,
        rotationDegrees: Int
    ) -> NFRect {
        let p1 = pdfPagePointToView(
            pdfPoint: NFPoint(x: pdfRect.minX, y: pdfRect.minY),
            viewBounds: viewBounds,
            mediaBox: mediaBox,
            rotationDegrees: rotationDegrees
        )
        let p2 = pdfPagePointToView(
            pdfPoint: NFPoint(x: pdfRect.maxX, y: pdfRect.maxY),
            viewBounds: viewBounds,
            mediaBox: mediaBox,
            rotationDegrees: rotationDegrees
        )
        let minX = min(p1.x, p2.x), minY = min(p1.y, p2.y)
        return NFRect(x: minX, y: minY, width: abs(p2.x - p1.x), height: abs(p2.y - p1.y))
    }
}
