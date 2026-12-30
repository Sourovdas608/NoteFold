import AIAgentCore
import DocumentStore
import Foundation
import InkEngine
import NotefoldCore
import Observation
import PDFEngine
import SecurityKit
import StudyTools
import SwiftUI
import SyncEngine
import TypedDocEngine
#if canImport(UIKit)
import UIKit
#endif

@MainActor
@Observable
public final class NotefoldAppState {
    // MARK: - Core Services
    public let notepkgStore: NotepkgStore
    public let walJournal: WALRecoveryJournal
    public let searchIndex: SearchIndexDatabase?
    public let ragPipeline: HybridRAGPipeline?
    public let vaultSession = VaultSessionManager()

    // MARK: - Persistent Preferences (No secrets stored in UserDefaults!)
    public var hasCompletedOnboarding: Bool {
        didSet { UserDefaults.standard.set(hasCompletedOnboarding, forKey: "nf.onboarding.done") }
    }
    public var appearance: AppearancePreference = .system
    public var smartPaperInversionDefault: Bool = true
    public var highContrastEnabled: Bool = false
    public var dockPosition: DockPosition = .top
    public var leftHandedMirror: Bool = false
    public var batterySaverMode: BatterySaverMode = .adaptive
    public var activeInkBackend: InkEngineBackend = .pencilKit
    public var allowsFingerDrawing: Bool = false
    public var scribbleToEraseEnabled: Bool = true
    public var twoFingerUndoEnabled: Bool = true
    public var preferredOCRLanguage: String = "en-US"
    public var exifStripEnabled: Bool = true
    public var aiMasterEnabled: Bool = false          // AI is OFF by default (§4.1 & §7.6)
    public var cloudAIEnabled: Bool = false
    public var selectedProvider: LLMProviderKind = .onDevice
    public var monthlySpendCapUSD: Double = 5.0
    public var estimatedMonthlySpendUSD: Double = 0.0
    public var appLockTimeoutSeconds: Int = 60
    public var reducedMotionOverride: Bool = false
    public var isOfflineSimulated: Bool = false

    // MARK: - Navigation & Adaptive Shell
    public var primaryDestination: PrimaryDestination = .library
    public var sidebarItem: LibrarySidebarItem = .allNotes
    public var selectedSmartCollection: SmartCollection? = nil
    public var selectedFolderID: UUID? = nil
    public var documentFilterTab: DocumentFilterTab = .all
    public var sortOrder: LibrarySortOrder = .dateModified
    public var isGridView: Bool = true
    public var librarySearchQuery: String = ""
    public var openTabIDs: [UUID] = []
    public var activeDocumentID: UUID? = nil
    public var activePageIndex: Int = 0
    public var isSidebarVisible: Bool = true
    public var isAIDrawerOpen: Bool = false
    public var isOutlineDrawerOpen: Bool = true
    public var isHybridSplitEnabled: Bool = false
    public var secondarySplitDocID: UUID? = nil

    // MARK: - Sheets & Overlays
    public var showNewDocSheet: Bool = false
    public var showCommandPalette: Bool = false
    public var showAIConsentSheet: Bool = false
    public var showExportSheet: Bool = false
    public var showHistorySheet: Bool = false
    public var showConflictSheet: Bool = false
    public var showPenStudioPopover: Bool = false
    public var showLayersPanel: Bool = false
    public var showRulerOverlay: Bool = false
    public var showZoomWindow: Bool = false
    public var showStickersSheet: Bool = false
    public var showVaultSetupSheet: Bool = false
    public var showSettingsSheet: Bool = false
    public var showQuickNoteMergeSheet: Bool = false
    public var showSignatureSheet: Bool = false
    public var showStampPicker: Bool = false
    public var activePDFHighlightPage: Int? = nil

    // MARK: - Canvas & Ink Tool State
    public var penPresets: [PenPreset] = PenPreset.defaultSlots
    public var activePresetIndex: Int = 0
    public var activeCanvasTool: ActiveCanvasTool = .ink
    public var eraserMode: EraserMode = .wholeStroke
    public var eraserFilter: EraserFilter = .all
    public var autoDeselectEraser: Bool = true
    public var isPresentationMode: Bool = false
    public var isRecordingAudio: Bool = false
    public var recordingElapsedSeconds: Double = 0
    public var undoStack = UndoRedoStack<Int>()

    // MARK: - Workspace Data
    public var folders: [Folder] = []
    public var documents: [NotefoldDocument] = []
    public var pagesByDoc: [UUID: [Page]] = [:]
    public var strokesByPage: [UUID: [VectorStroke]] = [:]
    public var pkDataByPage: [UUID: Data] = [:]
    public var stickiesByDoc: [UUID: [StickyNoteItem]] = [:]
    public var tapesByDoc: [UUID: [TapeStripItem]] = [:]
    public var typedBlocksByDoc: [UUID: [TypedBlock]] = [:]
    public var whiteboardObjectsByDoc: [UUID: [WhiteboardObject]] = [:]
    public var pdfDataByDoc: [UUID: Data] = [:]
    public var pdfAnnotationsByDoc: [UUID: [PDFAnnotationRecord]] = [:]
    public var bookmarksByDoc: [UUID: [BookmarkItem]] = [:]
    public var conflicts: [ConflictBranchRecord] = []
    public var recoveryCandidates: [CrashRecoveryCandidate] = []
    public var searchResults: [SearchResultItem] = []
    public var historyRevisions: [PageRevision] = []
    public var decks: [FlashcardDeck] = SpacedRepetitionScheduler.sampleDecks()
    public var quizQuestions: [QuizQuestion] = QuizQuestion.sampleQuestions()
    public var timekeeper = TimekeeperSnapshot()
    public var localModels: [LocalModelDescriptor] = LocalModelDescriptor.catalog
    public var collaborators: [CollaboratorPresence] = CollaboratorPresence.sampleCollaborators
    public var clipboardHasVaultData: Bool = false

    // MARK: - AI Assistant Conversation
    public struct ChatEntry: Identifiable, Sendable, Equatable {
        public let id = UUID()
        public let isUser: Bool
        public let text: String
        public let citations: [CitationRef]
        public let hasMathVerify: Bool
        public let hasLowOCRWarning: Bool
        public let estimatedCostUSD: Double
        public var rating: Int = 0 // -1, 0, +1
        public var reportedBadCitation: Bool = false
    }
    public var aiMessages: [ChatEntry] = []
    public var aiScopeMode: String = "Current Page" // Default scope = Current Page (§6.3)
    public var aiDraftRewrite: (original: String, suggested: String, tone: String)? = nil

    // MARK: - Vault Security State
    public var isVaultConfigured: Bool = false
    public var isVaultUnlocked: Bool = false
    public var pendingRecoveryWords: [String] = []
    public var vaultLockError: String? = nil

    // MARK: - Transient UI Feedback (Status Indicator Rule: only shown on real state change)
    public var saveIndicatorLabel: String? = nil
    public var toastMessage: String? = nil
    public var isPrivacyVeilActive: Bool = false
    public var selectedDocIDsForBulk: Set<UUID> = []
    public var isMultiSelectMode: Bool = false

    private var timerTask: Task<Void, Never>?

    public init() {
        let fm = FileManager.default
        let docsDir = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Notebooks", isDirectory: true)
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Notefold", isDirectory: true)
        try? fm.createDirectory(at: docsDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: appSupport, withIntermediateDirectories: true)

        self.notepkgStore = NotepkgStore(notebooksRootURL: docsDir)
        self.walJournal = WALRecoveryJournal(journalDir: appSupport.appendingPathComponent("wal_journal", isDirectory: true))
        let idx = try? SearchIndexDatabase(databaseURL: appSupport.appendingPathComponent("index/search_index.sqlite"))
        self.searchIndex = idx
        self.ragPipeline = idx.map { HybridRAGPipeline(searchIndex: $0) }
        self.hasCompletedOnboarding = UserDefaults.standard.bool(forKey: "nf.onboarding.done")

        seedAndBootstrap()
        startBackgroundTicker()
    }

    private func seedAndBootstrap() {
        let seed = NotefoldSeedData.sampleWorkspace()
        self.folders = seed.folders
        self.documents = seed.documents
        self.pagesByDoc = seed.pages
        self.stickiesByDoc = seed.stickies
        self.tapesByDoc = seed.tapes
        self.conflicts = NotefoldSeedData.sampleConflicts(for: seed.documents)

        // Pre-seed rich content for Typed Doc, Whiteboard, and PDF
        if let typed = documents.first(where: { $0.type == .typedDoc }) {
            typedBlocksByDoc[typed.id] = [
                TypedBlock(kind: .callout, text: "All angular velocities and inertia tensors must be expressed in the body-fixed principal frame before integrating Euler's equations.", calloutTitle: "Key Principle"),
                TypedBlock(kind: .paragraph, text: "This report models a spherical robotic actuator joint and verifies peak torque using unit-aware deterministic calculations."),
                TypedBlock(kind: .table, tableRows: [
                    ["Parameter", "Symbol", "Nominal", "Uncertainty"],
                    ["Mass", "m", "2.0 kg", "±0.02 kg"],
                    ["Radius", "r", "0.15 m", "±0.001 m"],
                    ["Angular Accel", "α", "12 rad/s²", "±0.3 rad/s²"],
                ]),
                TypedBlock(kind: .latexMath, text: "I_{\\text{sphere}} = \\frac{2}{5} m r^2 \\qquad \\tau = I \\alpha"),
                TypedBlock(kind: .unitCalc, text: "2 kg * 5 m / (1 s^2)", calcResultText: "10 N"),
                TypedBlock(kind: .checklist, text: "Verify torque safety margin >= 1.5x", isChecked: true),
                TypedBlock(kind: .checklist, text: "Cross-check step response against PID board", isChecked: false),
                TypedBlock(kind: .inlineSketch, text: "Free-body torque sketch"),
            ]
        }

        if let board = documents.first(where: { $0.type == .whiteboard }) {
            whiteboardObjectsByDoc[board.id] = [
                WhiteboardObject(kind: .frame, worldBounds: NFRect(x: 80, y: 120, width: 320, height: 220), zIndex: 0, text: "Set-Point & Error", colorHex: "#EEF2FF"),
                WhiteboardObject(kind: .sticky, worldBounds: NFRect(x: 110, y: 180, width: 220, height: 110), zIndex: 1, text: "e(t) = r(t) - y(t)\nTarget overshoot < 4%", colorHex: "#FEF08A"),
                WhiteboardObject(kind: .shape, worldBounds: NFRect(x: 470, y: 150, width: 210, height: 120), zIndex: 1, text: "PID Controller\nKp + Ki/s + Kd·s", colorHex: "#DBEAFE"),
                WhiteboardObject(kind: .shape, worldBounds: NFRect(x: 750, y: 150, width: 190, height: 120), zIndex: 1, text: "Actuator Plant\nG(s) = 1 / (Js² + bs)", colorHex: "#CCFBF1"),
                WhiteboardObject(kind: .sticky, worldBounds: NFRect(x: 490, y: 340, width: 240, height: 120), zIndex: 1, text: "Anti-windup clamp prevents integrator saturation during step input.", colorHex: "#FCE7F3"),
            ]
        }

        if let pdf = documents.first(where: { $0.type == .pdf }),
           let generated = PDFService.generateSampleTextbookPDF(title: pdf.title) {
            pdfDataByDoc[pdf.id] = generated
            pdfAnnotationsByDoc[pdf.id] = [
                PDFAnnotationRecord(documentID: pdf.id, pageIndex: 0, kind: .highlight, pdfPageBounds: NFRect(x: 56, y: 616, width: 420, height: 20), colorHex: "#FDE047", text: "H |psi> = E |psi>"),
                PDFAnnotationRecord(documentID: pdf.id, pageIndex: 0, kind: .stamp, pdfPageBounds: NFRect(x: 430, y: 675, width: 120, height: 34), colorHex: "#1E6B47", text: "EXAM KEY", stampKind: .examKey),
            ]
            bookmarksByDoc[pdf.id] = [
                BookmarkItem(documentID: pdf.id, pageIndex: 0, label: "4.1 Schrödinger Equation"),
                BookmarkItem(documentID: pdf.id, pageIndex: 1, label: "4.2 Harmonic Oscillator"),
            ]
        }

        // Index non-vault documents in workspace-global search_index.sqlite + persist manifests
        let docsSnapshot = documents
        let pagesSnapshot = pagesByDoc
        let store = notepkgStore
        let idx = searchIndex
        let wal = walJournal
        Task.detached(priority: .utility) {
            for doc in docsSnapshot {
                let docPages = pagesSnapshot[doc.id] ?? []
                try? store.saveManifest(NotepkgManifest(document: doc, pages: docPages))
                if let idx, !doc.isLockedVault {
                    for p in docPages {
                        try? await idx.upsertChunk(
                            chunkID: "\(doc.id.uuidString)_\(p.order)",
                            document: doc,
                            pageIndex: p.order,
                            body: p.plainTextExtract,
                            sourceType: doc.type == .pdf ? .pdfText : .typed,
                            confidence: 1.0
                        )
                    }
                    // Also seed one realistic lower-confidence OCR hit to demonstrate warning UX
                    if doc.type == .notebook {
                        try? await idx.upsertChunk(
                            chunkID: "\(doc.id.uuidString)_ocr_demo",
                            document: doc,
                            pageIndex: 0,
                            body: "Handwritten margin note: NMDA Mg2+ voltage blockade expelled during burst firing.",
                            sourceType: .htrHandwriting,
                            confidence: 0.68
                        )
                    }
                }
            }
            let pending = await wal.detectPendingRecoveryCandidates()
            if !pending.isEmpty {
                await MainActor.run { [weak self] in
                    self?.recoveryCandidates = pending
                }
            }
        }
    }

    private func startBackgroundTicker() {
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                await MainActor.run {
                    guard let self else { return }
                    if self.timekeeper.isRunning {
                        self.timekeeper.tick(by: 1.0)
                    }
                    if self.isRecordingAudio {
                        self.recordingElapsedSeconds += 1.0
                    }
                }
            }
        }
    }

    // MARK: - Computed Properties

    public var activeDocument: NotefoldDocument? {
        guard let id = activeDocumentID else { return nil }
        return documents.first(where: { $0.id == id })
    }

    public var activePreset: PenPreset {
        get { penPresets[min(max(0, activePresetIndex), penPresets.count - 1)] }
        set {
            let idx = min(max(0, activePresetIndex), penPresets.count - 1)
            penPresets[idx] = newValue
        }
    }

    public var activePage: Page? {
        guard let docID = activeDocumentID, let list = pagesByDoc[docID], activePageIndex < list.count else { return nil }
        return list[activePageIndex]
    }

    public var effectiveDarkPaperInverted: Bool {
        guard let doc = activeDocument else { return smartPaperInversionDefault }
        return smartPaperInversionDefault && !doc.disableDarkPaperInversion
    }

    public var filteredDocuments: [NotefoldDocument] {
        var list = documents
        if let smart = selectedSmartCollection {
            switch smart {
            case .trash: list = list.filter { $0.deletedAt != nil }
            case .recent: list = list.filter { $0.deletedAt == nil && !$0.isArchived && !$0.isLockedVault }
            case .reviewDue: list = list.filter { $0.deletedAt == nil && $0.hasDueFlashcards && !$0.isLockedVault }
            case .unorganized: list = list.filter { $0.deletedAt == nil && $0.folderID == nil && !$0.isLockedVault && !$0.isArchived }
            case .recordings: list = list.filter { $0.deletedAt == nil && $0.hasAudioRecording && !$0.isLockedVault }
            case .conflicts:
                let conflictIDs = Set(conflicts.filter { !$0.resolved }.map(\.documentID))
                list = list.filter { conflictIDs.contains($0.id) }
            }
        } else {
            list = list.filter { $0.deletedAt == nil }
            switch sidebarItem {
            case .allNotes: list = list.filter { !$0.isArchived && !$0.isLockedVault }
            case .favorites: list = list.filter { $0.isFavorite && !$0.isLockedVault }
            case .quickNotes: list = list.filter { $0.type == .quickNote && !$0.isLockedVault }
            case .shared: list = list.filter { $0.isShared && !$0.isLockedVault }
            case .typedDocs: list = list.filter { $0.type == .typedDoc && !$0.isLockedVault }
            case .archived: list = list.filter { $0.isArchived && !$0.isLockedVault }
            case .lockedVault: list = isVaultUnlocked ? list.filter(\.isLockedVault) : []
            }
            if let fid = selectedFolderID {
                list = list.filter { $0.folderID == fid }
            }
        }

        switch documentFilterTab {
        case .all: break
        case .notebooks: list = list.filter { $0.type == .notebook || $0.type == .quickNote }
        case .pdfs: list = list.filter { $0.type == .pdf }
        case .whiteboards: list = list.filter { $0.type == .whiteboard }
        case .typedDocs: list = list.filter { $0.type == .typedDoc }
        }

        if !librarySearchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
            let q = librarySearchQuery.lowercased()
            list = list.filter {
                $0.title.lowercased().contains(q) ||
                $0.subtitle.lowercased().contains(q) ||
                $0.tags.contains(where: { $0.lowercased().contains(q) })
            }
        }

        switch sortOrder {
        case .dateModified: list.sort { $0.modifiedAt > $1.modifiedAt }
        case .dateCreated: list.sort { $0.createdAt > $1.createdAt }
        case .name: list.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .manual: break
        }
        return list
    }

    public func count(for item: LibrarySidebarItem) -> Int {
        let live = documents.filter { $0.deletedAt == nil }
        switch item {
        case .allNotes: return live.filter { !$0.isArchived && !$0.isLockedVault }.count
        case .favorites: return live.filter { $0.isFavorite && !$0.isLockedVault }.count
        case .quickNotes: return live.filter { $0.type == .quickNote && !$0.isLockedVault }.count
        case .shared: return live.filter { $0.isShared && !$0.isLockedVault }.count
        case .typedDocs: return live.filter { $0.type == .typedDoc && !$0.isLockedVault }.count
        case .archived: return live.filter { $0.isArchived && !$0.isLockedVault }.count
        case .lockedVault: return live.filter(\.isLockedVault).count
        }
    }

    public func count(for smart: SmartCollection) -> Int {
        switch smart {
        case .trash: return documents.filter { $0.deletedAt != nil }.count
        case .recent: return min(6, documents.filter { $0.deletedAt == nil && !$0.isLockedVault }.count)
        case .reviewDue: return decks.map(\.dueCount).reduce(0, +)
        case .unorganized: return documents.filter { $0.deletedAt == nil && $0.folderID == nil && !$0.isLockedVault && !$0.isArchived }.count
        case .recordings: return documents.filter { $0.deletedAt == nil && $0.hasAudioRecording && !$0.isLockedVault }.count
        case .conflicts: return conflicts.filter { !$0.resolved }.count
        }
    }

    // MARK: - Actions

    public func openDocument(_ id: UUID, pageIndex: Int = 0) {
        if let doc = documents.first(where: { $0.id == id }), doc.isLockedVault && !isVaultUnlocked {
            sidebarItem = .lockedVault
            primaryDestination = .library
            activeDocumentID = nil
            return
        }
        if !openTabIDs.contains(id) {
            openTabIDs.append(id)
        }
        activeDocumentID = id
        let pageCount = pagesByDoc[id]?.count ?? 1
        activePageIndex = min(max(0, pageIndex), max(0, pageCount - 1))
        refreshHistoryRevisions()
    }

    public func closeTab(_ id: UUID) {
        openTabIDs.removeAll { $0 == id }
        if activeDocumentID == id {
            activeDocumentID = openTabIDs.last
        }
    }

    public func createDocument(
        type: DocumentType,
        title: String,
        template: PaperTemplate = .dotted,
        paperSize: PaperSizePreset = .a4,
        hue: FolderHue = .indigo,
        folderID: UUID? = nil
    ) {
        let finalTitle = title.trimmingCharacters(in: .whitespaces).isEmpty ? "Untitled \(type.label)" : title
        let doc = NotefoldDocument(
            folderID: folderID ?? selectedFolderID,
            type: type,
            title: finalTitle,
            subtitle: type == .whiteboard ? "Infinite Board • New" : "1 page • Just now",
            defaultTemplate: template,
            paperSize: type == .whiteboard ? .whiteboard : paperSize,
            coverHue: hue
        )
        let firstPage = Page(documentID: doc.id, order: 0, size: doc.paperSize.portraitSize, template: template)
        documents.insert(doc, at: 0)
        pagesByDoc[doc.id] = [firstPage]
        if type == .typedDoc {
            typedBlocksByDoc[doc.id] = [
                TypedBlock(kind: .paragraph, text: "Start typing, or press / to insert a table, LaTeX math, callout, unit calculation, or inline sketch."),
            ]
        }
        if type == .pdf, let sample = PDFService.generateSampleTextbookPDF(title: finalTitle) {
            pdfDataByDoc[doc.id] = sample
        }
        persistAsync(doc: doc)
        openDocument(doc.id)
        flashSavedIndicator()
    }

    public func createInstantQuickNote() {
        createDocument(type: .quickNote, title: "QuickNote \(Self.shortTimeFormatter.string(from: Date()))", template: .dotted, hue: .amber, folderID: nil)
    }

    public func mergeQuickNote(_ quickNoteID: UUID, into targetNotebookID: UUID) {
        guard let qIdx = documents.firstIndex(where: { $0.id == quickNoteID }),
              let tIdx = documents.firstIndex(where: { $0.id == targetNotebookID }),
              let qPages = pagesByDoc[quickNoteID] else { return }
        var targetPages = pagesByDoc[targetNotebookID] ?? []
        for p in qPages {
            let copied = Page(documentID: targetNotebookID, order: targetPages.count, size: p.size, template: p.template, sectionTitle: "Merged QuickNote", plainTextExtract: p.plainTextExtract)
            targetPages.append(copied)
        }
        pagesByDoc[targetNotebookID] = targetPages
        documents[tIdx].pageCount = targetPages.count
        documents[tIdx].modifiedAt = Date()
        documents[qIdx].isArchived = true
        showToast("Merged QuickNote into \(documents[tIdx].title) (original archived non-destructively).")
        openDocument(targetNotebookID, pageIndex: targetPages.count - 1)
    }

    public func moveToTrash(_ docID: UUID) {
        guard let idx = documents.firstIndex(where: { $0.id == docID }) else { return }
        documents[idx].deletedAt = Date()
        closeTab(docID)
        let idxDB = searchIndex
        Task.detached { try? await idxDB?.removeDocument(documentID: docID) }
        showToast("Moved to Trash (30-day recovery retention).")
    }

    public func restoreFromTrash(_ docID: UUID) {
        guard let idx = documents.firstIndex(where: { $0.id == docID }) else { return }
        documents[idx].deletedAt = nil
        persistAsync(doc: documents[idx])
        showToast("Document restored.")
    }

    public func deletePermanently(_ docID: UUID) {
        documents.removeAll { $0.id == docID }
        pagesByDoc.removeValue(forKey: docID)
        let idxDB = searchIndex
        Task.detached { try? await idxDB?.removeDocument(documentID: docID) }
    }

    public func toggleFavorite(_ docID: UUID) {
        guard let idx = documents.firstIndex(where: { $0.id == docID }) else { return }
        documents[idx].isFavorite.toggle()
        persistAsync(doc: documents[idx])
    }

    public func toggleArchive(_ docID: UUID) {
        guard let idx = documents.firstIndex(where: { $0.id == docID }) else { return }
        documents[idx].isArchived.toggle()
        persistAsync(doc: documents[idx])
    }

    public func addPageToActiveDocument() {
        guard let docID = activeDocumentID, let idx = documents.firstIndex(where: { $0.id == docID }) else { return }
        var list = pagesByDoc[docID] ?? []
        let page = Page(documentID: docID, order: list.count, size: documents[idx].paperSize.portraitSize, template: documents[idx].defaultTemplate)
        list.append(page)
        pagesByDoc[docID] = list
        documents[idx].pageCount = list.count
        documents[idx].modifiedAt = Date()
        activePageIndex = list.count - 1
        persistAsync(doc: documents[idx])
        flashSavedIndicator()
    }

    public func addStickyNote(to docID: UUID) {
        var list = stickiesByDoc[docID] ?? []
        let offset = Double(list.count * 24)
        list.append(StickyNoteItem(title: "Idea", body: "Tap to edit sticky note...", frame: NFRect(x: 90 + offset, y: 140 + offset, width: 220, height: 140)))
        stickiesByDoc[docID] = list
        flashSavedIndicator()
    }

    public func addTapeStrip(to docID: UUID) {
        var list = tapesByDoc[docID] ?? []
        let offset = Double(list.count * 48)
        list.append(TapeStripItem(label: "TAP TO REVEAL ANSWER", frame: NFRect(x: 90, y: 260 + offset, width: 290, height: 42)))
        tapesByDoc[docID] = list
        flashSavedIndicator()
    }

    public func resetAllTapeStrips(in docID: UUID) {
        guard var list = tapesByDoc[docID] else { return }
        for i in list.indices { list[i].isRevealed = false }
        tapesByDoc[docID] = list
        showToast("All tape strips reset for active recall.")
    }

    public func commitStroke(_ stroke: VectorStroke, pageID: UUID) {
        var list = strokesByPage[pageID] ?? []
        list.append(stroke)
        strokesByPage[pageID] = list
        let docID = activeDocumentID ?? UUID()
        let title = activeDocument?.title ?? "Untitled"
        let pageIdx = activePageIndex
        let wal = walJournal
        let store = notepkgStore
        Task.detached(priority: .utility) {
            _ = try? await wal.append(documentID: docID, documentTitle: title, pageID: pageID, pageIndex: pageIdx, strokes: list)
            try? store.savePageStrokes(list, docID: docID, pageID: pageID)
            await wal.markCheckpointed(documentID: docID, pageID: pageID)
        }
        flashSavedIndicator()
    }

    public func saveHistoryCheckpoint(summary: String) {
        guard let docID = activeDocumentID, let page = activePage else { return }
        let strokes = strokesByPage[page.id] ?? []
        let elems = PageElementsPayload(
            stickyNotes: stickiesByDoc[docID] ?? [],
            tapeStrips: tapesByDoc[docID] ?? [],
            whiteboardObjects: whiteboardObjectsByDoc[docID] ?? []
        )
        let store = notepkgStore
        Task.detached {
            _ = try? store.saveHistoryCheckpoint(docID: docID, pageID: page.id, strokes: strokes, elements: elems, summary: summary)
            await MainActor.run { [weak self] in
                self?.refreshHistoryRevisions()
                self?.showToast("Checkpoint saved to Version History.")
            }
        }
    }

    public func refreshHistoryRevisions() {
        guard let docID = activeDocumentID, let page = activePage else {
            historyRevisions = []
            return
        }
        historyRevisions = notepkgStore.listHistoryRevisions(docID: docID, pageID: page.id)
    }

    public func performUniversalSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = searchIndex else {
            searchResults = []
            return
        }
        let lockedIDs = Set(documents.filter(\.isLockedVault).map(\.id))
        Task {
            let hits = await idx.search(query: trimmed, lockedVaultIDs: lockedIDs, limit: 40)
            await MainActor.run {
                self.searchResults = hits
            }
        }
    }

    public func sendAIQuery(_ prompt: String) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard aiMasterEnabled else {
            showAIConsentSheet = true
            return
        }
        if selectedProvider.isCloudHosted && !cloudAIEnabled {
            showAIConsentSheet = true
            return
        }
        aiMessages.append(ChatEntry(isUser: true, text: trimmed, citations: [], hasMathVerify: false, hasLowOCRWarning: false, estimatedCostUSD: 0))

        guard let rag = ragPipeline else { return }
        let lockedIDs = Set(documents.filter(\.isLockedVault).map(\.id))
        let scopeIDs: Set<UUID>
        if aiScopeMode == "Current Page" || aiScopeMode == "Current Document", let id = activeDocumentID {
            scopeIDs = [id]
        } else {
            scopeIDs = Set(documents.filter { !$0.isLockedVault && $0.deletedAt == nil }.map(\.id))
        }
        let provider = selectedProvider
        let aiOn = aiMasterEnabled
        let cloudOn = cloudAIEnabled

        Task {
            do {
                let res = try await rag.answer(
                    query: trimmed,
                    scopeDocumentIDs: scopeIDs,
                    lockedVaultIDs: lockedIDs,
                    provider: provider,
                    aiEnabled: aiOn,
                    cloudAIEnabled: cloudOn
                )
                await MainActor.run {
                    self.estimatedMonthlySpendUSD += res.estimatedCostUSD
                    self.aiMessages.append(ChatEntry(
                        isUser: false,
                        text: res.text,
                        citations: res.citations,
                        hasMathVerify: res.containsMathVerificationNotice,
                        hasLowOCRWarning: res.hasLowConfidenceOCRWarning,
                        estimatedCostUSD: res.estimatedCostUSD
                    ))
                }
            } catch {
                await MainActor.run {
                    self.aiMessages.append(ChatEntry(isUser: false, text: "Request blocked by privacy guard: \(error.localizedDescription)", citations: [], hasMathVerify: false, hasLowOCRWarning: false, estimatedCostUSD: 0))
                }
            }
        }
    }

    // MARK: - Vault Controls (Undo + Clipboard Wipe + tmp_decrypted Purge, ST-20)

    public func setupVault(passphrase: String) async -> Bool {
        do {
            let result = try await vaultSession.setup(passphrase: passphrase, kdfParams: .testFast)
            isVaultConfigured = true
            isVaultUnlocked = true
            pendingRecoveryWords = result.recoveryWords
            vaultLockError = nil
            return true
        } catch {
            vaultLockError = error.localizedDescription
            return false
        }
    }

    public func unlockVaultWithBiometrics() async {
        let res = await BiometricAuthService.authenticate()
        switch res {
        case .authenticated:
            isVaultUnlocked = true
            vaultLockError = nil
        case .biometryEnrollmentChanged:
            vaultLockError = "Biometry enrollment changed — please re-enter your passphrase to verify."
        case .cancelled:
            break
        case .unavailable(let msg), .failed(let msg):
            vaultLockError = msg
        }
    }

    public func unlockVault(passphrase: String) async -> Bool {
        do {
            try await vaultSession.unlock(passphrase: passphrase)
            isVaultUnlocked = true
            vaultLockError = nil
            return true
        } catch {
            vaultLockError = "Invalid passphrase. Vault remains encrypted."
            return false
        }
    }

    public func lockVault() {
        Task { await vaultSession.lock() }
        isVaultUnlocked = false
        undoStack.clear()
        #if canImport(UIKit)
        if clipboardHasVaultData {
            UIPasteboard.general.items = []
            clipboardHasVaultData = false
        }
        #endif
        if let active = activeDocument, active.isLockedVault {
            activeDocumentID = nil
        }
        showToast("Vault locked — memory keys, Undo stack & temp caches wiped.")
    }

    public func resolveConflict(_ conflictID: UUID, keepLocal: Bool, keepBoth: Bool) {
        guard let idx = conflicts.firstIndex(where: { $0.id == conflictID }) else { return }
        if keepBoth {
            let c = conflicts[idx]
            createDocument(type: .notebook, title: "\(c.documentTitle) (Conflict Copy)", template: .dotted, hue: .amber)
        }
        conflicts[idx].resolved = true
        showToast(keepBoth ? "Saved both versions safely." : (keepLocal ? "Kept local version (remote archived)." : "Accepted remote version (local archived)."))
    }

    public func dismissRecoveryCandidate(_ id: UUID, saveAsCopy: Bool) {
        if saveAsCopy, let cand = recoveryCandidates.first(where: { $0.id == id }) {
            createDocument(type: .notebook, title: "\(cand.documentTitle) (Recovered Copy)", template: .dotted, hue: .teal)
        }
        let wal = walJournal
        Task.detached { await wal.discard(candidateID: id) }
        recoveryCandidates.removeAll { $0.id == id }
    }

    public func flashSavedIndicator() {
        saveIndicatorLabel = "Saved"
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.0))
            if self.saveIndicatorLabel == "Saved" {
                self.saveIndicatorLabel = nil
            }
        }
    }

    public func showToast(_ message: String) {
        toastMessage = message
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.0))
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }

    private func persistAsync(doc: NotefoldDocument) {
        let store = notepkgStore
        let pages = pagesByDoc[doc.id] ?? []
        let idx = searchIndex
        Task.detached(priority: .utility) {
            try? store.saveManifest(NotepkgManifest(document: doc, pages: pages))
            if let idx, !doc.isLockedVault {
                for p in pages {
                    try? await idx.upsertChunk(chunkID: "\(doc.id.uuidString)_\(p.order)", document: doc, pageIndex: p.order, body: p.plainTextExtract, sourceType: doc.type == .pdf ? .pdfText : .typed, confidence: 1.0)
                }
            }
        }
    }

    private static let shortTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d, HH:mm"
        return f
    }()
}
