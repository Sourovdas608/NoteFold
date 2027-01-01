import NotefoldCore
import PDFEngine
import SwiftUI
#if canImport(PDFKit) && canImport(UIKit)
import PDFKit
import UIKit
#endif

// MARK: - Screen 07: PDF Markup, Dual Study Utility Pill, Stamps, Tape & Hybrid Split View

public struct PDFReaderView: View {
    let doc: NotefoldDocument
    @Bindable var state: NotefoldAppState
    @State private var outlineSearch = ""
    @State private var selectedStamp: PDFStampKind = .approved
    @State private var outlineNodes: [PDFOutlineNode] = []
    @State private var undoneAnnotations: [PDFAnnotationRecord] = []
    @State private var isMarkupOverlayActive = false

    public init(doc: NotefoldDocument, state: NotefoldAppState) {
        self.doc = doc
        self.state = state
    }

    public var body: some View {
        VStack(spacing: 0) {
            pdfTopBar

            HStack(spacing: 0) {
                // Collapsible Outline & Bookmarks drawer (240 pt)
                if state.isOutlineDrawerOpen {
                    outlineDrawer
                }

                // PDF canvas + Hybrid internal split view with Cornell notebook
                ZStack {
                    if state.isHybridSplitEnabled {
                        HStack(spacing: 2) {
                            pdfCanvasArea
                            Divider().overlay(NFColorToken.borderInteractive)
                            cornellCompanionPane
                        }
                    } else {
                        pdfCanvasArea
                    }

                    // Dual Study Utility Pill (Live Audio Recording + Pomodoro Timekeeper)
                    VStack {
                        dualStudyUtilityPill
                            .padding(.top, 10)
                        Spacer()
                        pdfToolCapsule
                            .padding(.bottom, 14)
                    }
                }
            }
        }
        .background(NFColorToken.surfaceCanvas)
        .onAppear { reloadOutline() }
        .onChange(of: state.pdfDataByDoc[doc.id]) { _, _ in reloadOutline() }
    }

    private func reloadOutline() {
        guard let data = state.pdfDataByDoc[doc.id],
              let info = try? PDFService.inspectPDF(data: data) else {
            outlineNodes = []
            return
        }
        outlineNodes = info.outline
    }

    private var pdfTopBar: some View {
        HStack(spacing: 10) {
            Button { state.isOutlineDrawerOpen.toggle() } label: {
                Image(systemName: "sidebar.left").frame(width: 36, height: 36)
            }
            Button { state.activeDocumentID = nil } label: {
                Image(systemName: "chevron.left").frame(width: 34, height: 36)
            }
            Text("\(doc.title)  [p. \(state.activePageIndex + 1) / \(max(1, doc.pageCount))]")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(NFColorToken.textPrimary)
                .lineLimit(1)
            Spacer()
            Button {
                guard var anns = state.pdfAnnotationsByDoc[doc.id], !anns.isEmpty else { return }
                undoneAnnotations.append(anns.removeLast())
                state.pdfAnnotationsByDoc[doc.id] = anns
                state.savePDFAnnotationsAsync(docID: doc.id)
            } label: {
                Image(systemName: "arrow.uturn.backward").frame(width: 34, height: 36)
            }
            .accessibilityLabel("Undo PDF annotation")
            Button {
                guard let restored = undoneAnnotations.popLast() else { return }
                var anns = state.pdfAnnotationsByDoc[doc.id] ?? []
                anns.append(restored)
                state.pdfAnnotationsByDoc[doc.id] = anns
                state.savePDFAnnotationsAsync(docID: doc.id)
            } label: {
                Image(systemName: "arrow.uturn.forward").frame(width: 34, height: 36)
            }
            .accessibilityLabel("Redo PDF annotation")
            Button {
                state.isHybridSplitEnabled.toggle()
            } label: {
                Label("Split", systemImage: "rectangle.split.2x1")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(state.isHybridSplitEnabled ? NFColorToken.brandRoyalAzure : NFColorToken.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(state.isHybridSplitEnabled ? NFColorToken.brandRoyalAzure.opacity(0.14) : Color.clear, in: Capsule())
            }
            Button { state.isAIDrawerOpen.toggle() } label: {
                Image(systemName: "sparkles").foregroundStyle(NFColorToken.accentVioletText).frame(width: 36, height: 36)
            }
            Button { state.showExportSheet = true } label: {
                Image(systemName: "square.and.arrow.up").frame(width: 36, height: 36)
            }
        }
        .foregroundStyle(NFColorToken.textPrimary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(NFColorToken.surfaceElevated)
        .overlay(alignment: .bottom) { Rectangle().fill(NFColorToken.borderSubtle).frame(height: 0.5) }
    }

    private var dualStudyUtilityPill: some View {
        HStack(spacing: 16) {
            // Left: Audio sync recorder (real LectureAudioRecorder with contextual mic permission)
            Button {
                state.toggleAudioRecording(for: doc.id)
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(state.isRecordingAudio ? NFColorToken.statusDanger : NFColorToken.textSecondary)
                        .frame(width: 9, height: 9)
                    Image(systemName: "waveform")
                        .foregroundStyle(state.isRecordingAudio ? NFColorToken.accentCyanDecorative : NFColorToken.textSecondary)
                    Text(state.isRecordingAudio ? "Syncing Live Transcript" : "Record Audio")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(state.isRecordingAudio ? NFColorToken.statusSuccess : NFColorToken.textPrimary)
                    Text(formatTime(state.recordingElapsedSeconds))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(NFColorToken.textSecondary)
                }
            }
            .buttonStyle(.plain)

            Divider().frame(height: 18)

            // Right: Pomodoro countdown
            HStack(spacing: 8) {
                Image(systemName: "timer")
                    .foregroundStyle(NFColorToken.brandRoyalAzure)
                Text(state.timekeeper.formattedDisplay)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(NFColorToken.textPrimary)
                Button {
                    state.timekeeper.isRunning.toggle()
                } label: {
                    Image(systemName: state.timekeeper.isRunning ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(NFColorToken.brandRoyalAzure)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .nfGlassToolbar(cornerRadius: 22)
    }

    private var pdfToolCapsule: some View {
        HStack(spacing: 4) {
            NFToolIconButton(assetName: "nf_fountain_pen", systemName: "pencil.tip", label: "Pen", isActive: isMarkupOverlayActive && state.activeCanvasTool == .ink && !state.activePreset.tool.isHighlighter) {
                state.activeCanvasTool = .ink
                isMarkupOverlayActive = true
            }
            NFToolIconButton(assetName: "nf_chisel_highlighter", systemName: "highlighter", label: "Highlighter", isActive: isMarkupOverlayActive && state.activeCanvasTool == .ink && state.activePreset.tool.isHighlighter) {
                state.activeCanvasTool = .ink
                if let idx = state.penPresets.firstIndex(where: { $0.tool.isHighlighter }) { state.activePresetIndex = idx }
                isMarkupOverlayActive = true
            }
            NFToolIconButton(assetName: "nf_precision_eraser", systemName: "eraser", label: "Eraser", isActive: isMarkupOverlayActive && state.activeCanvasTool == .eraser) {
                state.activeCanvasTool = .eraser
                isMarkupOverlayActive = true
            }
            NFToolIconButton(assetName: "nf_freeform_lasso", systemName: "lasso", label: "Scroll / Select", isActive: !isMarkupOverlayActive) {
                isMarkupOverlayActive = false
                state.activeCanvasTool = .lasso
            }
            NFToolIconButton(assetName: "nf_tape_tool", systemName: "rectangle.striped.horizontal", label: "Tape Tool", isActive: false) {
                state.addTapeStrip(to: doc.id)
            }
            Menu {
                ForEach(PDFStampKind.allCases) { kind in
                    Button(kind.rawValue) {
                        selectedStamp = kind
                        undoneAnnotations.removeAll()
                        var anns = state.pdfAnnotationsByDoc[doc.id] ?? []
                        anns.append(PDFAnnotationRecord(documentID: doc.id, pageIndex: state.activePageIndex, kind: .stamp, pdfPageBounds: NFRect(x: 380, y: 650, width: 130, height: 34), colorHex: NFColorToken.SemanticHex.successLight, text: kind.rawValue, stampKind: kind))
                        state.pdfAnnotationsByDoc[doc.id] = anns
                        state.savePDFAnnotationsAsync(docID: doc.id)
                        state.showToast("Stamped '\(kind.rawValue)' in PDF page-space coordinates.")
                    }
                }
            } label: {
                VStack(spacing: 1) {
                    Image(systemName: "seal")
                        .font(.system(size: 16, weight: .medium))
                }
                .foregroundStyle(NFColorToken.textPrimary)
                .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Add PDF Stamp")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .nfGlassToolbar(cornerRadius: 20)
    }

    private var outlineDrawer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Outline & Bookmarks")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(NFColorToken.textPrimary)
            TextField("Filter outline...", text: $outlineSearch)
                .font(.system(size: 12))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(NFColorToken.surfaceCanvas, in: RoundedRectangle(cornerRadius: 8))
                .nfInteractiveFieldBorder(cornerRadius: 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if outlineNodes.isEmpty {
                        Text("No outline entries in this PDF.")
                            .font(.system(size: 12))
                            .foregroundStyle(NFColorToken.textSecondary)
                            .padding(.vertical, 6)
                    } else {
                        ForEach(outlineNodes) { node in
                            if outlineSearch.isEmpty || node.title.localizedCaseInsensitiveContains(outlineSearch) {
                                Button {
                                    state.activePageIndex = node.pageIndex
                                } label: {
                                    HStack {
                                        Text(node.title)
                                            .font(.system(size: 12, weight: state.activePageIndex == node.pageIndex ? .semibold : .regular))
                                            .foregroundStyle(state.activePageIndex == node.pageIndex ? NFColorToken.brandRoyalAzure : NFColorToken.textPrimary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text("(p. \(node.pageIndex + 1))")
                                            .font(.system(size: 11))
                                            .foregroundStyle(NFColorToken.textSecondary)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 7)
                                    .background(state.activePageIndex == node.pageIndex ? NFColorToken.brandRoyalAzure.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Divider().padding(.vertical, 6)
                    Text("BOOKMARKS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(NFColorToken.textSecondary)
                    ForEach(state.bookmarksByDoc[doc.id] ?? []) { bm in
                        Button {
                            state.activePageIndex = bm.pageIndex
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "bookmark.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(NFColorToken.folderFill(.coral))
                                Text(bm.label)
                                    .font(.system(size: 12))
                                    .foregroundStyle(NFColorToken.textPrimary)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 240)
        .background(.regularMaterial)
        .overlay(alignment: .trailing) { Rectangle().fill(NFColorToken.borderSubtle).frame(width: 0.5) }
    }

    private var pdfCanvasArea: some View {
        GeometryReader { geo in
            ZStack {
                #if canImport(PDFKit) && canImport(UIKit)
                if let data = state.pdfDataByDoc[doc.id] {
                    PDFKitRepresentable(
                        data: data,
                        annotations: state.pdfAnnotationsByDoc[doc.id] ?? [],
                        pageIndex: $state.activePageIndex
                    )
                } else {
                    PaperTemplateCanvas(template: .blank, isDarkInverted: false)
                }
                #else
                PaperTemplateCanvas(template: .blank, isDarkInverted: false)
                #endif

                // Freehand ink markup overlay (enabled when Pen/Highlighter/Eraser is selected)
                if isMarkupOverlayActive {
                    InkCanvasHostRepresentable(
                        docID: doc.id,
                        pageID: currentPDFPageID,
                        state: state,
                        isDarkInverted: false
                    )
                    .id(currentPDFPageID)
                }

                // Equation Washi Tape overlays positioned from stored frames (never stacked at y: 40)
                ForEach(state.tapesByDoc[doc.id] ?? []) { tape in
                    WashiTapeStripView(item: tape) {
                        if var list = state.tapesByDoc[doc.id], let idx = list.firstIndex(where: { $0.id == tape.id }) {
                            list[idx].isRevealed.toggle()
                            state.tapesByDoc[doc.id] = list
                            state.saveElementsAsync(docID: doc.id)
                        }
                    }
                    .position(
                        x: min(max(160, tape.frame.midX), max(160, geo.size.width - 160)),
                        y: min(max(120, tape.frame.midY), max(120, geo.size.height - 90))
                    )
                }
            }
        }
    }

    private var currentPDFPageID: UUID {
        if let list = state.pagesByDoc[doc.id], state.activePageIndex < list.count {
            return list[state.activePageIndex].id
        }
        // Deterministic UUID fallback derived from docID + pageIndex so markup stays scoped per page
        let seed = doc.id.uuid
        let idx = UInt8(truncatingIfNeeded: state.activePageIndex)
        let hi = UInt8(truncatingIfNeeded: state.activePageIndex >> 8)
        return UUID(uuid: (
            seed.0, seed.1, seed.2, seed.3,
            seed.4, seed.5, seed.6, seed.7,
            seed.8, seed.9, seed.10, seed.11,
            seed.12 ^ 0x50, seed.13 ^ 0x44, seed.14 ^ hi, seed.15 ^ idx
        ))
    }

    private var cornellCompanionPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Linked Cornell Notes", systemImage: "link")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(NFColorToken.statusSuccess)
                Spacer()
                Text("Bidirectional Link On")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(NFColorToken.textSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            PaperTemplateCanvas(template: .cornell, isDarkInverted: state.smartPaperInversionDefault)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(8)
        }
        .background(NFColorToken.surfaceElevated)
    }

    private func formatTime(_ secs: Double) -> String {
        let s = Int(secs)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

#if canImport(PDFKit) && canImport(UIKit)
struct PDFKitRepresentable: UIViewRepresentable {
    let data: Data
    let annotations: [PDFAnnotationRecord]
    @Binding var pageIndex: Int

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.document = PDFDocument(data: data)
        if let page = view.document?.page(at: pageIndex) {
            view.go(to: page)
        }
        syncAnnotations(on: view.document)
        context.coordinator.startObserving(view)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        context.coordinator.parent = self
        if let doc = view.document {
            syncAnnotations(on: doc)
            if !context.coordinator.isUpdatingFromScroll,
               let page = doc.page(at: pageIndex),
               view.currentPage != page {
                view.go(to: page)
            }
        }
    }

    /// Renders persisted PDFAnnotationRecord stamps/highlights strictly in PDF page-space coordinates.
    private func syncAnnotations(on document: PDFDocument?) {
        guard let document else { return }
        let prefix = "notefold_sync_"
        let targetIDs = Set(annotations.map { prefix + $0.id.uuidString })
        for i in 0..<document.pageCount {
            guard let page = document.page(at: i) else { continue }
            for existing in page.annotations {
                if let tag = existing.userName, tag.hasPrefix(prefix), !targetIDs.contains(tag) {
                    page.removeAnnotation(existing)
                }
            }
        }
        for rec in annotations {
            guard let page = document.page(at: rec.pageIndex) else { continue }
            let tag = prefix + rec.id.uuidString
            if page.annotations.contains(where: { $0.userName == tag }) { continue }
            let bounds = CGRect(x: rec.pdfPageBounds.x, y: rec.pdfPageBounds.y, width: rec.pdfPageBounds.width, height: rec.pdfPageBounds.height)
            let ann: PDFAnnotation
            switch rec.kind {
            case .stamp:
                ann = PDFAnnotation(bounds: bounds, forType: .freeText, withProperties: nil)
                ann.contents = rec.stampKind?.rawValue ?? rec.text
                ann.font = .boldSystemFont(ofSize: 12)
                ann.fontColor = UIColor(Color(nfHex: rec.colorHex))
                ann.color = UIColor(Color(nfHex: rec.colorHex)).withAlphaComponent(0.14)
                let border = PDFBorder()
                border.lineWidth = 1.5
                ann.border = border
                ann.alignment = .center
            case .highlight:
                ann = PDFAnnotation(bounds: bounds, forType: .highlight, withProperties: nil)
                ann.color = UIColor(Color(nfHex: rec.colorHex)).withAlphaComponent(0.42)
            default:
                ann = PDFAnnotation(bounds: bounds, forType: .text, withProperties: nil)
                ann.contents = rec.text
            }
            ann.userName = tag
            page.addAnnotation(ann)
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: PDFKitRepresentable
        var isUpdatingFromScroll = false
        nonisolated(unsafe) private var observer: NSObjectProtocol?

        init(_ parent: PDFKitRepresentable) {
            self.parent = parent
        }

        func startObserving(_ pdfView: PDFView) {
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = NotificationCenter.default.addObserver(
                forName: .PDFViewPageChanged,
                object: pdfView,
                queue: .main
            ) { [weak self, weak pdfView] _ in
                MainActor.assumeIsolated {
                    guard let self, let pdfView, let doc = pdfView.document, let current = pdfView.currentPage else { return }
                    let idx = doc.index(for: current)
                    guard idx != NSNotFound, idx != self.parent.pageIndex else { return }
                    self.isUpdatingFromScroll = true
                    self.parent.pageIndex = idx
                    self.isUpdatingFromScroll = false
                }
            }
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }
    }
}
#endif
