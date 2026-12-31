import Foundation

// MARK: - Navigation & Workspace Contract (Unified across §2.5, §4.1, §4.2)

public enum PrimaryDestination: String, CaseIterable, Codable, Sendable, Identifiable {
    case home
    case library
    case search
    case study
    case whiteboards

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .home: return "Home"
        case .library: return "Library"
        case .search: return "Search"
        case .study: return "Study"
        case .whiteboards: return "Whiteboards"
        }
    }

    public var shortTitle: String {
        switch self {
        case .whiteboards: return "Boards"
        default: return title
        }
    }

    public var systemImage: String {
        switch self {
        case .home: return "house"
        case .library: return "books.vertical"
        case .search: return "magnifyingglass"
        case .study: return "rectangle.on.rectangle.angled"
        case .whiteboards: return "scribble.variable"
        }
    }
}

public enum LibrarySidebarItem: String, CaseIterable, Codable, Sendable, Identifiable {
    case allNotes
    case favorites
    case quickNotes
    case shared
    case typedDocs
    case archived
    case lockedVault

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .allNotes: return "All Notes"
        case .favorites: return "Favorites"
        case .quickNotes: return "QuickNotes"
        case .shared: return "Shared"
        case .typedDocs: return "Typed Docs"
        case .archived: return "Archived"
        case .lockedVault: return "Locked Vault"
        }
    }

    public var systemImage: String {
        switch self {
        case .allNotes: return "doc.text"
        case .favorites: return "star"
        case .quickNotes: return "bolt"
        case .shared: return "person.2"
        case .typedDocs: return "text.alignleft"
        case .archived: return "archivebox"
        case .lockedVault: return "lock.shield"
        }
    }
}

public enum SmartCollection: String, CaseIterable, Codable, Sendable, Identifiable {
    case recent
    case reviewDue
    case unorganized
    case recordings
    case conflicts
    case trash

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .recent: return "Recent"
        case .reviewDue: return "Review Due"
        case .unorganized: return "Unorganized"
        case .recordings: return "Recordings"
        case .conflicts: return "Conflicts"
        case .trash: return "Trash"
        }
    }

    public var systemImage: String {
        switch self {
        case .recent: return "clock"
        case .reviewDue: return "sparkles.rectangle.stack"
        case .unorganized: return "tray"
        case .recordings: return "waveform"
        case .conflicts: return "exclamationmark.triangle"
        case .trash: return "trash"
        }
    }
}

public enum DocumentFilterTab: String, CaseIterable, Codable, Sendable, Identifiable {
    case all = "All"
    case notebooks = "Notebooks"
    case pdfs = "PDFs"
    case whiteboards = "Whiteboards"
    case typedDocs = "Typed Docs"

    public var id: String { rawValue }
}

public enum LibrarySortOrder: String, CaseIterable, Codable, Sendable, Identifiable {
    case dateModified = "Date Modified"
    case dateCreated = "Date Created"
    case name = "Name"
    case manual = "Manual"

    public var id: String { rawValue }
}

// MARK: - Appearance & Ergonomics

public enum AppearancePreference: String, CaseIterable, Codable, Sendable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"
    public var id: String { rawValue }
}

public enum DockPosition: String, CaseIterable, Codable, Sendable, Identifiable {
    case top = "Top"
    case bottom = "Bottom"
    case left = "Left"
    case right = "Right"
    public var id: String { rawValue }
}

public enum BatterySaverMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case adaptive = "Adaptive (120Hz / 60Hz Thermal)"
    case performance = "120Hz ProMotion"
    case saver60Hz = "60Hz Battery Saver"
    public var id: String { rawValue }
}

// MARK: - Folder Visual Identity (WCAG AA Pairs)

public enum FolderHue: String, CaseIterable, Codable, Sendable, Identifiable {
    case indigo
    case teal
    case amber
    case coral
    case violet
    case slate

    public var id: String { rawValue }

    public var displayName: String { rawValue.capitalized }

    public var lightFillHex: String {
        switch self {
        case .indigo: return "#3E45A0"
        case .teal: return "#0E7490"
        case .amber: return "#F1AE39"
        case .coral: return "#EE7565"
        case .violet: return "#6D28D9"
        case .slate: return "#334155"
        }
    }

    public var darkFillHex: String {
        switch self {
        case .indigo: return "#3C41A2"
        case .teal: return "#155E75"
        case .amber: return "#EFA82F"
        case .coral: return "#EC6053"
        case .violet: return "#5B21B6"
        case .slate: return "#475569"
        }
    }

    public var textHex: String {
        switch self {
        case .amber, .coral: return "#1C1917"
        case .indigo, .teal, .violet, .slate: return "#FFFFFF"
        }
    }
}

public enum FolderIcon: String, CaseIterable, Codable, Sendable, Identifiable {
    case brain = "brain.head.profile"
    case cpu = "cpu"
    case graduationcap = "graduationcap"
    case calendar = "calendar"
    case atom = "atom"
    case function = "function"
    case book = "book.closed"
    case folder = "folder"
    case flask = "flask"
    case chart = "chart.xyaxis.line"
    case lightbulb = "lightbulb"
    case briefcase = "briefcase"

    public var id: String { rawValue }
}

// MARK: - Core Entities (Stable UUIDs per §5.3)

public struct Workspace: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var name: String
    public var createdAt: Date
    public var schemaVersion: Int

    public init(id: UUID = UUID(), name: String = "Personal", createdAt: Date = Date(), schemaVersion: Int = NotefoldSchemaVersion.current) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.schemaVersion = schemaVersion
    }
}

public struct Folder: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: UUID
    public var parentID: UUID?
    public var name: String
    public var hue: FolderHue
    public var icon: FolderIcon
    public var sortIndex: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        parentID: UUID? = nil,
        name: String,
        hue: FolderHue = .indigo,
        icon: FolderIcon = .folder,
        sortIndex: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.parentID = parentID
        self.name = name
        self.hue = hue
        self.icon = icon
        self.sortIndex = sortIndex
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public enum DocumentType: String, CaseIterable, Codable, Sendable, Identifiable {
    case notebook
    case quickNote
    case pdf
    case whiteboard
    case typedDoc

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .notebook: return "Notebook"
        case .quickNote: return "QuickNote"
        case .pdf: return "PDF"
        case .whiteboard: return "Whiteboard"
        case .typedDoc: return "Typed Doc"
        }
    }

    public var systemImage: String {
        switch self {
        case .notebook: return "book.pages"
        case .quickNote: return "bolt.fill"
        case .pdf: return "doc.richtext"
        case .whiteboard: return "rectangle.3.group"
        case .typedDoc: return "doc.text"
        }
    }
}

public enum DocumentSyncState: String, Codable, Sendable {
    case localOnly
    case synced
    case syncing
    case offlinePending
    case conflict
}

public enum PaperTemplate: String, CaseIterable, Codable, Sendable, Identifiable {
    case blank = "Blank"
    case ruled = "Ruled"
    case narrowRuled = "Narrow Ruled"
    case grid = "Grid"
    case dotted = "Dotted"
    case cornell = "Cornell"
    case planner = "Planner"
    case engineeringGraph = "Engineering Graph"
    case coordinateGrid = "Coordinate Grid"
    case isometricGrid = "Isometric Grid"
    case musicStaff = "Music Staff"
    case labNote = "Lab Note"

    public var id: String { rawValue }

    public var isSpecialized: Bool {
        switch self {
        case .blank, .ruled, .narrowRuled, .grid, .dotted, .cornell: return false
        case .planner, .engineeringGraph, .coordinateGrid, .isometricGrid, .musicStaff, .labNote: return true
        }
    }
}

public enum PaperSizePreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case a4 = "A4"
    case a5 = "A5"
    case usLetter = "US Letter"
    case legal = "Legal"
    case b5 = "B5"
    case whiteboard = "Infinite Canvas"

    public var id: String { rawValue }

    public var portraitSize: NFSize {
        switch self {
        case .a4: return .a4Portrait
        case .a5: return .a5Portrait
        case .usLetter: return .usLetterPortrait
        case .legal: return .legalPortrait
        case .b5: return .b5Portrait
        case .whiteboard: return .whiteboardTile
        }
    }
}

public struct NotefoldDocument: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var folderID: UUID?
    public var type: DocumentType
    public var title: String
    public var subtitle: String
    public var isFavorite: Bool
    public var isArchived: Bool
    public var isLockedVault: Bool
    public var isShared: Bool
    public var cloudAIExcluded: Bool
    public var disableDarkPaperInversion: Bool
    public var tags: [String]
    public var pageCount: Int
    public var defaultTemplate: PaperTemplate
    public var paperSize: PaperSizePreset
    public var coverHue: FolderHue
    public var syncState: DocumentSyncState
    public var hasAudioRecording: Bool
    public var hasDueFlashcards: Bool
    public var sourcePDFChecksum: String?
    public var deletedAt: Date?
    public var createdAt: Date
    public var modifiedAt: Date
    public var schemaVersion: Int
    public var lastClock: HybridLogicalClock?

    public init(
        id: UUID = UUID(),
        folderID: UUID? = nil,
        type: DocumentType = .notebook,
        title: String,
        subtitle: String = "",
        isFavorite: Bool = false,
        isArchived: Bool = false,
        isLockedVault: Bool = false,
        isShared: Bool = false,
        cloudAIExcluded: Bool = false,
        disableDarkPaperInversion: Bool = false,
        tags: [String] = [],
        pageCount: Int = 1,
        defaultTemplate: PaperTemplate = .dotted,
        paperSize: PaperSizePreset = .a4,
        coverHue: FolderHue = .indigo,
        syncState: DocumentSyncState = .localOnly,
        hasAudioRecording: Bool = false,
        hasDueFlashcards: Bool = false,
        sourcePDFChecksum: String? = nil,
        deletedAt: Date? = nil,
        createdAt: Date = Date(),
        modifiedAt: Date = Date(),
        schemaVersion: Int = NotefoldSchemaVersion.current,
        lastClock: HybridLogicalClock? = nil
    ) {
        self.id = id
        self.folderID = folderID
        self.type = type
        self.title = title
        self.subtitle = subtitle
        self.isFavorite = isFavorite
        self.isArchived = isArchived
        self.isLockedVault = isLockedVault
        self.isShared = isShared
        self.cloudAIExcluded = cloudAIExcluded
        self.disableDarkPaperInversion = disableDarkPaperInversion
        self.tags = tags
        self.pageCount = pageCount
        self.defaultTemplate = defaultTemplate
        self.paperSize = paperSize
        self.coverHue = coverHue
        self.syncState = syncState
        self.hasAudioRecording = hasAudioRecording
        self.hasDueFlashcards = hasDueFlashcards
        self.sourcePDFChecksum = sourcePDFChecksum
        self.deletedAt = deletedAt
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.schemaVersion = schemaVersion
        self.lastClock = lastClock
    }
}

public struct Page: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let documentID: UUID
    public var order: Int
    public var size: NFSize
    public var template: PaperTemplate
    public var rotationDegrees: Int
    public var sectionTitle: String?
    public var isBookmarked: Bool
    public var layers: [Layer]
    public var plainTextExtract: String
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        documentID: UUID,
        order: Int,
        size: NFSize = .a4Portrait,
        template: PaperTemplate = .dotted,
        rotationDegrees: Int = 0,
        sectionTitle: String? = nil,
        isBookmarked: Bool = false,
        layers: [Layer]? = nil,
        plainTextExtract: String = "",
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.documentID = documentID
        self.order = order
        self.size = size
        self.template = template
        self.rotationDegrees = rotationDegrees
        self.sectionTitle = sectionTitle
        self.isBookmarked = isBookmarked
        self.layers = layers ?? [Layer(name: "Layer 1", zIndex: 0)]
        self.plainTextExtract = plainTextExtract
        self.updatedAt = updatedAt
    }
}

public struct Layer: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var name: String
    public var opacity: Double
    public var isLocked: Bool
    public var isVisible: Bool
    public var zIndex: Int

    public init(
        id: UUID = UUID(),
        name: String,
        opacity: Double = 1.0,
        isLocked: Bool = false,
        isVisible: Bool = true,
        zIndex: Int = 0
    ) {
        self.id = id
        self.name = name
        self.opacity = min(max(opacity, 0), 1)
        self.isLocked = isLocked
        self.isVisible = isVisible
        self.zIndex = zIndex
    }
}

public struct PageRevision: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let pageID: UUID
    public let documentID: UUID
    public let revNumber: Int
    public let deltaRef: String
    public let summary: String
    public let authorDevice: String
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        pageID: UUID,
        documentID: UUID,
        revNumber: Int,
        deltaRef: String,
        summary: String,
        authorDevice: String = "This iPad",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.pageID = pageID
        self.documentID = documentID
        self.revNumber = revNumber
        self.deltaRef = deltaRef
        self.summary = summary
        self.authorDevice = authorDevice
        self.createdAt = createdAt
    }
}

// MARK: - Rich Canvas Elements

public struct StickyNoteItem: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var layerID: UUID?
    public var title: String
    public var body: String
    public var frame: NFRect
    public var colorHex: String
    public var isStarred: Bool
    public var isCollapsed: Bool
    public var tombstone: Bool
    public var clock: HybridLogicalClock?

    public init(
        id: UUID = UUID(),
        layerID: UUID? = nil,
        title: String = "Note",
        body: String = "",
        frame: NFRect = NFRect(x: 60, y: 120, width: 220, height: 150),
        colorHex: String = "#FEF08A",
        isStarred: Bool = false,
        isCollapsed: Bool = false,
        tombstone: Bool = false,
        clock: HybridLogicalClock? = nil
    ) {
        self.id = id
        self.layerID = layerID
        self.title = title
        self.body = body
        self.frame = frame
        self.colorHex = colorHex
        self.isStarred = isStarred
        self.isCollapsed = isCollapsed
        self.tombstone = tombstone
        self.clock = clock
    }
}

public struct TapeStripItem: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var label: String
    public var frame: NFRect
    public var angleDegrees: Double
    public var patternHex: String
    public var isRevealed: Bool
    public var tombstone: Bool

    public init(
        id: UUID = UUID(),
        label: String = "TAP TO REVEAL ANSWER",
        frame: NFRect,
        angleDegrees: Double = 0,
        patternHex: String = "#7DD3FC",
        isRevealed: Bool = false,
        tombstone: Bool = false
    ) {
        self.id = id
        self.label = label
        self.frame = frame
        self.angleDegrees = angleDegrees
        self.patternHex = patternHex
        self.isRevealed = isRevealed
        self.tombstone = tombstone
    }
}

public enum PDFStampKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case approved = "APPROVED"
    case reviewed = "REVIEWED"
    case important = "IMPORTANT"
    case verify = "VERIFY"
    case confidential = "CONFIDENTIAL"
    case examKey = "EXAM KEY"
    case completed = "DONE"
    case question = "QUESTION"

    public var id: String { rawValue }
}

/// PDF annotation records ALWAYS store PDF page-space bounds, never screen coordinates.
public struct PDFAnnotationRecord: Codable, Sendable, Identifiable, Equatable {
    public enum Kind: String, Codable, Sendable {
        case highlight
        case underline
        case strikethrough
        case comment
        case stamp
        case signature
        case inkOverlay
        case tape
    }

    public let id: UUID
    public let documentID: UUID
    public let pageIndex: Int
    public var kind: Kind
    public var pdfPageBounds: NFRect
    public var colorHex: String
    public var text: String
    public var stampKind: PDFStampKind?
    public var author: String
    public var createdAt: Date
    public var modifiedAt: Date
    public var tombstone: Bool

    public init(
        id: UUID = UUID(),
        documentID: UUID,
        pageIndex: Int,
        kind: Kind,
        pdfPageBounds: NFRect,
        colorHex: String = "#FDE047",
        text: String = "",
        stampKind: PDFStampKind? = nil,
        author: String = "Local",
        createdAt: Date = Date(),
        modifiedAt: Date = Date(),
        tombstone: Bool = false
    ) {
        self.id = id
        self.documentID = documentID
        self.pageIndex = pageIndex
        self.kind = kind
        self.pdfPageBounds = pdfPageBounds
        self.colorHex = colorHex
        self.text = text
        self.stampKind = stampKind
        self.author = author
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.tombstone = tombstone
    }
}

public struct WhiteboardObject: Codable, Sendable, Identifiable, Equatable {
    public enum Kind: String, Codable, Sendable {
        case frame
        case sticky
        case text
        case shape
        case connector
        case inkGroup
        case image
    }

    public let id: UUID
    public var kind: Kind
    public var worldBounds: NFRect
    public var zIndex: Int
    public var text: String
    public var colorHex: String
    public var connectedFromID: UUID?
    public var connectedToID: UUID?
    public var isLocked: Bool
    public var tombstone: Bool
    public var clock: HybridLogicalClock?

    public init(
        id: UUID = UUID(),
        kind: Kind,
        worldBounds: NFRect,
        zIndex: Int = 0,
        text: String = "",
        colorHex: String = "#EEF2FF",
        connectedFromID: UUID? = nil,
        connectedToID: UUID? = nil,
        isLocked: Bool = false,
        tombstone: Bool = false,
        clock: HybridLogicalClock? = nil
    ) {
        self.id = id
        self.kind = kind
        self.worldBounds = worldBounds
        self.zIndex = zIndex
        self.text = text
        self.colorHex = colorHex
        self.connectedFromID = connectedFromID
        self.connectedToID = connectedToID
        self.isLocked = isLocked
        self.tombstone = tombstone
        self.clock = clock
    }
}

public struct BookmarkItem: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let documentID: UUID
    public var pageIndex: Int
    public var label: String
    public var createdAt: Date

    public init(id: UUID = UUID(), documentID: UUID, pageIndex: Int, label: String, createdAt: Date = Date()) {
        self.id = id
        self.documentID = documentID
        self.pageIndex = pageIndex
        self.label = label
        self.createdAt = createdAt
    }
}

public struct StickerItem: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var collection: String
    public var name: String
    public var symbolName: String
    public var colorHex: String

    public init(id: UUID = UUID(), collection: String, name: String, symbolName: String, colorHex: String = "#2563EB") {
        self.id = id
        self.collection = collection
        self.name = name
        self.symbolName = symbolName
        self.colorHex = colorHex
    }
}

// MARK: - Search, Confidence & Citations

public enum SearchSourceType: String, Codable, Sendable {
    case title
    case typed
    case pdfText
    case ocrImage
    case htrHandwriting
    case audioTranscript
    case tag
}

public struct SearchResultItem: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let documentID: UUID
    public let documentTitle: String
    public let documentType: DocumentType
    public let pageIndex: Int
    public let snippet: String
    public let sourceType: SearchSourceType
    /// Confidence in [0, 1]. 1.0 for typed/title/native PDF text; < 0.75 triggers low-confidence warning.
    public let confidence: Double
    public let rankScore: Double
    public let timestampRangeSeconds: ClosedRange<Double>?

    public var isLowConfidence: Bool {
        (sourceType == .ocrImage || sourceType == .htrHandwriting) && confidence < 0.78
    }

    public init(
        id: UUID = UUID(),
        documentID: UUID,
        documentTitle: String,
        documentType: DocumentType,
        pageIndex: Int,
        snippet: String,
        sourceType: SearchSourceType,
        confidence: Double = 1.0,
        rankScore: Double = 0,
        timestampRangeSeconds: ClosedRange<Double>? = nil
    ) {
        self.id = id
        self.documentID = documentID
        self.documentTitle = documentTitle
        self.documentType = documentType
        self.pageIndex = pageIndex
        self.snippet = snippet
        self.sourceType = sourceType
        self.confidence = min(max(confidence, 0), 1)
        self.rankScore = rankScore
        self.timestampRangeSeconds = timestampRangeSeconds
    }
}

public struct CitationRef: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: UUID
    public let documentID: UUID
    public let documentTitle: String
    public let pageNumber: Int
    public let excerpt: String
    public let confidence: Double

    public var isLowConfidence: Bool { confidence < 0.78 }

    public init(
        id: UUID = UUID(),
        documentID: UUID,
        documentTitle: String,
        pageNumber: Int,
        excerpt: String = "",
        confidence: Double = 1.0
    ) {
        self.id = id
        self.documentID = documentID
        self.documentTitle = documentTitle
        self.pageNumber = pageNumber
        self.excerpt = excerpt
        self.confidence = confidence
    }
}

// MARK: - Sync Conflicts & Crash Recovery

public struct ConflictBranchRecord: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let documentID: UUID
    public let documentTitle: String
    public let pageIndex: Int
    public let localDeviceName: String
    public let remoteDeviceName: String
    public let localTimestamp: Date
    public let remoteTimestamp: Date
    public let localPreview: String
    public let remotePreview: String
    public let reason: String
    public var resolved: Bool

    public init(
        id: UUID = UUID(),
        documentID: UUID,
        documentTitle: String,
        pageIndex: Int,
        localDeviceName: String = "This iPad",
        remoteDeviceName: String,
        localTimestamp: Date,
        remoteTimestamp: Date,
        localPreview: String,
        remotePreview: String,
        reason: String,
        resolved: Bool = false
    ) {
        self.id = id
        self.documentID = documentID
        self.documentTitle = documentTitle
        self.pageIndex = pageIndex
        self.localDeviceName = localDeviceName
        self.remoteDeviceName = remoteDeviceName
        self.localTimestamp = localTimestamp
        self.remoteTimestamp = remoteTimestamp
        self.localPreview = localPreview
        self.remotePreview = remotePreview
        self.reason = reason
        self.resolved = resolved
    }
}

public struct CrashRecoveryCandidate: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let documentID: UUID
    public let documentTitle: String
    public let pageIndex: Int
    public let uncommittedStrokeCount: Int
    public let capturedAt: Date
    public let walChecksum: String

    public init(
        id: UUID = UUID(),
        documentID: UUID,
        documentTitle: String,
        pageIndex: Int,
        uncommittedStrokeCount: Int,
        capturedAt: Date,
        walChecksum: String
    ) {
        self.id = id
        self.documentID = documentID
        self.documentTitle = documentTitle
        self.pageIndex = pageIndex
        self.uncommittedStrokeCount = uncommittedStrokeCount
        self.capturedAt = capturedAt
        self.walChecksum = walChecksum
    }
}
