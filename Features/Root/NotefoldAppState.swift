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
    #if os(iOS)
    public let audioRecorder = LectureAudioRecorder()
    #endif
    private let workspaceMetaURL: URL
    private let modelsRootURL: URL
    @ObservationIgnored private var canvasUndoHandler: (() -> Void)?
    @ObservationIgnored private var canvasRedoHandler: (() -> Void)?
    @ObservationIgnored private var canvasCanUndoProvider: (() -> Bool)?
    @ObservationIgnored private var canvasCanRedoProvider: (() -> Bool)?
    @ObservationIgnored private var canvasClearUndoHandler: (() -> Void)?
    @ObservationIgnored private var pageWriteChains: [UUID: Task<Void, Never>] = [:]

    private struct WorkspaceMeta: Codable {
        var hasSeededDemo: Bool = true
        var folders: [Folder] = []
        var bookmarksByDoc: [UUID: [BookmarkItem]] = [:]
        var conflicts: [ConflictBranchRecord] = []
        var decks: [FlashcardDeck] = []
        var localModels: [LocalModelDescriptor]? = nil
    }

    // MARK: - Persistent Preferences (No secrets stored in UserDefaults!)
    public var hasCompletedOnboarding: Bool {
        didSet { UserDefaults.standard.set(hasCompletedOnboarding, forKey: "nf.onboarding.done") }
    }
    public var defaultPaperTemplate: PaperTemplate = .dotted {
        didSet { UserDefaults.standard.set(defaultPaperTemplate.rawValue, forKey: "nf.pref.defaultTemplate") }
    }
    public var appearance: AppearancePreference = .system {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "nf.pref.appearance") }
    }
    public var smartPaperInversionDefault: Bool = true {
        didSet { UserDefaults.standard.set(smartPaperInversionDefault, forKey: "nf.pref.smartPaper") }
    }
    public var highContrastEnabled: Bool = false {
        didSet { UserDefaults.standard.set(highContrastEnabled, forKey: "nf.pref.highContrast") }
    }
    public var dockPosition: DockPosition = .top {
        didSet { UserDefaults.standard.set(dockPosition.rawValue, forKey: "nf.pref.dockPosition") }
    }
    public var leftHandedMirror: Bool = false {
        didSet { UserDefaults.standard.set(leftHandedMirror, forKey: "nf.pref.leftHanded") }
    }
    public var batterySaverMode: BatterySaverMode = .adaptive {
        didSet { UserDefaults.standard.set(batterySaverMode.rawValue, forKey: "nf.pref.batterySaver") }
    }
    public var activeInkBackend: InkEngineBackend = .pencilKit {
        didSet { UserDefaults.standard.set(activeInkBackend.rawValue, forKey: "nf.pref.inkBackend") }
    }
    public var allowsFingerDrawing: Bool = false {
        didSet { UserDefaults.standard.set(allowsFingerDrawing, forKey: "nf.pref.fingerDraw") }
    }
    public var scribbleToEraseEnabled: Bool = true {
        didSet { UserDefaults.standard.set(scribbleToEraseEnabled, forKey: "nf.pref.scribbleErase") }
    }
    public var twoFingerUndoEnabled: Bool = true {
        didSet { UserDefaults.standard.set(twoFingerUndoEnabled, forKey: "nf.pref.twoFingerUndo") }
    }
    public var preferredOCRLanguage: String = "en-US" {
        didSet { UserDefaults.standard.set(preferredOCRLanguage, forKey: "nf.pref.ocrLang") }
    }
    public var exifStripEnabled: Bool = true {
        didSet { UserDefaults.standard.set(exifStripEnabled, forKey: "nf.pref.exifStrip") }
    }
    public var aiMasterEnabled: Bool = false {          // AI is OFF by default (§4.1 & §7.6)
        didSet { UserDefaults.standard.set(aiMasterEnabled, forKey: "nf.pref.aiMaster") }
    }
    public var cloudAIEnabled: Bool = false {
        didSet { UserDefaults.standard.set(cloudAIEnabled, forKey: "nf.pref.cloudAI") }
    }
    public var selectedProvider: LLMProviderKind = .onDevice {
        didSet { UserDefaults.standard.set(selectedProvider.rawValue, forKey: "nf.pref.aiProvider") }
    }
    public var aiProxyEndpointString: String = "" {
        didSet { UserDefaults.standard.set(aiProxyEndpointString, forKey: "nf.pref.aiProxyEndpoint") }
    }
    public var monthlySpendCapUSD: Double = 5.0 {
        didSet { UserDefaults.standard.set(monthlySpendCapUSD, forKey: "nf.pref.monthlyCap") }
    }
    public var estimatedMonthlySpendUSD: Double = 0.0
    public var appLockTimeoutSeconds: Int = 60 {
        didSet { UserDefaults.standard.set(appLockTimeoutSeconds, forKey: "nf.pref.lockTimeout") }
    }
    public var reducedMotionOverride: Bool = false {
        didSet { UserDefaults.standard.set(reducedMotionOverride, forKey: "nf.pref.reducedMotion") }
    }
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
    public var autoDeselectEraser: Bool = true {
        didSet { UserDefaults.standard.set(autoDeselectEraser, forKey: "nf.pref.autoDeselectEraser") }
    }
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
    public var isDerivingVaultKey: Bool = false
    public var pendingRecoveryWords: [String] = []
    public var vaultLockError: String? = nil

    // MARK: - Transient UI Feedback (Status Indicator Rule: only shown on real state change)
    public var saveIndicatorLabel: String? = nil
    public var toastMessage: String? = nil
    public var isPrivacyVeilActive: Bool = false
    public var selectedDocIDsForBulk: Set<UUID> = []
    public var isMultiSelectMode: Bool = false
    public var localStorageUsedBytes: Int64 = 0
    public var undoRevisionTick: Int = 0
    public var lastExportedURL: URL? = nil
    public var showShareSheet: Bool = false
    public var pendingOCRReviewTarget: SearchResultItem? = nil

    private var timerTask: Task<Void, Never>?

    public init() {
        let fm = FileManager.default
        let docsDir = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Notebooks", isDirectory: true)
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Notefold", isDirectory: true)
        try? fm.createDirectory(at: docsDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: appSupport, withIntermediateDirectories: true)

        self.workspaceMetaURL = appSupport.appendingPathComponent("workspace_meta.json")
        self.modelsRootURL = appSupport.appendingPathComponent("models", isDirectory: true)
        try? fm.createDirectory(at: modelsRootURL, withIntermediateDirectories: true)
        FileProtectionHelper.excludeFromBackup(at: modelsRootURL)
        self.notepkgStore = NotepkgStore(notebooksRootURL: docsDir)
        self.walJournal = WALRecoveryJournal(journalDir: appSupport.appendingPathComponent("wal_journal", isDirectory: true))
        let idx = try? SearchIndexDatabase(databaseURL: appSupport.appendingPathComponent("index/search_index.sqlite"))
        self.searchIndex = idx
        self.ragPipeline = idx.map { HybridRAGPipeline(searchIndex: $0) }
        self.hasCompletedOnboarding = UserDefaults.standard.bool(forKey: "nf.onboarding.done")
        loadPreferences()

        loadOrSeedWorkspace()
        refreshLocalStorageUsage()
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isVaultConfigured = await self.vaultSession.isConfigured
        }
        consumePendingAppIntent()
        startBackgroundTicker()
    }

    private func loadPreferences() {
        let ud = UserDefaults.standard
        if let raw = ud.string(forKey: "nf.pref.defaultTemplate"), let v = PaperTemplate(rawValue: raw) { defaultPaperTemplate = v }
        if let raw = ud.string(forKey: "nf.pref.appearance"), let v = AppearancePreference(rawValue: raw) { appearance = v }
        if ud.object(forKey: "nf.pref.smartPaper") != nil { smartPaperInversionDefault = ud.bool(forKey: "nf.pref.smartPaper") }
        if ud.object(forKey: "nf.pref.highContrast") != nil { highContrastEnabled = ud.bool(forKey: "nf.pref.highContrast") }
        if let raw = ud.string(forKey: "nf.pref.dockPosition"), let v = DockPosition(rawValue: raw) { dockPosition = v }
        if ud.object(forKey: "nf.pref.leftHanded") != nil { leftHandedMirror = ud.bool(forKey: "nf.pref.leftHanded") }
        if let raw = ud.string(forKey: "nf.pref.batterySaver"), let v = BatterySaverMode(rawValue: raw) { batterySaverMode = v }
        if let raw = ud.string(forKey: "nf.pref.inkBackend"), let v = InkEngineBackend(rawValue: raw) { activeInkBackend = v }
        if ud.object(forKey: "nf.pref.fingerDraw") != nil {
            allowsFingerDrawing = ud.bool(forKey: "nf.pref.fingerDraw")
        } else {
            #if targetEnvironment(simulator)
            // Simulator mouse/trackpad generates finger touches; real iPads stay .pencilOnly by default (§4.8).
            allowsFingerDrawing = true
            #else
            allowsFingerDrawing = false
            #endif
        }
        if ud.object(forKey: "nf.pref.scribbleErase") != nil { scribbleToEraseEnabled = ud.bool(forKey: "nf.pref.scribbleErase") }
        if ud.object(forKey: "nf.pref.twoFingerUndo") != nil { twoFingerUndoEnabled = ud.bool(forKey: "nf.pref.twoFingerUndo") }
        if let raw = ud.string(forKey: "nf.pref.ocrLang") { preferredOCRLanguage = raw }
        if ud.object(forKey: "nf.pref.exifStrip") != nil { exifStripEnabled = ud.bool(forKey: "nf.pref.exifStrip") }
        if ud.object(forKey: "nf.pref.aiMaster") != nil { aiMasterEnabled = ud.bool(forKey: "nf.pref.aiMaster") }
        if ud.object(forKey: "nf.pref.cloudAI") != nil { cloudAIEnabled = ud.bool(forKey: "nf.pref.cloudAI") }
        if let raw = ud.string(forKey: "nf.pref.aiProvider"), let v = LLMProviderKind(rawValue: raw) { selectedProvider = v }
        if let raw = ud.string(forKey: "nf.pref.aiProxyEndpoint") { aiProxyEndpointString = raw }
        if ud.object(forKey: "nf.pref.monthlyCap") != nil { monthlySpendCapUSD = ud.double(forKey: "nf.pref.monthlyCap") }
        if ud.object(forKey: "nf.pref.lockTimeout") != nil { appLockTimeoutSeconds = ud.integer(forKey: "nf.pref.lockTimeout") }
        if ud.object(forKey: "nf.pref.reducedMotion") != nil { reducedMotionOverride = ud.bool(forKey: "nf.pref.reducedMotion") }
        if ud.object(forKey: "nf.pref.autoDeselectEraser") != nil { autoDeselectEraser = ud.bool(forKey: "nf.pref.autoDeselectEraser") }
    }

    private func loadOrSeedWorkspace() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let metaData = try? Data(contentsOf: workspaceMetaURL),
           let meta = try? decoder.decode(WorkspaceMeta.self, from: metaData),
           meta.hasSeededDemo {
            let manifests = notepkgStore.loadAllManifests()
            self.folders = meta.folders
            self.bookmarksByDoc = meta.bookmarksByDoc
            self.conflicts = meta.conflicts
            if !meta.decks.isEmpty { self.decks = meta.decks }
            if let savedModels = meta.localModels, !savedModels.isEmpty { self.localModels = savedModels }

            var docs: [NotefoldDocument] = []
            var pagesMap: [UUID: [Page]] = [:]
            for m in manifests {
                let doc = m.document
                docs.append(doc)
                pagesMap[doc.id] = m.pages
                let anns = notepkgStore.loadPDFAnnotations(docID: doc.id)
                if !anns.isEmpty { pdfAnnotationsByDoc[doc.id] = anns }
                if doc.type == .pdf, let pdf = notepkgStore.loadSourcePDF(docID: doc.id) {
                    pdfDataByDoc[doc.id] = pdf
                }
                if let blocks = notepkgStore.loadJSON([TypedBlock].self, relativePath: "pages/typed_blocks.json", docID: doc.id) {
                    typedBlocksByDoc[doc.id] = blocks
                }
                if let firstPage = m.pages.first {
                    let elems = notepkgStore.loadPageElements(docID: doc.id, pageID: firstPage.id)
                    if !elems.stickyNotes.isEmpty { stickiesByDoc[doc.id] = elems.stickyNotes }
                    if !elems.tapeStrips.isEmpty { tapesByDoc[doc.id] = elems.tapeStrips }
                    if !elems.whiteboardObjects.isEmpty { whiteboardObjectsByDoc[doc.id] = elems.whiteboardObjects }
                }
                for p in m.pages {
                    if let pk = notepkgStore.loadPencilKitData(docID: doc.id, pageID: p.id) {
                        pkDataByPage[p.id] = pk
                    }
                    if let strokes = try? notepkgStore.loadPageStrokes(docID: doc.id, pageID: p.id), !strokes.isEmpty {
                        strokesByPage[p.id] = strokes
                    }
                }
            }
            self.documents = docs
            self.pagesByDoc = pagesMap
            let wal = walJournal
            Task.detached(priority: .utility) {
                let pending = await wal.detectPendingRecoveryCandidates()
                if !pending.isEmpty {
                    await MainActor.run { [weak self] in self?.recoveryCandidates = pending }
                }
            }
            syncWidgetSnapshot()
            return
        }

        // First-ever run: seed deterministic demo workspace once (never duplicates on relaunch!).
        seedAndBootstrap()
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
                WhiteboardObject(kind: .frame, worldBounds: NFRect(x: 80, y: 120, width: 320, height: 220), zIndex: 0, text: "Set-Point & Error", colorHex: NFColorToken.SemanticHex.calloutLight),
                WhiteboardObject(kind: .sticky, worldBounds: NFRect(x: 110, y: 180, width: 220, height: 110), zIndex: 1, text: "e(t) = r(t) - y(t)\nTarget overshoot < 4%", colorHex: NFColorToken.SemanticHex.stickyYellow),
                WhiteboardObject(kind: .shape, worldBounds: NFRect(x: 470, y: 150, width: 210, height: 120), zIndex: 1, text: "PID Controller\nKp + Ki/s + Kd·s", colorHex: NFColorToken.SemanticHex.nodeBlue),
                WhiteboardObject(kind: .shape, worldBounds: NFRect(x: 750, y: 150, width: 190, height: 120), zIndex: 1, text: "Actuator Plant\nG(s) = 1 / (Js² + bs)", colorHex: NFColorToken.SemanticHex.nodeTeal),
                WhiteboardObject(kind: .sticky, worldBounds: NFRect(x: 490, y: 340, width: 240, height: 120), zIndex: 1, text: "Anti-windup clamp prevents integrator saturation during step input.", colorHex: NFColorToken.SemanticHex.stickyRose),
            ]
        }

        if let pdf = documents.first(where: { $0.type == .pdf }),
           let generated = PDFService.generateSampleTextbookPDF(title: pdf.title) {
            pdfDataByDoc[pdf.id] = generated
            pdfAnnotationsByDoc[pdf.id] = [
                PDFAnnotationRecord(documentID: pdf.id, pageIndex: 0, kind: .highlight, pdfPageBounds: NFRect(x: 56, y: 616, width: 420, height: 20), colorHex: NFColorToken.SemanticHex.highlightYellow, text: "H |psi> = E |psi>"),
                PDFAnnotationRecord(documentID: pdf.id, pageIndex: 0, kind: .stamp, pdfPageBounds: NFRect(x: 430, y: 675, width: 120, height: 34), colorHex: NFColorToken.SemanticHex.successLight, text: "EXAM KEY", stampKind: .examKey),
            ]
            bookmarksByDoc[pdf.id] = [
                BookmarkItem(documentID: pdf.id, pageIndex: 0, label: "4.1 Schrödinger Equation"),
                BookmarkItem(documentID: pdf.id, pageIndex: 1, label: "4.2 Harmonic Oscillator"),
            ]
        }

        saveWorkspaceMetaAsync()
        syncWidgetSnapshot()

        // Index non-vault documents in workspace-global search_index.sqlite + persist manifests & content
        let docsSnapshot = documents
        let pagesSnapshot = pagesByDoc
        let stickiesSnap = stickiesByDoc
        let tapesSnap = tapesByDoc
        let boardsSnap = whiteboardObjectsByDoc
        let blocksSnap = typedBlocksByDoc
        let pdfsSnap = pdfDataByDoc
        let annsSnap = pdfAnnotationsByDoc
        let store = notepkgStore
        let idx = searchIndex
        let wal = walJournal
        Task.detached(priority: .utility) {
            for doc in docsSnapshot {
                let docPages = pagesSnapshot[doc.id] ?? []
                try? store.saveManifest(NotepkgManifest(document: doc, pages: docPages))
                if let firstPage = docPages.first {
                    let payload = PageElementsPayload(
                        stickyNotes: stickiesSnap[doc.id] ?? [],
                        tapeStrips: tapesSnap[doc.id] ?? [],
                        whiteboardObjects: boardsSnap[doc.id] ?? []
                    )
                    try? store.savePageElements(payload, docID: doc.id, pageID: firstPage.id)
                }
                if let blocks = blocksSnap[doc.id] {
                    try? store.saveJSON(blocks, relativePath: "pages/typed_blocks.json", docID: doc.id)
                }
                if let pdfBytes = pdfsSnap[doc.id] {
                    _ = try? store.saveSourcePDF(pdfBytes, docID: doc.id)
                }
                if let anns = annsSnap[doc.id] {
                    try? store.savePDFAnnotations(anns, docID: doc.id)
                }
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
            let blocks = [
                TypedBlock(kind: .paragraph, text: "Start typing, or press / to insert a table, LaTeX math, callout, unit calculation, or inline sketch."),
            ]
            typedBlocksByDoc[doc.id] = blocks
            saveTypedBlocksAsync(docID: doc.id)
        }
        if type == .pdf, let sample = PDFService.generateSampleTextbookPDF(title: finalTitle) {
            pdfDataByDoc[doc.id] = sample
            let store = notepkgStore
            Task.detached(priority: .utility) { _ = try? store.saveSourcePDF(sample, docID: doc.id) }
        }
        persistAsync(doc: doc)
        syncWidgetSnapshot()
        openDocument(doc.id)
        flashSavedIndicator()
    }

    public func createInstantQuickNote() {
        createDocument(type: .quickNote, title: "QuickNote \(Self.shortTimeFormatter.string(from: Date()))", template: defaultPaperTemplate, hue: .amber, folderID: nil)
    }

    public func mergeQuickNote(_ quickNoteID: UUID, into targetNotebookID: UUID) {
        guard let qIdx = documents.firstIndex(where: { $0.id == quickNoteID }),
              let tIdx = documents.firstIndex(where: { $0.id == targetNotebookID }),
              let qPages = pagesByDoc[quickNoteID] else { return }
        var targetPages = pagesByDoc[targetNotebookID] ?? []
        let store = notepkgStore
        var copiedInkJobs: [(pageID: UUID, pk: Data?, strokes: [VectorStroke]?)] = []

        for p in qPages {
            let copied = Page(
                documentID: targetNotebookID,
                order: targetPages.count,
                size: p.size,
                template: p.template,
                sectionTitle: "Merged QuickNote",
                plainTextExtract: p.plainTextExtract
            )
            let pk = pkDataByPage[p.id]
            let strokes = strokesByPage[p.id]
            if let pk { pkDataByPage[copied.id] = pk }
            if let strokes { strokesByPage[copied.id] = strokes }
            copiedInkJobs.append((copied.id, pk, strokes))
            targetPages.append(copied)
        }
        if let qStickies = stickiesByDoc[quickNoteID], !qStickies.isEmpty {
            var existing = stickiesByDoc[targetNotebookID] ?? []
            existing.append(contentsOf: qStickies)
            stickiesByDoc[targetNotebookID] = existing
        }
        if let qTapes = tapesByDoc[quickNoteID], !qTapes.isEmpty {
            var existing = tapesByDoc[targetNotebookID] ?? []
            existing.append(contentsOf: qTapes)
            tapesByDoc[targetNotebookID] = existing
        }
        pagesByDoc[targetNotebookID] = targetPages
        documents[tIdx].pageCount = targetPages.count
        documents[tIdx].modifiedAt = Date()
        documents[qIdx].isArchived = true
        documents[qIdx].modifiedAt = Date()

        persistAsync(doc: documents[tIdx])
        persistAsync(doc: documents[qIdx])
        saveElementsAsync(docID: targetNotebookID)
        for job in copiedInkJobs {
            let pid = job.pageID
            let prev = pageWriteChains[pid]
            pageWriteChains[pid] = Task.detached(priority: .utility) {
                await prev?.value
                if let pk = job.pk {
                    try? store.savePencilKitData(pk, docID: targetNotebookID, pageID: pid)
                }
                if let strokes = job.strokes, !strokes.isEmpty {
                    try? store.savePageStrokes(strokes, docID: targetNotebookID, pageID: pid)
                }
            }
        }
        showToast("Merged QuickNote into \(documents[tIdx].title) (ink preserved; original archived non-destructively).")
        openDocument(targetNotebookID, pageIndex: targetPages.count - 1)
    }

    public func moveToTrash(_ docID: UUID) {
        guard let idx = documents.firstIndex(where: { $0.id == docID }) else { return }
        documents[idx].deletedAt = Date()
        documents[idx].modifiedAt = Date()
        closeTab(docID)
        persistAsync(doc: documents[idx])
        syncWidgetSnapshot()
        showToast("Moved to Trash (30-day recovery retention).")
    }

    public func restoreFromTrash(_ docID: UUID) {
        guard let idx = documents.firstIndex(where: { $0.id == docID }) else { return }
        documents[idx].deletedAt = nil
        documents[idx].modifiedAt = Date()
        persistAsync(doc: documents[idx])
        showToast("Document restored.")
    }

    public func deletePermanently(_ docID: UUID) {
        let removedPages = pagesByDoc.removeValue(forKey: docID) ?? []
        for p in removedPages {
            strokesByPage.removeValue(forKey: p.id)
            pkDataByPage.removeValue(forKey: p.id)
            pageWriteChains.removeValue(forKey: p.id)
        }
        stickiesByDoc.removeValue(forKey: docID)
        tapesByDoc.removeValue(forKey: docID)
        typedBlocksByDoc.removeValue(forKey: docID)
        whiteboardObjectsByDoc.removeValue(forKey: docID)
        pdfDataByDoc.removeValue(forKey: docID)
        pdfAnnotationsByDoc.removeValue(forKey: docID)
        bookmarksByDoc.removeValue(forKey: docID)
        conflicts.removeAll { $0.documentID == docID }
        documents.removeAll { $0.id == docID }
        closeTab(docID)
        syncWidgetSnapshot()
        saveWorkspaceMetaAsync()
        let idxDB = searchIndex
        let store = notepkgStore
        Task.detached(priority: .utility) {
            try? await idxDB?.removeDocument(documentID: docID)
            try? store.deleteBundle(docID: docID)
            await MainActor.run { [weak self] in
                self?.refreshLocalStorageUsage()
            }
        }
    }

    public func setDarkPaperInversionDisabled(_ disabled: Bool, for docID: UUID) {
        guard let idx = documents.firstIndex(where: { $0.id == docID }) else { return }
        documents[idx].disableDarkPaperInversion = disabled
        documents[idx].modifiedAt = Date()
        persistAsync(doc: documents[idx])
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
        // Use empty body so StickyNoteCardView shows a genuine placeholder instead of editable text.
        list.append(StickyNoteItem(title: "Idea", body: "", frame: NFRect(x: 90 + offset, y: 140 + offset, width: 220, height: 140)))
        stickiesByDoc[docID] = list
        saveElementsAsync(docID: docID)
        flashSavedIndicator()
    }

    public func addTapeStrip(to docID: UUID) {
        var list = tapesByDoc[docID] ?? []
        let offset = Double(list.count * 48)
        list.append(TapeStripItem(label: "TAP TO REVEAL ANSWER", frame: NFRect(x: 90, y: 260 + offset, width: 290, height: 42)))
        tapesByDoc[docID] = list
        saveElementsAsync(docID: docID)
        flashSavedIndicator()
    }

    public func resetAllTapeStrips(in docID: UUID) {
        guard var list = tapesByDoc[docID] else { return }
        for i in list.indices { list[i].isRevealed = false }
        tapesByDoc[docID] = list
        saveElementsAsync(docID: docID)
        showToast("All tape strips reset for active recall.")
    }

    public func savePencilKitData(_ data: Data, docID: UUID, pageID: UUID) {
        pkDataByPage[pageID] = data
        let title = documents.first(where: { $0.id == docID })?.title ?? "Untitled"
        let pageIdx = pagesByDoc[docID]?.firstIndex(where: { $0.id == pageID }) ?? activePageIndex
        let store = notepkgStore
        let wal = walJournal
        let previousTask = pageWriteChains[pageID]
        pageWriteChains[pageID] = Task.detached(priority: .utility) {
            await previousTask?.value
            _ = try? await wal.appendPencilKit(documentID: docID, documentTitle: title, pageID: pageID, pageIndex: pageIdx, pkData: data)
            try? store.savePencilKitData(data, docID: docID, pageID: pageID)
            await wal.markCheckpointed(documentID: docID, pageID: pageID)
        }
        flashSavedIndicator()
    }

    public func registerCanvasUndoHandlers(
        undo: @escaping () -> Void,
        redo: @escaping () -> Void,
        canUndo: @escaping () -> Bool,
        canRedo: @escaping () -> Bool,
        clearUndo: (() -> Void)? = nil
    ) {
        self.canvasUndoHandler = undo
        self.canvasRedoHandler = redo
        self.canvasCanUndoProvider = canUndo
        self.canvasCanRedoProvider = canRedo
        self.canvasClearUndoHandler = clearUndo
    }

    public var canPerformCanvasUndo: Bool {
        _ = undoRevisionTick
        return canvasCanUndoProvider?() ?? undoStack.canUndo
    }

    public var canPerformCanvasRedo: Bool {
        _ = undoRevisionTick
        return canvasCanRedoProvider?() ?? undoStack.canRedo
    }

    public func performUndo() {
        canvasUndoHandler?()
        undoRevisionTick += 1
    }

    public func performRedo() {
        canvasRedoHandler?()
        undoRevisionTick += 1
    }

    public func restoreHistoryRevision(_ rev: PageRevision) {
        guard let docID = activeDocumentID, let page = activePage else { return }
        // Safety first: save current head state as a new checkpoint before restoring.
        let currentStrokes = strokesByPage[page.id] ?? []
        let currentElems = PageElementsPayload(
            stickyNotes: stickiesByDoc[docID] ?? [],
            tapeStrips: tapesByDoc[docID] ?? [],
            whiteboardObjects: whiteboardObjectsByDoc[docID] ?? []
        )
        let store = notepkgStore
        Task.detached {
            _ = try? store.saveHistoryCheckpoint(docID: docID, pageID: page.id, strokes: currentStrokes, elements: currentElems, summary: "Auto-backup before restore to r\(rev.revNumber)")
            guard let delta = try? store.loadHistoryDelta(docID: docID, deltaRef: rev.deltaRef) else { return }
            let restoredStrokes = (try? StrokeBinaryCodec.decode(delta.strokesData)) ?? []
            try? store.savePageStrokes(restoredStrokes, docID: docID, pageID: page.id)
            try? store.savePageElements(delta.elements, docID: docID, pageID: page.id)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.strokesByPage[page.id] = restoredStrokes
                self.stickiesByDoc[docID] = delta.elements.stickyNotes
                self.tapesByDoc[docID] = delta.elements.tapeStrips
                self.whiteboardObjectsByDoc[docID] = delta.elements.whiteboardObjects
                self.refreshHistoryRevisions()
                self.showToast("Restored Revision #\(rev.revNumber) non-destructively (previous state backed up).")
            }
        }
    }

    public func saveReviewedOCRCopy(for item: SearchResultItem, text: String) {
        let docID = item.documentID
        var blocks = typedBlocksByDoc[docID] ?? []
        blocks.append(TypedBlock(kind: .callout, text: text, calloutTitle: "Reviewed OCR Copy (p. \(item.pageIndex + 1))"))
        typedBlocksByDoc[docID] = blocks
        saveTypedBlocksAsync(docID: docID)
        showToast("Saved reviewed text copy to \(item.documentTitle) (original ink untouched).")
    }

    public func toggleAudioRecording(for docID: UUID) {
        #if os(iOS)
        if isRecordingAudio {
            let duration = audioRecorder.stop()
            isRecordingAudio = false
            if let idx = documents.firstIndex(where: { $0.id == docID }) {
                documents[idx].hasAudioRecording = true
                persistAsync(doc: documents[idx])
            }
            showToast(String(format: "Saved lecture recording (%.0fs).", duration))
            return
        }
        let dir = notepkgStore.bundleURL(for: docID).appendingPathComponent("assets", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("lecture_\(Int(Date().timeIntervalSince1970)).m4a")
        Task {
            let res = await audioRecorder.requestPermissionAndStart(outputURL: url)
            await MainActor.run {
                switch res {
                case .success:
                    self.recordingElapsedSeconds = 0
                    self.isRecordingAudio = true
                    self.showToast("Recording active — ensure legal consent where required.")
                case .failure(let err):
                    self.isRecordingAudio = false
                    self.showToast(err.localizedDescription)
                }
            }
        }
        #else
        showToast("Audio recording requires iPadOS.")
        #endif
    }

    public func saveElementsAsync(docID: UUID) {
        guard let firstPage = pagesByDoc[docID]?.first else { return }
        let payload = PageElementsPayload(
            stickyNotes: stickiesByDoc[docID] ?? [],
            tapeStrips: tapesByDoc[docID] ?? [],
            whiteboardObjects: whiteboardObjectsByDoc[docID] ?? []
        )
        let store = notepkgStore
        Task.detached(priority: .utility) {
            try? store.savePageElements(payload, docID: docID, pageID: firstPage.id)
        }
    }

    public func saveTypedBlocksAsync(docID: UUID) {
        let blocks = typedBlocksByDoc[docID] ?? []
        let store = notepkgStore
        Task.detached(priority: .utility) {
            try? store.saveJSON(blocks, relativePath: "pages/typed_blocks.json", docID: docID)
        }
    }

    public func savePDFAnnotationsAsync(docID: UUID) {
        let anns = pdfAnnotationsByDoc[docID] ?? []
        let store = notepkgStore
        Task.detached(priority: .utility) {
            try? store.savePDFAnnotations(anns, docID: docID)
        }
    }

    public func saveWorkspaceMetaAsync() {
        let meta = WorkspaceMeta(
            hasSeededDemo: true,
            folders: folders,
            bookmarksByDoc: bookmarksByDoc,
            conflicts: conflicts,
            decks: decks,
            localModels: localModels
        )
        let url = workspaceMetaURL
        Task.detached(priority: .utility) {
            let enc = JSONEncoder()
            enc.dateEncodingStrategy = .iso8601
            if let data = try? enc.encode(meta) {
                try? data.write(to: url, options: .atomic)
                FileProtectionHelper.protectComplete(at: url)
            }
        }
        refreshLocalStorageUsage()
    }

    public func refreshLocalStorageUsage() {
        let docsRoot = notepkgStore.notebooksRootURL
        let appSupportRoot = workspaceMetaURL.deletingLastPathComponent()
        Task.detached(priority: .utility) {
            let total = Self.directorySizeBytes(at: docsRoot) + Self.directorySizeBytes(at: appSupportRoot)
            await MainActor.run { [weak self] in
                self?.localStorageUsedBytes = total
            }
        }
    }

    public var formattedLocalStorageUsage: String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return "\(formatter.string(fromByteCount: localStorageUsedBytes)) used"
    }

    public var localStorageProgressFraction: Double {
        let softQuotaBytes = 512.0 * 1024.0 * 1024.0 // 512 MB visual workspace bar
        return min(max(Double(localStorageUsedBytes) / softQuotaBytes, localStorageUsedBytes > 0 ? 0.02 : 0.0), 1.0)
    }

    private nonisolated static func directorySizeBytes(at url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else {
            return 0
        }
        var sum: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  vals.isRegularFile == true,
                  let size = vals.fileSize else { continue }
            sum += Int64(size)
        }
        return sum
    }

    public func renameFolder(_ folderID: UUID, to newName: String) {
        let clean = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let idx = folders.firstIndex(where: { $0.id == folderID }) else { return }
        folders[idx].name = clean
        folders[idx].updatedAt = Date()
        saveWorkspaceMetaAsync()
        showToast("Renamed folder to \(clean).")
    }

    /// Removes the folder non-destructively — child docs become unfiled and child folders re-parent.
    public func deleteFolder(_ folderID: UUID) {
        guard let idx = folders.firstIndex(where: { $0.id == folderID }) else { return }
        let parentID = folders[idx].parentID
        let name = folders[idx].name
        for i in folders.indices where folders[i].parentID == folderID {
            folders[i].parentID = parentID
        }
        for i in documents.indices where documents[i].folderID == folderID {
            documents[i].folderID = nil
            persistAsync(doc: documents[i])
        }
        folders.remove(at: idx)
        if selectedFolderID == folderID { selectedFolderID = nil }
        saveWorkspaceMetaAsync()
        showToast("Removed folder '\(name)' (documents moved to Unorganized).")
    }

    /// Writes strictly NON-VAULT summary data to the App Group for WidgetKit (§7.3).
    public func syncWidgetSnapshot() {
        guard let defaults = UserDefaults(suiteName: "group.com.notefold.app") else { return }
        let titles = documents
            .filter { !$0.isLockedVault && $0.deletedAt == nil && !$0.isArchived }
            .sorted { $0.modifiedAt > $1.modifiedAt }
            .prefix(3)
            .map(\.title)
        let due = decks.map(\.dueCount).reduce(0, +)
        defaults.set(Array(titles), forKey: "nf.widget.recentNonVaultTitles")
        defaults.set(due, forKey: "nf.widget.dueFlashcardCount")
    }

    public func consumePendingAppIntent() {
        let ud = UserDefaults.standard
        if let title = ud.string(forKey: "nf.intent.pendingQuickNote") {
            ud.removeObject(forKey: "nf.intent.pendingQuickNote")
            hasCompletedOnboarding = true
            createDocument(type: .quickNote, title: title, template: defaultPaperTemplate, hue: .amber, folderID: nil)
        }
        if let query = ud.string(forKey: "nf.intent.pendingSearch") {
            ud.removeObject(forKey: "nf.intent.pendingSearch")
            hasCompletedOnboarding = true
            activeDocumentID = nil
            primaryDestination = .search
            performUniversalSearch(query)
        }
        let mins = ud.integer(forKey: "nf.intent.pendingTimerMinutes")
        if mins > 0 {
            ud.removeObject(forKey: "nf.intent.pendingTimerMinutes")
            hasCompletedOnboarding = true
            timekeeper.mode = .pomodoro
            timekeeper.remainingSeconds = TimeInterval(mins * 60)
            timekeeper.isRunning = true
            activeDocumentID = nil
            primaryDestination = .study
        }
        if ud.bool(forKey: "nf.intent.pendingStudyReview") {
            ud.removeObject(forKey: "nf.intent.pendingStudyReview")
            hasCompletedOnboarding = true
            activeDocumentID = nil
            primaryDestination = .study
        }
    }

    public func localModelURL(for modelID: String) -> URL {
        modelsRootURL.appendingPathComponent(modelID, isDirectory: true)
    }

    public struct LocalModelInstallError: LocalizedError, Sendable {
        public let message: String
        public var errorDescription: String? { message }
    }

    public func installVerifiedLocalModel(id modelID: String, sourceURL: URL, expectedSHA256: String) -> Result<URL, LocalModelInstallError> {
        guard let idx = localModels.firstIndex(where: { $0.id == modelID }) else {
            return .failure(LocalModelInstallError(message: "Unknown model ID."))
        }
        let cleanHex = expectedSHA256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleanHex.count == 64 else {
            return .failure(LocalModelInstallError(message: "Enter a valid 64-character SHA-256 hex digest."))
        }
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }
        guard LocalModelManager.verifyFile(at: sourceURL, expectedHex: cleanHex) else {
            localModels[idx].state = .failedIntegrity
            saveWorkspaceMetaAsync()
            return .failure(LocalModelInstallError(message: "SHA-256 mismatch — file rejected."))
        }
        let destDir = localModelURL(for: modelID)
        let destFile = destDir.appendingPathComponent(sourceURL.lastPathComponent)
        do {
            try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: destFile.path) {
                try FileManager.default.removeItem(at: destFile)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destFile)
            FileProtectionHelper.protectComplete(at: destFile)
            FileProtectionHelper.excludeFromBackup(at: destDir)
            localModels[idx].state = .verifiedInstalled
            saveWorkspaceMetaAsync()
            refreshLocalStorageUsage()
            return .success(destFile)
        } catch {
            localModels[idx].state = .failedIntegrity
            return .failure(LocalModelInstallError(message: "Copy failed: \(error.localizedDescription)"))
        }
    }

    public func removeLocalModel(id modelID: String) {
        guard let idx = localModels.firstIndex(where: { $0.id == modelID }) else { return }
        let destDir = localModelURL(for: modelID)
        try? FileManager.default.removeItem(at: destDir)
        localModels[idx].state = .available
        saveWorkspaceMetaAsync()
        refreshLocalStorageUsage()
        showToast("Removed local model weights from device.")
    }

    public func commitStroke(_ stroke: VectorStroke, pageID: UUID) {
        var list = strokesByPage[pageID] ?? []
        list.append(stroke)
        strokesByPage[pageID] = list
        let docID = activeDocumentID ?? UUID()
        let title = activeDocument?.title ?? "Untitled"
        let pageIdx = pagesByDoc[docID]?.firstIndex(where: { $0.id == pageID }) ?? activePageIndex
        let wal = walJournal
        let store = notepkgStore
        let snapshot = list
        let previousTask = pageWriteChains[pageID]
        pageWriteChains[pageID] = Task.detached(priority: .utility) {
            await previousTask?.value
            _ = try? await wal.append(documentID: docID, documentTitle: title, pageID: pageID, pageIndex: pageIdx, strokes: snapshot)
            try? store.savePageStrokes(snapshot, docID: docID, pageID: pageID)
            await wal.markCheckpointed(documentID: docID, pageID: pageID)
        }
        flashSavedIndicator()
    }

    public func replaceStrokes(_ strokes: [VectorStroke], docID: UUID, pageID: UUID) {
        strokesByPage[pageID] = strokes
        let store = notepkgStore
        let previousTask = pageWriteChains[pageID]
        pageWriteChains[pageID] = Task.detached(priority: .utility) {
            await previousTask?.value
            try? store.savePageStrokes(strokes, docID: docID, pageID: pageID)
        }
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
        let trimmedProxy = aiProxyEndpointString.trimmingCharacters(in: .whitespacesAndNewlines)
        let proxyURL = trimmedProxy.isEmpty ? nil : URL(string: trimmedProxy)

        Task {
            do {
                let res = try await rag.answer(
                    query: trimmed,
                    scopeDocumentIDs: scopeIDs,
                    lockedVaultIDs: lockedIDs,
                    provider: provider,
                    aiEnabled: aiOn,
                    cloudAIEnabled: cloudOn,
                    proxyEndpoint: proxyURL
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
        isDerivingVaultKey = true
        defer { isDerivingVaultKey = false }
        do {
            #if DEBUG
            // Pure-Swift 64 MiB Argon2id runs very slowly unoptimized (-Onone) in Debug;
            // Release builds enforce the full RFC 9106 §7.2 interactive baseline (64 MiB, t=3, p=1).
            let kdf = Argon2id.Parameters(memoryKiB: 2048, iterations: 2, parallelism: 1, outputLength: 32)
            #else
            let kdf = Argon2id.Parameters.interactive
            #endif
            let result = try await vaultSession.setup(passphrase: passphrase, kdfParams: kdf)
            if BiometricAuthService.isBiometryAvailable {
                try? await vaultSession.enrollBiometricUnlock()
            }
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
        let outcome = await BiometricAuthService.authenticateWithContext()
        switch outcome {
        case .authenticated(let context):
            do {
                try await vaultSession.unlockWithBiometricKey(context: context)
                isVaultUnlocked = true
                vaultLockError = nil
            } catch KeychainError.itemNotFound {
                isVaultUnlocked = false
                vaultLockError = "Biometric key not yet enrolled. Unlock once with your passphrase to enable \(BiometricAuthService.biometryLabel)."
            } catch {
                isVaultUnlocked = false
                vaultLockError = "Biometric unlock could not decrypt vault key — enter your passphrase to verify."
            }
        case .biometryEnrollmentChanged:
            isVaultUnlocked = false
            vaultLockError = "Biometry enrollment changed — please re-enter your passphrase to verify."
        case .cancelled:
            break
        case .unavailable(let msg), .failed(let msg):
            isVaultUnlocked = false
            vaultLockError = msg
        }
    }

    public func unlockVault(passphrase: String) async -> Bool {
        isDerivingVaultKey = true
        defer { isDerivingVaultKey = false }
        do {
            try await vaultSession.unlock(passphrase: passphrase)
            if BiometricAuthService.isBiometryAvailable {
                try? await vaultSession.enrollBiometricUnlock()
            }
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
        canvasClearUndoHandler?()
        undoRevisionTick += 1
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
        saveWorkspaceMetaAsync()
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
        syncWidgetSnapshot()
        saveWorkspaceMetaAsync()
        Task.detached(priority: .utility) {
            try? store.saveManifest(NotepkgManifest(document: doc, pages: pages))
            if let idx {
                if doc.isLockedVault || doc.deletedAt != nil {
                    try? await idx.removeDocument(documentID: doc.id)
                } else {
                    for p in pages {
                        try? await idx.upsertChunk(chunkID: "\(doc.id.uuidString)_\(p.order)", document: doc, pageIndex: p.order, body: p.plainTextExtract, sourceType: doc.type == .pdf ? .pdfText : .typed, confidence: 1.0)
                    }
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
