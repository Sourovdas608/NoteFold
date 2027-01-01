import NotefoldCore
import SwiftUI
import TypedDocEngine

// MARK: - Screen 08: Typed Text Document Editor (Blocks, /Slash Menu, LaTeX, /calc, AI Diff Sidebar)

public struct TypedDocEditorView: View {
    let doc: NotefoldDocument
    @Bindable var state: NotefoldAppState
    @State private var showSlashMenu = false
    @State private var slashQuery = ""
    @State private var selectedTone = "Academic"
    @State private var aiPrompt = ""
    @State private var undoStackBlocks: [[TypedBlock]] = []
    @State private var selectedParagraphIndex: Int? = nil
    @State private var activeSketchBlockID: UUID? = nil

    public init(doc: NotefoldDocument, state: NotefoldAppState) {
        self.doc = doc
        self.state = state
    }

    public var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                formattingRibbon

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack {
                            Button { state.activeDocumentID = nil } label: {
                                Label("Library", systemImage: "chevron.left")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(NFColorToken.textSecondary)
                            }
                            Spacer()
                            if let saved = state.saveIndicatorLabel {
                                Label(saved, systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(NFColorToken.statusSuccess)
                            }
                        }

                        Text(doc.title)
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(NFColorToken.textPrimary)

                        Text("Edited just now • 4 min read • Block Editor (Bangla & RTL ready)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(NFColorToken.textSecondary)

                        let blocks = state.typedBlocksByDoc[doc.id] ?? []
                        ForEach(Array(blocks.enumerated()), id: \.element.id) { idx, block in
                            blockView(block: block, index: idx)
                        }

                        if showSlashMenu {
                            slashCommandPalette
                        }

                        Button {
                            showSlashMenu.toggle()
                        } label: {
                            Label("Type / or tap to insert block", systemImage: "plus.circle")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(NFColorToken.brandRoyalAzure)
                                .padding(.vertical, 8)
                        }
                    }
                    .padding(32)
                    .frame(maxWidth: 820, alignment: .leading)
                }
                .frame(maxWidth: .infinity)
                .background(NFColorToken.surfaceElevated)
            }

            if state.isAIDrawerOpen {
                aiWritingDiffSidebar
            }
        }
    }

    private var formattingRibbon: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ribbonButton("Heading", icon: "textformat.size") { appendBlock(TypedBlock(kind: .heading2, text: "New Section")) }
                ribbonButton("Bold", icon: "bold") { toggleWrapActiveParagraph(marker: "**", label: "Bold") }
                ribbonButton("Italic", icon: "italic") { toggleWrapActiveParagraph(marker: "*", label: "Italic") }
                if !undoStackBlocks.isEmpty {
                    ribbonButton("Undo", icon: "arrow.uturn.backward") {
                        guard let prev = undoStackBlocks.popLast() else { return }
                        state.typedBlocksByDoc[doc.id] = prev
                        state.saveTypedBlocksAsync(docID: doc.id)
                    }
                }
                ribbonButton("Checklist", icon: "checklist") { appendBlock(TypedBlock(kind: .checklist, text: "Action item")) }
                ribbonButton("Table", icon: "tablecells") {
                    appendBlock(TypedBlock(kind: .table, tableRows: [["Column A", "Column B"], ["Value 1", "Value 2"]]))
                }
                ribbonButton("Σ Math", icon: "sum") {
                    appendBlock(TypedBlock(kind: .latexMath, text: "E = m c^2"))
                }
                ribbonButton("/calc", icon: "function") {
                    appendBlock(TypedBlock(kind: .unitCalc, text: "5 km + 300 m -> km", calcResultText: "5.3 km"))
                }
                ribbonButton("Sketch", icon: "scribble") {
                    appendBlock(TypedBlock(kind: .inlineSketch, text: "Inline Apple Pencil sketch"))
                }
                Divider().frame(height: 22)
                Button {
                    state.isAIDrawerOpen.toggle()
                    if state.isAIDrawerOpen {
                        let blocks = state.typedBlocksByDoc[doc.id] ?? []
                        let targetIdx = selectedParagraphIndex.flatMap { $0 < blocks.count && blocks[$0].kind == .paragraph ? $0 : nil }
                            ?? blocks.firstIndex(where: { $0.kind == .paragraph })
                        selectedParagraphIndex = targetIdx
                        if let idx = targetIdx {
                            let src = blocks[idx].text
                            state.aiDraftRewrite = (
                                original: src,
                                suggested: suggestedRewrite(for: src, tone: selectedTone),
                                tone: selectedTone
                            )
                        } else {
                            state.aiDraftRewrite = nil
                        }
                    }
                } label: {
                    Label("AI Assist", systemImage: "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NFColorToken.accentVioletText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(NFColorToken.accentVioletText.opacity(0.12), in: Capsule())
                }
                Button {
                    let md = MarkdownCodec.export(title: doc.title, blocks: state.typedBlocksByDoc[doc.id] ?? [])
                    state.showToast("Prepared Markdown export (\(md.count) chars).")
                    state.showExportSheet = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .foregroundStyle(NFColorToken.textPrimary)
                        .frame(width: 34, height: 34)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(NFColorToken.surfaceCanvas)
        .overlay(alignment: .bottom) { Rectangle().fill(NFColorToken.borderSubtle).frame(height: 0.5) }
    }

    private func ribbonButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(NFColorToken.textPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(NFColorToken.surfaceElevated, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(NFColorToken.borderInteractive.opacity(0.45), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func blockView(block: TypedBlock, index: Int) -> some View {
        switch block.kind {
        case .heading1, .heading2, .heading3:
            Text(block.text)
                .font(.system(size: block.kind == .heading1 ? 24 : (block.kind == .heading2 ? 19 : 16), weight: .bold))
                .foregroundStyle(NFColorToken.textPrimary)
        case .paragraph:
            TextEditor(text: blockTextBinding(index))
                .scrollContentBackground(.hidden)
                .font(.system(size: 15))
                .foregroundStyle(NFColorToken.textPrimary)
                .frame(minHeight: 56)
                .environment(\.layoutDirection, ScriptDirectionHelper.containsRTL(block.text) ? .rightToLeft : .leftToRight)
                .onTapGesture { selectedParagraphIndex = index }
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(selectedParagraphIndex == index && state.isAIDrawerOpen ? NFColorToken.accentVioletText.opacity(0.6) : Color.clear, lineWidth: 1)
                )
        case .callout:
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill").foregroundStyle(NFColorToken.brandRoyalAzure)
                    TextField("Callout title", text: blockCalloutTitleBinding(index))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(NFColorToken.brandIndigo)
                }
                TextEditor(text: blockTextBinding(index))
                    .scrollContentBackground(.hidden)
                    .font(.system(size: 14))
                    .foregroundStyle(NFColorToken.textPrimary)
                    .frame(minHeight: 44)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(NFColorToken.calloutSurface, in: RoundedRectangle(cornerRadius: NFRadius.chip))
            .overlay(RoundedRectangle(cornerRadius: NFRadius.chip).strokeBorder(NFColorToken.brandRoyalAzure.opacity(0.3), lineWidth: 1))
        case .checklist:
            HStack(spacing: 10) {
                Button {
                    if var list = state.typedBlocksByDoc[doc.id], index < list.count {
                        undoStackBlocks.append(list)
                        list[index].isChecked.toggle()
                        state.typedBlocksByDoc[doc.id] = list
                        state.saveTypedBlocksAsync(docID: doc.id)
                    }
                } label: {
                    Image(systemName: block.isChecked ? "checkmark.square.fill" : "square")
                        .foregroundStyle(block.isChecked ? NFColorToken.statusSuccess : NFColorToken.borderInteractive)
                }
                .buttonStyle(.plain)
                TextField("Task item", text: blockTextBinding(index))
                    .strikethrough(block.isChecked)
                    .font(.system(size: 14))
                    .foregroundStyle(block.isChecked ? NFColorToken.textSecondary : NFColorToken.textPrimary)
                    .textFieldStyle(.plain)
            }
        case .table:
            VStack(spacing: 0) {
                ForEach(Array(block.tableRows.enumerated()), id: \.offset) { rIdx, row in
                    HStack(spacing: 0) {
                        ForEach(Array(row.enumerated()), id: \.offset) { cIdx, _ in
                            TextField("Cell", text: tableCellBinding(blockIndex: index, row: rIdx, col: cIdx))
                                .font(.system(size: 13, weight: rIdx == 0 ? .semibold : .regular))
                                .foregroundStyle(NFColorToken.textPrimary)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(rIdx == 0 ? NFColorToken.calloutSurface : NFColorToken.surfaceElevated)
                        }
                    }
                    Divider().overlay(NFColorToken.borderSubtle)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: NFRadius.chip))
            .overlay(RoundedRectangle(cornerRadius: NFRadius.chip).strokeBorder(NFColorToken.borderSubtle, lineWidth: 1))
        case .latexMath:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("LaTeX Equation").font(.system(size: 10, weight: .bold)).foregroundStyle(NFColorToken.accentVioletText)
                    Spacer()
                    Text("LTR isolated").font(.system(size: 10)).foregroundStyle(NFColorToken.textSecondary)
                }
                TextField("LaTeX source", text: blockTextBinding(index))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(NFColorToken.textSecondary)
                    .textFieldStyle(.plain)
                    .environment(\.layoutDirection, .leftToRight)
                Text(block.text)
                    .font(.system(size: 16, design: .serif))
                    .foregroundStyle(NFColorToken.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 6)
            }
            .padding(14)
            .background(NFColorToken.surfaceCanvas, in: RoundedRectangle(cornerRadius: NFRadius.chip))
            .overlay(RoundedRectangle(cornerRadius: NFRadius.chip).strokeBorder(NFColorToken.borderInteractive.opacity(0.45), lineWidth: 0.8))
        case .unitCalc:
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Deterministic Unit Calc", systemImage: "function")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(NFColorToken.accentCyanText)
                    Spacer()
                    if let res = block.calcResultText {
                        Label("= \(res)", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(NFColorToken.statusSuccess)
                    }
                }
                HStack {
                    TextField("e.g. 5 km + 300 m -> km", text: blockTextBinding(index))
                        .font(.system(size: 14, design: .monospaced))
                        .textFieldStyle(.plain)
                    Button("Evaluate") {
                        guard var list = state.typedBlocksByDoc[doc.id], index < list.count else { return }
                        do {
                            let eval = try UnitCalcEngine.evaluate(list[index].text)
                            list[index].calcResultText = eval.displayString
                        } catch {
                            list[index].calcResultText = "Error: \(error)"
                        }
                        state.typedBlocksByDoc[doc.id] = list
                        state.saveTypedBlocksAsync(docID: doc.id)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(NFColorToken.brandRoyalAzureFill, in: Capsule())
                }
            }
            .padding(12)
            .background(NFColorToken.surfaceCanvas, in: RoundedRectangle(cornerRadius: NFRadius.chip))
            .overlay(RoundedRectangle(cornerRadius: NFRadius.chip).strokeBorder(NFColorToken.borderInteractive.opacity(0.55), lineWidth: 1))
        case .inlineSketch:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Inline Sketch Block — \(block.text)", systemImage: "scribble")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NFColorToken.textSecondary)
                    Spacer()
                    Button(activeSketchBlockID == block.id ? "Done" : "Draw") {
                        activeSketchBlockID = (activeSketchBlockID == block.id) ? nil : block.id
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NFColorToken.brandRoyalAzure)
                }
                ZStack {
                    PaperTemplateCanvas(template: .dotted, isDarkInverted: false)
                    InkCanvasHostRepresentable(
                        docID: doc.id,
                        pageID: block.id,
                        state: state,
                        isDarkInverted: false
                    )
                    .id(block.id)
                    .allowsHitTesting(activeSketchBlockID == block.id)
                }
                .frame(height: 160)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .padding(10)
            .background(NFColorToken.surfaceCanvas, in: RoundedRectangle(cornerRadius: NFRadius.chip))
        default:
            Text(block.text)
                .font(.system(size: 14))
                .foregroundStyle(NFColorToken.textPrimary)
        }
    }

    private var slashCommandPalette: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Filter slash commands...", text: $slashQuery)
                .font(.system(size: 13))
                .padding(8)
            Divider()
            ForEach(SlashCommandItem.filter(query: slashQuery)) { cmd in
                Button {
                    if let kind = cmd.blockKind {
                        appendBlock(TypedBlock(kind: kind, text: kind == .unitCalc ? "2 kg * 9.81 m / (1 s^2)" : "New \(cmd.title)", tableRows: kind == .table ? [["Header 1", "Header 2"], ["A", "B"]] : []))
                    } else {
                        state.isAIDrawerOpen = true
                    }
                    showSlashMenu = false
                    slashQuery = ""
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: cmd.systemImage).frame(width: 22).foregroundStyle(NFColorToken.brandRoyalAzure)
                        VStack(alignment: .leading) {
                            Text("\(cmd.command)  \(cmd.title)").font(.system(size: 13, weight: .semibold)).foregroundStyle(NFColorToken.textPrimary)
                            Text(cmd.subtitle).font(.system(size: 11)).foregroundStyle(NFColorToken.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .frame(width: 320)
        .nfGlassPanel(cornerRadius: NFRadius.card, interactiveBorder: true)
    }

    private var aiWritingDiffSidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("AI Writing & Editing", systemImage: "sparkles")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(NFColorToken.accentVioletText)
                Spacer()
                Button { state.isAIDrawerOpen = false } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(NFColorToken.textSecondary) }
            }

            HStack(spacing: 6) {
                ForEach(["Academic", "Concise", "Formal"], id: \.self) { tone in
                    Button(tone) {
                        selectedTone = tone
                        if let existing = state.aiDraftRewrite {
                            state.aiDraftRewrite = (
                                original: existing.original,
                                suggested: suggestedRewrite(for: existing.original, tone: tone),
                                tone: tone
                            )
                        }
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(selectedTone == tone ? .white : NFColorToken.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(selectedTone == tone ? NFColorToken.brandRoyalAzureFill : NFColorToken.surfaceCanvas, in: Capsule())
                }
            }

            if let diff = state.aiDraftRewrite {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Original:").font(.system(size: 11, weight: .bold)).foregroundStyle(NFColorToken.textSecondary)
                    Text(diff.original).font(.system(size: 12)).foregroundStyle(NFColorToken.textPrimary)
                    Divider()
                    Text("Suggested (\(diff.tone)):").font(.system(size: 11, weight: .bold)).foregroundStyle(NFColorToken.statusSuccess)
                    Text(diff.suggested).font(.system(size: 12)).foregroundStyle(NFColorToken.textPrimary)
                }
                .padding(12)
                .background(NFColorToken.calloutSurface, in: RoundedRectangle(cornerRadius: NFRadius.thumb))

                HStack(spacing: 8) {
                    Button("Insert") {
                        appendBlock(TypedBlock(kind: .paragraph, text: diff.suggested))
                        state.showToast("Inserted AI draft after confirmation.")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(NFColorToken.brandRoyalAzureFill)
                    Button("Replace") {
                        var list = state.typedBlocksByDoc[doc.id] ?? []
                        guard let idx = selectedParagraphIndex, idx < list.count, list[idx].kind == .paragraph else {
                            state.showToast("Tap a paragraph block first to target replacement.")
                            return
                        }
                        undoStackBlocks.append(list)
                        list[idx].text = diff.suggested
                        state.typedBlocksByDoc[doc.id] = list
                        state.saveTypedBlocksAsync(docID: doc.id)
                        state.showToast("Replaced selected paragraph (Undo available in ribbon).")
                    }
                    .buttonStyle(.bordered)
                }
            }

            Spacer()
            HStack {
                TextField("Ask AI to edit...", text: $aiPrompt)
                    .font(.system(size: 13))
                Button {
                    state.sendAIQuery(aiPrompt)
                    aiPrompt = ""
                } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 22)).foregroundStyle(NFColorToken.brandRoyalAzure)
                }
            }
            .padding(10)
            .background(NFColorToken.surfaceElevated, in: Capsule())
            .nfInteractiveFieldBorder(cornerRadius: 20)
        }
        .padding(14)
        .frame(width: 300)
        .background(.regularMaterial)
        .overlay(alignment: .leading) { Rectangle().fill(NFColorToken.borderSubtle).frame(width: 0.5) }
    }

    private func appendBlock(_ block: TypedBlock) {
        var list = state.typedBlocksByDoc[doc.id] ?? []
        undoStackBlocks.append(list)
        list.append(block)
        state.typedBlocksByDoc[doc.id] = list
        state.saveTypedBlocksAsync(docID: doc.id)
        state.flashSavedIndicator()
    }

    private func toggleWrapActiveParagraph(marker: String, label: String) {
        var list = state.typedBlocksByDoc[doc.id] ?? []
        guard let idx = list.lastIndex(where: { $0.kind == .paragraph }) else {
            state.showToast("Add a paragraph block first to apply \(label).")
            return
        }
        undoStackBlocks.append(list)
        let current = list[idx].text.trimmingCharacters(in: .whitespacesAndNewlines)
        if current.hasPrefix(marker) && current.hasSuffix(marker) && current.count > marker.count * 2 {
            list[idx].text = String(current.dropFirst(marker.count).dropLast(marker.count))
        } else {
            list[idx].text = "\(marker)\(current)\(marker)"
        }
        state.typedBlocksByDoc[doc.id] = list
        state.saveTypedBlocksAsync(docID: doc.id)
        state.flashSavedIndicator()
    }

    private func blockTextBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: {
                let list = state.typedBlocksByDoc[doc.id] ?? []
                return index < list.count ? list[index].text : ""
            },
            set: { newVal in
                var list = state.typedBlocksByDoc[doc.id] ?? []
                guard index < list.count else { return }
                let trimmed = newVal.trimmingCharacters(in: .whitespaces)
                if list[index].kind == .paragraph && (trimmed == "/" || newVal.hasSuffix("\n/")) {
                    showSlashMenu = true
                    slashQuery = ""
                }
                list[index].text = newVal
                state.typedBlocksByDoc[doc.id] = list
                state.saveTypedBlocksAsync(docID: doc.id)
            }
        )
    }

    private func blockCalloutTitleBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: {
                let list = state.typedBlocksByDoc[doc.id] ?? []
                return index < list.count ? list[index].calloutTitle : ""
            },
            set: { newVal in
                var list = state.typedBlocksByDoc[doc.id] ?? []
                guard index < list.count else { return }
                list[index].calloutTitle = newVal
                state.typedBlocksByDoc[doc.id] = list
                state.saveTypedBlocksAsync(docID: doc.id)
            }
        )
    }

    private func tableCellBinding(blockIndex: Int, row: Int, col: Int) -> Binding<String> {
        Binding(
            get: {
                let list = state.typedBlocksByDoc[doc.id] ?? []
                guard blockIndex < list.count,
                      row < list[blockIndex].tableRows.count,
                      col < list[blockIndex].tableRows[row].count else { return "" }
                return list[blockIndex].tableRows[row][col]
            },
            set: { newVal in
                var list = state.typedBlocksByDoc[doc.id] ?? []
                guard blockIndex < list.count,
                      row < list[blockIndex].tableRows.count,
                      col < list[blockIndex].tableRows[row].count else { return }
                list[blockIndex].tableRows[row][col] = newVal
                state.typedBlocksByDoc[doc.id] = list
                state.saveTypedBlocksAsync(docID: doc.id)
            }
        )
    }

    private func suggestedRewrite(for original: String, tone: String) -> String {
        let clean = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return "" }
        switch tone {
        case "Concise":
            let words = clean.split(separator: " ")
            return words.count > 16 ? words.prefix(16).joined(separator: " ") + "." : clean
        case "Formal":
            return clean
                .replacingOccurrences(of: "checks", with: "verifies")
                .replacingOccurrences(of: "can't", with: "cannot")
                .replacingOccurrences(of: "don't", with: "do not")
        default:
            return "\(clean) (Drafted locally in \(tone) tone — enable a live AI proxy in Settings for full LLM rewrites.)"
        }
    }
}
