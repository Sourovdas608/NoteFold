import Foundation
import NotefoldCore
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(CoreGraphics)
import CoreGraphics
import CoreText
#endif
#if canImport(Vision)
import Vision
#endif

public struct PDFOutlineNode: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let title: String
    public let pageIndex: Int
    public let children: [PDFOutlineNode]

    public init(id: UUID = UUID(), title: String, pageIndex: Int, children: [PDFOutlineNode] = []) {
        self.id = id
        self.title = title
        self.pageIndex = pageIndex
        self.children = children
    }
}

public struct OCRLineResult: Codable, Sendable, Equatable {
    public let text: String
    public let confidence: Double
    public let normalizedBounds: NFRect
    public var isLowConfidence: Bool { confidence < 0.78 }

    public init(text: String, confidence: Double, normalizedBounds: NFRect) {
        self.text = text
        self.confidence = confidence
        self.normalizedBounds = normalizedBounds
    }
}

public struct OCRPageResult: Codable, Sendable, Equatable {
    public let languageCode: String
    public let lines: [OCRLineResult]
    public var fullText: String { lines.map(\.text).joined(separator: "\n") }
    public var averageConfidence: Double {
        guard !lines.isEmpty else { return 0 }
        return lines.map(\.confidence).reduce(0, +) / Double(lines.count)
    }

    public init(languageCode: String, lines: [OCRLineResult]) {
        self.languageCode = languageCode
        self.lines = lines
    }
}

public enum PDFServiceError: Swift.Error, Sendable {
    case unreadableOrCorrupt
    case passwordRequired
    case pageOutOfRange
    case exportFailed
}

public enum PDFService {
    /// Generates a real multi-page vector PDF textbook sample for local testing and first-run demo.
    public static func generateSampleTextbookPDF(title: String = "Quantum Mechanics — Chapter 4") -> Data? {
        #if canImport(CoreGraphics)
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data),
              let ctx = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            return nil
        }

        let pagesContent: [(String, String, [String])] = [
            ("Chapter 4.1", "The Schrodinger Equation", [
                "Time-independent equation:  H |psi> = E |psi>",
                "Eigenstates of a Hermitian Hamiltonian form a complete orthonormal basis.",
                "Measurement probabilities obey the Born rule: P(n) = |<n|psi>|^2.",
                "Key boundary condition: wavefunctions remain square-integrable over R^3.",
            ]),
            ("Chapter 4.2", "Quantum Harmonic Oscillator", [
                "Energy eigenvalues:  E_n = (n + 1/2) * hbar * omega,   n = 0, 1, 2, ...",
                "Zero-point energy E_0 = (1/2) * hbar * omega follows from uncertainty.",
                "Ladder operators a and a^dagger satisfy [a, a^dagger] = 1.",
                "Lowering operator annihilates ground state:  a |0> = 0.",
            ]),
            ("Chapter 4.3", "Potential Barrier Tunneling", [
                "Inside a barrier V_0 > E, the wavefunction decays exponentially.",
                "WKB transmission probability scales as exp(-2 * integral kappa(x) dx).",
                "Applications: scanning tunneling microscopy and alpha decay.",
            ]),
            ("Chapter 4.4", "Orbital Angular Momentum", [
                "Eigenvalues of L^2 are l(l + 1) hbar^2 with m_l in {-l, ..., +l}.",
                "Commutation relations: [L_x, L_y] = i hbar L_z (cyclic).",
                "Spherical harmonics Y_l^m encode angular probability distributions.",
            ]),
        ]

        var mediaBox = pageRect
        for (idx, (section, heading, bullets)) in pagesContent.enumerated() {
            ctx.beginPage(mediaBox: &mediaBox)
            // Warm cream background
            ctx.setFillColor(red: 0.996, green: 0.996, blue: 0.988, alpha: 1.0)
            ctx.fill(pageRect)

            // Header divider
            ctx.setStrokeColor(red: 0.886, green: 0.910, blue: 0.941, alpha: 1.0)
            ctx.setLineWidth(1.0)
            ctx.move(to: CGPoint(x: 48, y: 730))
            ctx.addLine(to: CGPoint(x: 564, y: 730))
            ctx.strokePath()

            drawText("\(title)  •  \(section)", at: CGPoint(x: 48, y: 742), size: 10, bold: false, r: 0.28, g: 0.33, b: 0.41, in: ctx)
            drawText(heading, at: CGPoint(x: 48, y: 682), size: 24, bold: true, r: 0.06, g: 0.09, b: 0.16, in: ctx)

            var y: CGFloat = 626
            for line in bullets {
                drawText("•  " + line, at: CGPoint(x: 56, y: y), size: 13.5, bold: false, r: 0.12, g: 0.16, b: 0.24, in: ctx)
                y -= 42
            }

            // Highlighted equation callout box
            let box = CGRect(x: 48, y: 340, width: 516, height: 84)
            ctx.setFillColor(red: 0.933, green: 0.949, blue: 1.0, alpha: 1.0)
            ctx.fill(box)
            ctx.setStrokeColor(red: 0.145, green: 0.388, blue: 0.922, alpha: 0.5)
            ctx.stroke(box, width: 1.2)
            drawText("KEY RELATION", at: CGPoint(x: 68, y: 396), size: 10, bold: true, r: 0.145, g: 0.388, b: 0.922, in: ctx)
            drawText(bullets.first ?? "", at: CGPoint(x: 68, y: 368), size: 14, bold: true, r: 0.114, g: 0.106, b: 0.294, in: ctx)

            // Footer page number
            drawText("Page \(idx + 1) of \(pagesContent.count)  •  Sample Local Textbook PDF", at: CGPoint(x: 48, y: 36), size: 10, bold: false, r: 0.28, g: 0.33, b: 0.41, in: ctx)
            ctx.endPage()
        }
        ctx.closePDF()
        return data as Data
        #else
        return nil
        #endif
    }

    #if canImport(CoreGraphics)
    private static func drawText(_ text: String, at point: CGPoint, size: CGFloat, bold: Bool, r: CGFloat, g: CGFloat, b: CGFloat, in ctx: CGContext) {
        let fontName = bold ? "Helvetica-Bold" : "Helvetica"
        let font = CTFontCreateWithName(fontName as CFString, size, nil)
        let color = CGColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: color,
        ]
        guard let attrStr = CFAttributedStringCreate(nil, text as CFString, attrs as CFDictionary) else { return }
        let line = CTLineCreateWithAttributedString(attrStr)
        ctx.textPosition = point
        CTLineDraw(line, ctx)
    }
    #endif

    #if canImport(PDFKit)
    public static func inspectPDF(data: Data, password: String? = nil) throws -> (pageCount: Int, isEncrypted: Bool, outline: [PDFOutlineNode]) {
        guard let doc = PDFDocument(data: data) else {
            throw PDFServiceError.unreadableOrCorrupt
        }
        if doc.isLocked {
            guard let pw = password, doc.unlock(withPassword: pw) else {
                throw PDFServiceError.passwordRequired
            }
        }
        var nodes: [PDFOutlineNode] = []
        if let root = doc.outlineRoot {
            nodes = extractOutline(from: root, in: doc)
        }
        if nodes.isEmpty {
            nodes = (0..<min(doc.pageCount, 50)).map {
                PDFOutlineNode(title: "Page \($0 + 1)", pageIndex: $0)
            }
        }
        return (doc.pageCount, doc.isEncrypted, nodes)
    }

    private static func extractOutline(from parent: PDFOutline, in doc: PDFDocument) -> [PDFOutlineNode] {
        var out: [PDFOutlineNode] = []
        for i in 0..<parent.numberOfChildren {
            guard let child = parent.child(at: i) else { continue }
            let idx = child.destination?.page.map { doc.index(for: $0) } ?? 0
            out.append(PDFOutlineNode(
                title: child.label ?? "Section",
                pageIndex: max(0, idx),
                children: extractOutline(from: child, in: doc)
            ))
        }
        return out
    }

    public static func extractText(from data: Data, pageIndex: Int, password: String? = nil) -> String {
        guard let doc = PDFDocument(data: data) else { return "" }
        if doc.isLocked, let pw = password { _ = doc.unlock(withPassword: pw) }
        return doc.page(at: pageIndex)?.string ?? ""
    }

    /// Exports a flattened PDF with annotation overlays baked in (caller shows explicit non-editable warning).
    public static func exportFlattenedPDF(
        sourceData: Data,
        annotations: [PDFAnnotationRecord]
    ) throws -> Data {
        guard let doc = PDFDocument(data: sourceData) else {
            throw PDFServiceError.unreadableOrCorrupt
        }
        for record in annotations where !record.tombstone {
            guard let page = doc.page(at: record.pageIndex) else { continue }
            let rect = CGRect(
                x: record.pdfPageBounds.x,
                y: record.pdfPageBounds.y,
                width: record.pdfPageBounds.width,
                height: record.pdfPageBounds.height
            )
            let ann: PDFAnnotation
            switch record.kind {
            case .highlight:
                ann = PDFAnnotation(bounds: rect, forType: .highlight, withProperties: nil)
            case .underline:
                ann = PDFAnnotation(bounds: rect, forType: .underline, withProperties: nil)
            case .strikethrough:
                ann = PDFAnnotation(bounds: rect, forType: .strikeOut, withProperties: nil)
            case .comment:
                ann = PDFAnnotation(bounds: rect, forType: .text, withProperties: nil)
                ann.contents = record.text
            case .stamp, .signature, .inkOverlay, .tape:
                ann = PDFAnnotation(bounds: rect, forType: .freeText, withProperties: nil)
                ann.contents = record.stampKind?.rawValue ?? record.text
            }
            page.addAnnotation(ann)
        }
        guard let exported = doc.dataRepresentation() else {
            throw PDFServiceError.exportFailed
        }
        return exported
    }

    public static func rotatePage(data: Data, pageIndex: Int, byDegrees delta: Int) throws -> Data {
        guard let doc = PDFDocument(data: data), let page = doc.page(at: pageIndex) else {
            throw PDFServiceError.pageOutOfRange
        }
        page.rotation = ((page.rotation + delta) % 360 + 360) % 360
        guard let out = doc.dataRepresentation() else { throw PDFServiceError.exportFailed }
        return out
    }
    #endif

    /// On-device Vision OCR returning line-level confidence scores for low-confidence warnings.
    public static func recognizeText(in cgImage: CGImage, language: String = "en-US") async -> OCRPageResult {
        #if canImport(Vision)
        return await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { req, _ in
                let observations = (req.results as? [VNRecognizedTextObservation]) ?? []
                let lines: [OCRLineResult] = observations.compactMap { obs in
                    guard let top = obs.topCandidates(1).first else { return nil }
                    let b = obs.boundingBox
                    return OCRLineResult(
                        text: top.string,
                        confidence: Double(top.confidence),
                        normalizedBounds: NFRect(x: b.origin.x, y: b.origin.y, width: b.size.width, height: b.size.height)
                    )
                }
                continuation.resume(returning: OCRPageResult(languageCode: language, lines: lines))
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = [language]
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: OCRPageResult(languageCode: language, lines: []))
            }
        }
        #else
        return OCRPageResult(languageCode: language, lines: [])
        #endif
    }
}
