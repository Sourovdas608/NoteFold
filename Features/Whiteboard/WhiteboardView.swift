import NotefoldCore
import SwiftUI
import SyncEngine

// MARK: - Screen 06: Infinite Whiteboard & Navigator Minimap (§4.4)

public struct WhiteboardCanvasView: View {
    let doc: NotefoldDocument
    @Bindable var state: NotefoldAppState
    @Environment(\.colorScheme) private var colorScheme
    @State private var zoomScale: CGFloat = 0.82
    @State private var baseZoomScale: CGFloat = 0.82
    @State private var panOffset: CGSize = .zero
    @GestureState private var dragDelta: CGSize = .zero
    @State private var undoneObjects: [WhiteboardObject] = []
    @State private var isDrawingInk = false
    @State private var viewportSize: CGSize = CGSize(width: 1024, height: 768)

    public init(doc: NotefoldDocument, state: NotefoldAppState) {
        self.doc = doc
        self.state = state
    }

    private var isDarkInverted: Bool {
        colorScheme == .dark && state.effectiveDarkPaperInverted
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack {
                PaperTemplateCanvas(template: .grid, isDarkInverted: isDarkInverted)
                    .ignoresSafeArea()

                // World-coordinate objects with spatial transform + draggable items
                ZStack(alignment: .topLeading) {
                    ForEach(state.whiteboardObjectsByDoc[doc.id] ?? []) { obj in
                        DraggableWhiteboardObjectView(object: obj, zoomScale: zoomScale) { newX, newY in
                            if var list = state.whiteboardObjectsByDoc[doc.id],
                               let idx = list.firstIndex(where: { $0.id == obj.id }) {
                                list[idx].worldBounds.x = newX
                                list[idx].worldBounds.y = newY
                                state.whiteboardObjectsByDoc[doc.id] = list
                                state.saveElementsAsync(docID: doc.id)
                                state.flashSavedIndicator()
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .scaleEffect(zoomScale, anchor: .topLeading)
                .offset(x: panOffset.width + dragDelta.width, y: panOffset.height + dragDelta.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture()
                        .updating($dragDelta) { value, state, _ in
                            state = value.translation
                        }
                        .onEnded { value in
                            panOffset.width += value.translation.width
                            panOffset.height += value.translation.height
                        }
                )
                .simultaneousGesture(
                    MagnificationGesture()
                        .onChanged { val in
                            zoomScale = min(max(0.15, baseZoomScale * val), 8.0)
                        }
                        .onEnded { _ in
                            baseZoomScale = zoomScale
                        }
                )

                // Optional freehand ink sketch overlay
                if isDrawingInk {
                    InkCanvasHostRepresentable(
                        docID: doc.id,
                        pageID: boardInkPageID,
                        state: state,
                        isDarkInverted: isDarkInverted
                    )
                    .id(boardInkPageID)
                }

                // Minimalist top chrome
                VStack {
                    HStack {
                        // Left title pill + zoom badge
                        HStack(spacing: 10) {
                            Button { state.activeDocumentID = nil } label: {
                                Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold))
                            }
                            Text(doc.title)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(NFColorToken.textPrimary)
                            Text("\(Int((zoomScale * 100).rounded()))%")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(NFColorToken.brandRoyalAzure)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(NFColorToken.brandRoyalAzure.opacity(0.14), in: Capsule())
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .nfGlassToolbar(cornerRadius: 20)

                        Spacer()

                        // Right collaborator avatars + Undo/Redo/Ink/Share
                        HStack(spacing: 10) {
                            HStack(spacing: -8) {
                                ForEach(state.collaborators) { person in
                                    Text(person.initials)
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 28, height: 28)
                                        .background(Color(nfHex: person.hueHex), in: Circle())
                                        .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                                        .accessibilityLabel("\(person.displayName), \(person.role.rawValue)")
                                }
                            }
                            Divider().frame(height: 20)
                            Button {
                                if isDrawingInk { state.performUndo() } else { undoBoardObject() }
                            } label: {
                                Image(systemName: "arrow.uturn.backward")
                            }
                            .accessibilityLabel("Undo whiteboard action")
                            Button {
                                if isDrawingInk { state.performRedo() } else { redoBoardObject() }
                            } label: {
                                Image(systemName: "arrow.uturn.forward")
                            }
                            .accessibilityLabel("Redo whiteboard action")
                            Button {
                                isDrawingInk.toggle()
                                if isDrawingInk { state.activeCanvasTool = .ink }
                            } label: {
                                Image(systemName: isDrawingInk ? "pencil.tip.crop.circle.fill" : "pencil.and.outline")
                                    .foregroundStyle(isDrawingInk ? NFColorToken.brandRoyalAzure : NFColorToken.textPrimary)
                            }
                            .accessibilityLabel(isDrawingInk ? "Exit freehand ink mode" : "Draw freehand ink on board")
                            Button { state.showPenStudioPopover.toggle() } label: {
                                Image(systemName: "slider.horizontal.below.circle.lefthalf.filled")
                            }
                            .accessibilityLabel("Open Pen Studio")
                            Button { addBoardSticky() } label: {
                                Image(systemName: "note.text.badge.plus")
                            }
                            Button { state.showExportSheet = true } label: {
                                Image(systemName: "square.and.arrow.up")
                            }
                        }
                        .foregroundStyle(NFColorToken.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .nfGlassToolbar(cornerRadius: 20)
                    }
                    .padding(16)

                    Spacer()

                    // Bottom-right Navigator Minimap Card (tracks panOffset + viewport size)
                    HStack {
                        Spacer()
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Navigator")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(NFColorToken.textSecondary)
                                Spacer()
                                Button("Fit to Screen") {
                                    withAnimation { zoomScale = 0.82; baseZoomScale = 0.82; panOffset = .zero }
                                }
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(NFColorToken.brandRoyalAzure)
                            }
                            let miniScale: CGFloat = 0.14
                            let worldOriginX = -(panOffset.width + dragDelta.width) / max(zoomScale, 0.15)
                            let worldOriginY = -(panOffset.height + dragDelta.height) / max(zoomScale, 0.15)
                            let vpW = (viewportSize.width / max(zoomScale, 0.15)) * miniScale
                            let vpH = (viewportSize.height / max(zoomScale, 0.15)) * miniScale
                            ZStack(alignment: .topLeading) {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(NFColorToken.surfaceCanvas)
                                    .frame(width: 170, height: 96)
                                ForEach(state.whiteboardObjectsByDoc[doc.id] ?? []) { obj in
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(Color(nfHex: obj.colorHex))
                                        .frame(width: max(8, obj.worldBounds.width * miniScale), height: max(6, obj.worldBounds.height * miniScale))
                                        .offset(x: obj.worldBounds.x * miniScale, y: obj.worldBounds.y * miniScale)
                                }
                                RoundedRectangle(cornerRadius: 4)
                                    .strokeBorder(NFColorToken.brandRoyalAzure, lineWidth: 1.5)
                                    .frame(width: max(12, vpW), height: max(10, vpH))
                                    .offset(x: worldOriginX * miniScale, y: worldOriginY * miniScale)
                            }
                            .frame(width: 170, height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: 8))

                            HStack {
                                Button {
                                    zoomScale = max(0.15, zoomScale - 0.15)
                                    baseZoomScale = zoomScale
                                } label: { Image(systemName: "minus") }
                                Spacer()
                                Text("\(Int((zoomScale * 100).rounded()))%")
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                Spacer()
                                Button {
                                    zoomScale = min(8.0, zoomScale + 0.15)
                                    baseZoomScale = zoomScale
                                } label: { Image(systemName: "plus") }
                            }
                            .foregroundStyle(NFColorToken.textPrimary)
                        }
                        .padding(12)
                        .frame(width: 194)
                        .nfGlassPanel(cornerRadius: NFRadius.card, interactiveBorder: true)
                        .padding(18)
                    }
                }

                if state.showPenStudioPopover {
                    PenStudioPopoverView(state: state)
                }
            }
            .onAppear { viewportSize = geo.size }
            .onChange(of: geo.size) { _, newSize in viewportSize = newSize }
        }
    }

    private var boardInkPageID: UUID {
        state.pagesByDoc[doc.id]?.first?.id ?? doc.id
    }

    private func addBoardSticky() {
        var list = state.whiteboardObjectsByDoc[doc.id] ?? []
        let n = list.count
        list.append(WhiteboardObject(
            kind: .sticky,
            worldBounds: NFRect(x: 160 + Double(n * 30), y: 260 + Double(n * 24), width: 200, height: 110),
            zIndex: 2,
            text: "New brainstorming node",
            colorHex: NFColorToken.SemanticHex.stickyYellow
        ))
        undoneObjects.removeAll()
        state.whiteboardObjectsByDoc[doc.id] = list
        state.saveElementsAsync(docID: doc.id)
        state.flashSavedIndicator()
    }

    private func undoBoardObject() {
        guard var list = state.whiteboardObjectsByDoc[doc.id], let removed = list.popLast() else { return }
        undoneObjects.append(removed)
        state.whiteboardObjectsByDoc[doc.id] = list
        state.saveElementsAsync(docID: doc.id)
        state.flashSavedIndicator()
    }

    private func redoBoardObject() {
        guard let restored = undoneObjects.popLast() else { return }
        var list = state.whiteboardObjectsByDoc[doc.id] ?? []
        list.append(restored)
        state.whiteboardObjectsByDoc[doc.id] = list
        state.saveElementsAsync(docID: doc.id)
        state.flashSavedIndicator()
    }
}

struct DraggableWhiteboardObjectView: View {
    let object: WhiteboardObject
    let zoomScale: CGFloat
    let onMoved: (Double, Double) -> Void
    @GestureState private var itemDrag: CGSize = .zero

    var body: some View {
        WhiteboardObjectView(object: object)
            .offset(
                x: object.worldBounds.x + itemDrag.width / max(zoomScale, 0.15),
                y: object.worldBounds.y + itemDrag.height / max(zoomScale, 0.15)
            )
            .gesture(
                DragGesture()
                    .updating($itemDrag) { value, state, _ in
                        state = value.translation
                    }
                    .onEnded { value in
                        let nx = object.worldBounds.x + Double(value.translation.width / max(zoomScale, 0.15))
                        let ny = object.worldBounds.y + Double(value.translation.height / max(zoomScale, 0.15))
                        onMoved(nx, ny)
                    }
            )
    }
}

struct WhiteboardObjectView: View {
    let object: WhiteboardObject

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if object.kind == .frame {
                Text(object.text.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(NFColorToken.brandIndigo)
                Spacer()
            } else {
                Text(object.text)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(NFColorToken.inkOnLightPastel)
                Spacer()
            }
        }
        .padding(12)
        .frame(width: object.worldBounds.width, height: object.worldBounds.height, alignment: .topLeading)
        .background(Color(nfHex: object.colorHex).opacity(object.kind == .frame ? 0.55 : 0.96), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(object.kind == .frame ? NFColorToken.brandRoyalAzure.opacity(0.45) : Color.black.opacity(0.08),
                              style: object.kind == .frame ? StrokeStyle(lineWidth: 1.5, dash: [6, 4]) : StrokeStyle(lineWidth: 1))
        )
        .shadow(color: .black.opacity(object.kind == .frame ? 0 : 0.1), radius: 8, x: 0, y: 4)
    }
}
