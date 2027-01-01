import InkEngine
import NotefoldCore
import SwiftUI
#if canImport(PencilKit) && canImport(UIKit)
import PencilKit
import UIKit
#endif

// MARK: - Screens 04 & 05: Notebook Canvas + Smart Paper Inversion + Pen Studio Popover

public struct NotebookCanvasView: View {
    let doc: NotefoldDocument
    @Bindable var state: NotefoldAppState
    @Environment(\.colorScheme) private var colorScheme
    @State private var rulerAngleDegrees: Double = 0

    public init(doc: NotefoldDocument, state: NotefoldAppState) {
        self.doc = doc
        self.state = state
    }

    private var isDarkInverted: Bool {
        colorScheme == .dark && state.effectiveDarkPaperInverted
    }

    public var body: some View {
        ZStack {
            NFColorToken.surfaceCanvas.ignoresSafeArea()

            VStack(spacing: 0) {
                if !state.isPresentationMode {
                    canvasHeader
                }

                ZStack(alignment: dockAlignment) {
                    // Main writing surface
                    GeometryReader { geo in
                        ZStack {
                            PaperTemplateCanvas(
                                template: state.activePage?.template ?? doc.defaultTemplate,
                                isDarkInverted: isDarkInverted
                            )

                            // Low-latency ink engine (PencilKit P0-P2 or Metal 3 Phase 3 behind InkEngine protocol)
                            if let page = state.activePage {
                                InkCanvasHostRepresentable(
                                    docID: doc.id,
                                    pageID: page.id,
                                    state: state,
                                    isDarkInverted: isDarkInverted
                                )
                                .id(page.id)
                            }

                            // Movable Sticky Notes overlay
                            ForEach(state.stickiesByDoc[doc.id] ?? []) { note in
                                StickyNoteCardView(note: note) { updated in
                                    if var list = state.stickiesByDoc[doc.id], let idx = list.firstIndex(where: { $0.id == updated.id }) {
                                        list[idx] = updated
                                        state.stickiesByDoc[doc.id] = list
                                        state.saveElementsAsync(docID: doc.id)
                                    }
                                }
                                .position(x: min(max(130, note.frame.midX), geo.size.width - 130),
                                          y: min(max(110, note.frame.midY), geo.size.height - 100))
                            }

                            // Active Recall Washi Tape Strips
                            ForEach(state.tapesByDoc[doc.id] ?? []) { tape in
                                WashiTapeStripView(item: tape) {
                                    if var list = state.tapesByDoc[doc.id], let idx = list.firstIndex(where: { $0.id == tape.id }) {
                                        list[idx].isRevealed.toggle()
                                        state.tapesByDoc[doc.id] = list
                                        state.saveElementsAsync(docID: doc.id)
                                    }
                                }
                                .position(x: min(max(160, tape.frame.midX), geo.size.width - 160),
                                          y: min(max(120, tape.frame.midY), geo.size.height - 80))
                            }

                            // Ruler Tool Overlay
                            if state.showRulerOverlay {
                                RulerOverlayView(angleDegrees: $rulerAngleDegrees)
                            }

                            // Page number badge + Zoom window carriage
                            VStack {
                                Spacer()
                                HStack {
                                    pageStripPill
                                    Spacer()
                                    if state.activeCanvasTool == .eraser {
                                        eraserModeBadge
                                    }
                                }
                                .padding(16)
                                if state.showZoomWindow {
                                    zoomWindowCarriage
                                }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: NFRadius.card, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: NFRadius.card, style: .continuous).strokeBorder(NFColorToken.borderSubtle, lineWidth: 0.7))
                        .padding(.horizontal, 14)
                        .padding(.bottom, 12)
                        .padding(.top, state.dockPosition == .top ? 70 : 12)
                    }

                    // Dockable Floating Ink Toolbar (Top / Bottom / Left / Right + Left-Handed Mirror)
                    if !state.isPresentationMode {
                        FloatingInkToolbar(state: state)
                            .padding(14)
                    }

                    // Pen Studio Popover (300 pt wide)
                    if state.showPenStudioPopover {
                        PenStudioPopoverView(state: state)
                            .padding(.top, 68)
                            .padding(.horizontal, 24)
                    }

                    // Noteful-Style Layers Drawer
                    if state.showLayersPanel {
                        LayersPanelOverlay(doc: doc, state: state)
                            .padding(.top, 68)
                            .padding(.trailing, 18)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    }
                }
            }
        }
    }

    private var dockAlignment: Alignment {
        if state.leftHandedMirror && state.dockPosition == .right { return .leading }
        switch state.dockPosition {
        case .top: return .top
        case .bottom: return .bottom
        case .left: return .leading
        case .right: return .trailing
        }
    }

    private var canvasHeader: some View {
        HStack(spacing: 10) {
            Button { state.isSidebarVisible.toggle() } label: {
                Image(systemName: "sidebar.left").frame(width: 38, height: 38)
            }
            Button { state.activeDocumentID = nil } label: {
                Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold)).frame(width: 36, height: 38)
            }
            .accessibilityLabel("Back to Library")

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 8) {
                    Text(doc.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(NFColorToken.textPrimary)
                        .lineLimit(1)
                    // Emerald Active Note pill
                    Text("Active Note")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(NFColorToken.statusSuccess)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(NFColorToken.statusSuccess.opacity(0.14), in: Capsule())

                    // Contextual Saved / Offline indicator (only when real state changes)
                    if let saved = state.saveIndicatorLabel {
                        Label(saved, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(NFColorToken.statusSuccess)
                    }
                    if state.isOfflineSimulated {
                        Label("Offline", systemImage: "wifi.slash")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(NFColorToken.statusWarning)
                    }
                }
                Text("Page \(state.activePageIndex + 1) of \(state.pagesByDoc[doc.id]?.count ?? 1) • \(state.activeInkBackend == .metal3 ? "Metal 3 Engine" : "PencilKit")")
                    .font(.system(size: 11))
                    .foregroundStyle(NFColorToken.textSecondary)
            }
            Spacer()

            Button { state.performUndo() } label: {
                Image(systemName: "arrow.uturn.backward").frame(width: 36, height: 38)
            }
            .accessibilityLabel("Undo")

            Button { state.performRedo() } label: {
                Image(systemName: "arrow.uturn.forward").frame(width: 36, height: 38)
            }
            .accessibilityLabel("Redo")

            Button { state.isAIDrawerOpen.toggle() } label: {
                Image(systemName: "sparkles")
                    .foregroundStyle(state.isAIDrawerOpen ? NFColorToken.accentVioletText : NFColorToken.textPrimary)
                    .frame(width: 38, height: 38)
            }
            .accessibilityLabel("Toggle AI Study Agent")

            Button { state.showHistorySheet = true } label: {
                Image(systemName: "clock.arrow.circlepath").frame(width: 38, height: 38)
            }
            .accessibilityLabel("Per-page Version History")

            Button { state.showExportSheet = true } label: {
                Image(systemName: "square.and.arrow.up").frame(width: 38, height: 38)
            }
            .accessibilityLabel("Export")

            Menu {
                Button("Add Page", systemImage: "doc.badge.plus") { state.addPageToActiveDocument() }
                Button("Toggle Ruler", systemImage: "ruler") { state.showRulerOverlay.toggle() }
                Button("Toggle Zoom Window", systemImage: "plus.magnifyingglass") { state.showZoomWindow.toggle() }
                Button("Reset All Tape Strips", systemImage: "arrow.counterclockwise") { state.resetAllTapeStrips(in: doc.id) }
                Button("Save Checkpoint", systemImage: "flag") { state.saveHistoryCheckpoint(summary: "Manual checkpoint") }
                Button("Toggle Layers", systemImage: "square.3.layers.3d") { state.showLayersPanel.toggle() }
                if doc.type == .quickNote {
                    Button("Merge into Notebook...", systemImage: "arrow.triangle.merge") { state.showQuickNoteMergeSheet = true }
                }
                Divider()
                                Button(doc.disableDarkPaperInversion ? "Enable Smart Paper Inversion" : "Disable Smart Paper Inversion", systemImage: "circle.lefthalf.filled") {
                    state.setDarkPaperInversionDisabled(!doc.disableDarkPaperInversion, for: doc.id)
                }
                Button("Presentation Mode", systemImage: "play.rectangle") { state.isPresentationMode.toggle() }
            } label: {
                Image(systemName: "ellipsis.circle").frame(width: 38, height: 38)
            }
        }
        .foregroundStyle(NFColorToken.textPrimary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var pageStripPill: some View {
        let count = state.pagesByDoc[doc.id]?.count ?? 1
        return HStack(spacing: 8) {
            Button {
                state.activePageIndex = max(0, state.activePageIndex - 1)
                state.refreshHistoryRevisions()
            } label: {
                Image(systemName: "chevron.left").frame(width: 28, height: 28)
            }
            .disabled(state.activePageIndex == 0)

            Text("\(state.activePageIndex + 1) / \(count)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(NFColorToken.textPrimary)

            Button {
                if state.activePageIndex + 1 < count {
                    state.activePageIndex += 1
                    state.refreshHistoryRevisions()
                } else {
                    state.addPageToActiveDocument()
                }
            } label: {
                Image(systemName: state.activePageIndex + 1 < count ? "chevron.right" : "plus").frame(width: 28, height: 28)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .nfGlassToolbar(cornerRadius: 16)
    }

    private var eraserModeBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: "eraser.fill")
            Text("\(state.eraserMode.rawValue) • \(state.eraserFilter.rawValue)")
        }
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(NFColorToken.brandIndigo)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .nfGlassToolbar(cornerRadius: 16)
    }

    private var zoomWindowCarriage: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("ZOOM WRITING WINDOW (Auto-Advance Carriage)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(NFColorToken.textSecondary)
                Spacer()
                Button("Close") { state.showZoomWindow = false }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NFColorToken.brandRoyalAzure)
            }
            ZStack(alignment: .trailing) {
                PaperTemplateCanvas(template: .ruled, isDarkInverted: isDarkInverted)
                    .frame(height: 110)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                Rectangle()
                    .fill(NFColorToken.brandRoyalAzure.opacity(0.18))
                    .frame(width: 58, height: 110)
                    .overlay(Text("→ Wrap").font(.system(size: 10, weight: .bold)).foregroundStyle(NFColorToken.brandRoyalAzure))
            }
        }
        .padding(12)
        .nfGlassPanel(cornerRadius: 16, interactiveBorder: true)
        .padding(.horizontal, 18)
        .padding(.bottom, 14)
    }
}

// MARK: - Floating 52pt Ink Toolbar (Custom 13 SVG Icons + Quick Colors)

public struct FloatingInkToolbar: View {
    @Bindable var state: NotefoldAppState

    public init(state: NotefoldAppState) {
        self.state = state
    }

    private var isVertical: Bool {
        state.dockPosition == .left || state.dockPosition == .right
    }

    public var body: some View {
        let layout = isVertical ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        layout {
            NFToolIconButton(assetName: "nf_fountain_pen", systemName: "pencil.tip", label: "Fountain Pen", isActive: state.activeCanvasTool == .ink && state.activePreset.tool == .fountain) {
                selectTool(.fountain)
            }
            NFToolIconButton(assetName: "nf_brush_pen", systemName: "paintbrush.pointed", label: "Brush Pen", isActive: state.activeCanvasTool == .ink && state.activePreset.tool == .calligraphyBrush) {
                selectTool(.calligraphyBrush)
            }
            NFToolIconButton(assetName: "nf_graphite_pencil", systemName: "pencil", label: "Shading Pencil", isActive: state.activeCanvasTool == .ink && state.activePreset.tool == .graphitePencil) {
                selectTool(.graphitePencil)
            }
            NFToolIconButton(assetName: "nf_chisel_highlighter", systemName: "highlighter", label: "Smart Highlighter", isActive: state.activeCanvasTool == .ink && state.activePreset.tool == .smartHighlighter) {
                selectTool(.smartHighlighter)
            }
            // One-shot element inserts keep the active ink/eraser tool intact instead of falling back to pen.
            NFToolIconButton(assetName: "nf_tape_tool", systemName: "rectangle.striped.horizontal", label: "Insert Tape Strip", isActive: false) {
                if let id = state.activeDocumentID { state.addTapeStrip(to: id) }
            }
            NFToolIconButton(assetName: "nf_freeform_lasso", systemName: "lasso", label: "Lasso Selection", isActive: state.activeCanvasTool == .lasso) {
                state.activeCanvasTool = .lasso
            }
            NFToolIconButton(assetName: "nf_precision_eraser", systemName: "eraser", label: "Multi-Mode Eraser", isActive: state.activeCanvasTool == .eraser) {
                state.activeCanvasTool = .eraser
            }
            NFToolIconButton(assetName: "nf_sticky_note", systemName: "note.text", label: "Insert Sticky Note", isActive: false) {
                if let id = state.activeDocumentID { state.addStickyNote(to: id) }
            }

            Divider().frame(width: isVertical ? 26 : 1, height: isVertical ? 1 : 24)

            if !isVertical {
                HStack(spacing: 6) {
                    ForEach(NFColorToken.quickInkSwatches, id: \.self) { hex in
                        Button {
                            var p = state.activePreset
                            p.colorHex = hex
                            state.activePreset = p
                            state.activeCanvasTool = .ink
                        } label: {
                            Circle()
                                .fill(Color(nfHex: hex))
                                .frame(width: 22, height: 22)
                                .overlay(
                                    Circle().strokeBorder(.white, lineWidth: state.activePreset.colorHex.uppercased() == hex ? 2.5 : 0)
                                )
                                .overlay(
                                    Circle().strokeBorder(NFColorToken.borderInteractive.opacity(0.6), lineWidth: 1)
                                )
                        }
                        .frame(width: 30, height: 40)
                        .accessibilityLabel("Ink color \(hex)")
                    }
                }
            }

            Button {
                state.showPenStudioPopover.toggle()
            } label: {
                Image(systemName: "slider.horizontal.below.circle.lefthalf.filled")
                    .font(.system(size: 17))
                    .foregroundStyle(state.showPenStudioPopover ? NFColorToken.brandRoyalAzure : NFColorToken.textPrimary)
                    .frame(width: 40, height: 44)
            }
            .accessibilityLabel("Open Pen Studio")
        }
        .padding(.horizontal, isVertical ? 6 : 10)
        .padding(.vertical, isVertical ? 10 : 4)
        .nfGlassToolbar(cornerRadius: NFRadius.toolbar)
    }

    private func selectTool(_ kind: InkToolKind) {
        if state.activeCanvasTool == .ink && state.activePreset.tool == kind {
            state.showPenStudioPopover.toggle()
        } else {
            state.activeCanvasTool = .ink
            if let idx = state.penPresets.firstIndex(where: { $0.tool == kind }) {
                state.activePresetIndex = idx
            } else {
                var p = state.activePreset; p.tool = kind; state.activePreset = p
            }
        }
    }
}

// MARK: - Pen Studio Popover (300 pt wide, §4.4)

public struct PenStudioPopoverView: View {
    @Bindable var state: NotefoldAppState
    private let gridTools: [InkToolKind] = [.fountain, .ballpoint, .calligraphyBrush, .graphitePencil, .fineliner, .smartHighlighter]

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Pen Studio")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(NFColorToken.textPrimary)
                Spacer()
                Button { state.showPenStudioPopover = false } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(NFColorToken.textSecondary)
                }
            }

            // 2x3 Pen Types Grid
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(gridTools) { kind in
                    let active = state.activePreset.tool == kind
                    Button {
                        var p = state.activePreset
                        p.tool = kind
                        state.activePreset = p
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: active ? "checkmark.circle.fill" : "pencil.tip")
                                .foregroundStyle(active ? NFColorToken.brandRoyalAzure : NFColorToken.textPrimary)
                            Text(kind.displayName)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(NFColorToken.textPrimary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(active ? NFColorToken.brandRoyalAzure.opacity(0.14) : NFColorToken.surfaceCanvas, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(active ? NFColorToken.brandRoyalAzure : NFColorToken.borderInteractive.opacity(0.4), lineWidth: active ? 1.5 : 0.8))
                    }
                    .buttonStyle(.plain)
                }
            }

            // Width slider
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Stroke Width").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text(String(format: "%.1f pt", state.activePreset.widthPt)).font(.system(size: 12)).foregroundStyle(NFColorToken.textSecondary)
                }
                Slider(value: Binding(
                    get: { state.activePreset.widthPt },
                    set: { var p = state.activePreset; p.widthPt = $0; state.activePreset = p }
                ), in: 0.5...20.0)
            }

            // Stabilization (1-Euro Filter — Phase 3 Metal 3)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Stabilization (1-Euro)").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text("\(Int((state.activePreset.stabilization * 100).rounded()))%").font(.system(size: 12)).foregroundStyle(NFColorToken.brandRoyalAzure)
                }
                Slider(value: Binding(
                    get: { state.activePreset.stabilization },
                    set: { var p = state.activePreset; p.stabilization = $0; state.activePreset = p }
                ), in: 0...1)
                Text("Active on Custom Metal 3 engine (switch in Settings).")
                    .font(.system(size: 10))
                    .foregroundStyle(NFColorToken.textSecondary)
            }

            Toggle("Pressure Sensitivity", isOn: Binding(
                get: { state.activePreset.pressureSensitivity },
                set: { var p = state.activePreset; p.pressureSensitivity = $0; state.activePreset = p }
            ))
            .font(.system(size: 12, weight: .semibold))

            HStack {
                Image(systemName: "rotate.3d")
                    .foregroundStyle(NFColorToken.accentCyanText)
                Text("Tilt: 42° • Barrel Roll: Active")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(NFColorToken.textSecondary)
                Spacer()
                Text(state.activePreset.colorHex)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(NFColorToken.textPrimary)
            }

            Button {
                state.showToast("Saved preset: \(state.activePreset.name)")
                state.showPenStudioPopover = false
            } label: {
                Label("Save Preset • \(state.activePreset.name)", systemImage: "star.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(NFColorToken.brandRoyalAzureFill, in: Capsule())
            }
        }
        .padding(16)
        .frame(width: 300)
        .nfGlassPanel(cornerRadius: NFRadius.card, interactiveBorder: true)
    }
}

// MARK: - Sticky Note, Ruler & Layers Overlays

struct StickyNoteCardView: View {
    let note: StickyNoteItem
    let onChange: (StickyNoteItem) -> Void
    @State private var draftBody: String

    init(note: StickyNoteItem, onChange: @escaping (StickyNoteItem) -> Void) {
        self.note = note
        self.onChange = onChange
        self._draftBody = State(initialValue: note.body)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(NFColorToken.amberAccent)
                Text(note.title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(NFColorToken.inkOnLightPastel)
                Spacer()
                if note.isStarred {
                    Image(systemName: "star.fill").font(.system(size: 11)).foregroundStyle(NFColorToken.amberAccent)
                }
            }
            ZStack(alignment: .topLeading) {
                if draftBody.isEmpty {
                    Text("Tap to edit sticky note…")
                        .font(.system(size: 12))
                        .foregroundStyle(NFColorToken.inkOnLightPastel.opacity(0.55))
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: Binding(
                    get: { draftBody },
                    set: { newVal in
                        draftBody = newVal
                        var updated = note
                        updated.body = newVal
                        onChange(updated)
                    }
                ))
                .scrollContentBackground(.hidden)
                .font(.system(size: 12))
                .foregroundStyle(NFColorToken.inkOnLightPastel)
            }
        }
        .padding(10)
        .frame(width: note.frame.width, height: note.frame.height)
        .background(NFColorToken.stickyYellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.14), radius: 8, x: 0, y: 4)
        .onChange(of: note.body) { _, newValue in
            if draftBody != newValue { draftBody = newValue }
        }
    }
}

struct RulerOverlayView: View {
    @Binding var angleDegrees: Double

    var body: some View {
        HStack {
            Text(String(format: "%.0f°", angleDegrees))
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(NFColorToken.brandIndigo)
                .padding(.horizontal, 10)
            Spacer()
            Slider(value: $angleDegrees, in: -90...90).frame(width: 140)
            Spacer()
            Image(systemName: "ruler").foregroundStyle(NFColorToken.textSecondary)
                .padding(.trailing, 10)
        }
        .frame(width: 440, height: 48)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(NFColorToken.borderInteractive, lineWidth: 1))
        .rotationEffect(.degrees(angleDegrees))
    }
}

struct LayersPanelOverlay: View {
    let doc: NotefoldDocument
    @Bindable var state: NotefoldAppState

    var body: some View {
        let layers = state.activePage?.layers ?? [Layer(name: "Layer 1")]
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Layers").font(.system(size: 15, weight: .bold))
                Spacer()
                Button("+ Add") {
                    guard var pages = state.pagesByDoc[doc.id], state.activePageIndex < pages.count else { return }
                    pages[state.activePageIndex].layers.append(Layer(name: "Layer \(layers.count + 1)", zIndex: layers.count))
                    state.pagesByDoc[doc.id] = pages
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(NFColorToken.brandRoyalAzure)
                Button { state.showLayersPanel = false } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(NFColorToken.textSecondary)
                }
            }
            ForEach(layers.reversed()) { layer in
                HStack {
                    Image(systemName: layer.isVisible ? "eye" : "eye.slash")
                        .foregroundStyle(NFColorToken.textSecondary)
                    Text(layer.name).font(.system(size: 13, weight: .medium))
                    Spacer()
                    Text("\(Int((layer.opacity * 100).rounded()))%")
                        .font(.system(size: 11)).foregroundStyle(NFColorToken.textSecondary)
                    if layer.isLocked {
                        Image(systemName: "lock.fill").font(.system(size: 11)).foregroundStyle(NFColorToken.statusWarning)
                    }
                }
                .padding(8)
                .background(NFColorToken.surfaceCanvas, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(14)
        .frame(width: 240)
        .nfGlassPanel(cornerRadius: NFRadius.card, interactiveBorder: true)
    }
}

// MARK: - UIKit Ink Canvas Host (Switches cleanly between PencilKit & Metal 3!)

struct InkCanvasHostRepresentable: View {
    let docID: UUID
    let pageID: UUID
    @Bindable var state: NotefoldAppState
    let isDarkInverted: Bool

    var body: some View {
        #if canImport(PencilKit) && canImport(UIKit)
        if state.activeInkBackend == .metal3 {
            MetalInkCanvasHost(pageID: pageID, state: state, isDarkInverted: isDarkInverted)
        } else {
            PencilKitCanvasHost(docID: docID, pageID: pageID, state: state, isDarkInverted: isDarkInverted)
        }
        #else
        Color.clear
        #endif
    }
}

#if canImport(PencilKit) && canImport(UIKit)
struct PencilKitCanvasHost: UIViewRepresentable {
    let docID: UUID
    let pageID: UUID
    @Bindable var state: NotefoldAppState
    let isDarkInverted: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = state.allowsFingerDrawing ? .anyInput : .pencilOnly
        canvas.overrideUserInterfaceStyle = isDarkInverted ? .dark : .light
        canvas.delegate = context.coordinator
        if let raw = state.pkDataByPage[pageID] {
            canvas.drawing = PencilKitToolFactory.deserialize(data: raw)
        }
        context.coordinator.loadedPageID = pageID
        canvas.tool = PencilKitToolFactory.makePKTool(
            activeTool: state.activeCanvasTool,
            preset: state.activePreset,
            eraserMode: state.eraserMode
        )
        registerUndo(for: canvas)
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.loadedPageID != pageID {
            context.coordinator.loadedPageID = pageID
            if let raw = state.pkDataByPage[pageID] {
                canvas.drawing = PencilKitToolFactory.deserialize(data: raw)
            } else {
                canvas.drawing = PKDrawing()
            }
            canvas.undoManager?.removeAllActions()
        }
        canvas.drawingPolicy = state.allowsFingerDrawing ? .anyInput : .pencilOnly
        canvas.overrideUserInterfaceStyle = isDarkInverted ? .dark : .light
        canvas.tool = PencilKitToolFactory.makePKTool(
            activeTool: state.activeCanvasTool,
            preset: state.activePreset,
            eraserMode: state.eraserMode
        )
        registerUndo(for: canvas)
    }

    private func registerUndo(for canvas: PKCanvasView) {
        state.registerCanvasUndoHandlers(
            undo: { [weak canvas] in canvas?.undoManager?.undo() },
            redo: { [weak canvas] in canvas?.undoManager?.redo() },
            canUndo: { [weak canvas] in canvas?.undoManager?.canUndo ?? false },
            canRedo: { [weak canvas] in canvas?.undoManager?.canRedo ?? false },
            clearUndo: { [weak canvas] in canvas?.undoManager?.removeAllActions() }
        )
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var parent: PencilKitCanvasHost
        var loadedPageID: UUID?
        init(_ parent: PencilKitCanvasHost) { self.parent = parent }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            let data = PencilKitToolFactory.serialize(drawing: canvasView.drawing)
            let docID = parent.docID
            let pageID = parent.pageID
            Task { @MainActor in
                parent.state.savePencilKitData(data, docID: docID, pageID: pageID)
                parent.state.undoRevisionTick += 1
            }
        }
    }
}

struct MetalInkCanvasHost: UIViewRepresentable {
    let pageID: UUID
    @Bindable var state: NotefoldAppState
    let isDarkInverted: Bool

    func makeCoordinator() -> Coordinator { Coordinator(pageID: pageID) }

    func makeUIView(context: Context) -> MetalInkCanvasView {
        let view = MetalInkCanvasView()
        view.activePreset = state.activePreset
        view.isDarkPaperInverted = isDarkInverted
        view.allowsFingerDrawing = state.allowsFingerDrawing
        view.batterySaverMode = state.batterySaverMode
        let initialStrokes = state.strokesByPage[pageID] ?? []
        view.loadStrokes(initialStrokes)
        context.coordinator.loadedPageID = pageID
        context.coordinator.lastSyncedStrokeIDs = initialStrokes.map(\.id)
        let coordinator = context.coordinator
        view.onStrokeCommitted = { stroke in
            guard let targetPageID = coordinator.loadedPageID else { return }
            Task { @MainActor in
                coordinator.lastSyncedStrokeIDs.append(stroke.id)
                state.commitStroke(stroke, pageID: targetPageID)
                state.undoRevisionTick += 1
            }
        }
        view.onStrokesChanged = { strokes in
            guard let targetPageID = coordinator.loadedPageID else { return }
            let docID = state.activeDocumentID ?? UUID()
            Task { @MainActor in
                coordinator.lastSyncedStrokeIDs = strokes.map(\.id)
                state.replaceStrokes(strokes, docID: docID, pageID: targetPageID)
                state.undoRevisionTick += 1
            }
        }
        registerUndo(for: view)
        return view
    }

    func updateUIView(_ view: MetalInkCanvasView, context: Context) {
        view.activePreset = state.activePreset
        view.isDarkPaperInverted = isDarkInverted
        view.allowsFingerDrawing = state.allowsFingerDrawing
        view.batterySaverMode = state.batterySaverMode
        let expectedStrokes = state.strokesByPage[pageID] ?? []
        let expectedIDs = expectedStrokes.map(\.id)
        if context.coordinator.loadedPageID != pageID || context.coordinator.lastSyncedStrokeIDs != expectedIDs {
            context.coordinator.loadedPageID = pageID
            context.coordinator.lastSyncedStrokeIDs = expectedIDs
            view.loadStrokes(expectedStrokes)
        }
        registerUndo(for: view)
    }

    private func registerUndo(for view: MetalInkCanvasView) {
        state.registerCanvasUndoHandlers(
            undo: { [weak view] in _ = view?.undoLastStroke() },
            redo: { [weak view] in _ = view?.redoLastStroke() },
            canUndo: { [weak view] in view?.canUndo ?? false },
            canRedo: { [weak view] in view?.canRedo ?? false },
            clearUndo: { [weak view] in view?.clearUndoRedo() }
        )
    }

    final class Coordinator {
        var loadedPageID: UUID?
        var lastSyncedStrokeIDs: [UUID] = []
        init(pageID: UUID) { self.loadedPageID = pageID }
    }
}
#endif
