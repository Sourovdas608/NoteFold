import Foundation
import NotefoldCore

// MARK: - Unlimited Command-Pattern Undo/Redo Stack (Cleared on Vault Lock, ST-20)

public struct UndoRedoStack<State: Sendable & Equatable>: Sendable {
    private var undoHistory: [State] = []
    private var redoHistory: [State] = []
    private let maxEntries: Int

    public init(maxEntries: Int = 500) {
        self.maxEntries = max(1, maxEntries)
    }

    public var canUndo: Bool { !undoHistory.isEmpty }
    public var canRedo: Bool { !redoHistory.isEmpty }
    public var undoCount: Int { undoHistory.count }
    public var redoCount: Int { redoHistory.count }

    public mutating func push(previousState: State) {
        undoHistory.append(previousState)
        if undoHistory.count > maxEntries {
            undoHistory.removeFirst(undoHistory.count - maxEntries)
        }
        redoHistory.removeAll()
    }

    public mutating func undo(currentState: State) -> State? {
        guard let prev = undoHistory.popLast() else { return nil }
        redoHistory.append(currentState)
        return prev
    }

    public mutating func redo(currentState: State) -> State? {
        guard let next = redoHistory.popLast() else { return nil }
        undoHistory.append(currentState)
        return next
    }

    public mutating func clear() {
        undoHistory.removeAll()
        redoHistory.removeAll()
    }
}

// MARK: - Seed Data & Trash Retention Rules

public enum NotefoldSeedData {
    public static func sampleWorkspace() -> (folders: [Folder], documents: [NotefoldDocument], pages: [UUID: [Page]], stickies: [UUID: [StickyNoteItem]], tapes: [UUID: [TapeStripItem]]) {
        let neuro = Folder(id: seedUUID(101), name: "Neurobiology", hue: .indigo, icon: .brain, sortIndex: 0)
        let neuroSub = Folder(id: seedUUID(102), parentID: neuro.id, name: "Lecture Notes", hue: .indigo, icon: .book, sortIndex: 0)
        let neuroLab = Folder(id: seedUUID(103), parentID: neuroSub.id, name: "Synapse Labs", hue: .indigo, icon: .flask, sortIndex: 0)
        let robotics = Folder(id: seedUUID(104), name: "Robotics Lab", hue: .teal, icon: .cpu, sortIndex: 1)
        let examPrep = Folder(id: seedUUID(105), name: "Exam Prep", hue: .amber, icon: .graduationcap, sortIndex: 2)
        let planner = Folder(id: seedUUID(106), name: "2026 Planner", hue: .coral, icon: .calendar, sortIndex: 3)
        let math = Folder(id: seedUUID(107), name: "STEM & Math", hue: .violet, icon: .function, sortIndex: 4)
        let archive = Folder(id: seedUUID(108), name: "Past Semesters", hue: .slate, icon: .briefcase, sortIndex: 5)

        let now = Date()
        let neuroDoc = NotefoldDocument(
            id: seedUUID(201),
            folderID: neuro.id,
            type: .notebook,
            title: "Lecture 12: Synaptic Plasticity",
            subtitle: "BIOL 302 • 6 pages",
            isFavorite: true,
            tags: ["neuro", "exam", "ltp"],
            pageCount: 6,
            defaultTemplate: .dotted,
            coverHue: .indigo,
            syncState: .synced,
            hasAudioRecording: true,
            hasDueFlashcards: true,
            modifiedAt: now.addingTimeInterval(-120)
        )
        let pdfDoc = NotefoldDocument(
            id: seedUUID(202),
            folderID: math.id,
            type: .pdf,
            title: "Quantum Mechanics Ch. 4",
            subtitle: "128 pages • Annotated",
            isFavorite: true,
            tags: ["quantum", "physics", "pdf"],
            pageCount: 4,
            defaultTemplate: .blank,
            coverHue: .teal,
            syncState: .synced,
            hasAudioRecording: true,
            hasDueFlashcards: true,
            modifiedAt: now.addingTimeInterval(-3600)
        )
        let boardDoc = NotefoldDocument(
            id: seedUUID(203),
            folderID: robotics.id,
            type: .whiteboard,
            title: "PID Control Architecture",
            subtitle: "Infinite Board • 18 objects",
            isFavorite: false,
            isShared: true,
            tags: ["robotics", "control", "diagram"],
            pageCount: 1,
            defaultTemplate: .grid,
            paperSize: .whiteboard,
            coverHue: .teal,
            syncState: .synced,
            modifiedAt: now.addingTimeInterval(-7200)
        )
        let typedDoc = NotefoldDocument(
            id: seedUUID(204),
            folderID: robotics.id,
            type: .typedDoc,
            title: "Spherical Kinematics Lab Report",
            subtitle: "4 min read • LaTeX & Calc",
            isFavorite: true,
            tags: ["kinematics", "lab", "latex"],
            pageCount: 1,
            defaultTemplate: .labNote,
            coverHue: .violet,
            syncState: .synced,
            modifiedAt: now.addingTimeInterval(-10800)
        )
        let quickNote = NotefoldDocument(
            id: seedUUID(205),
            folderID: nil,
            type: .quickNote,
            title: "Quick Derivation — Euler Angle",
            subtitle: "QuickNote • Unfiled",
            tags: ["quick"],
            pageCount: 1,
            defaultTemplate: .dotted,
            coverHue: .amber,
            syncState: .localOnly,
            modifiedAt: now.addingTimeInterval(-1800)
        )
        let examDoc = NotefoldDocument(
            id: seedUUID(206),
            folderID: examPrep.id,
            type: .notebook,
            title: "Midterm High-Yield Review",
            subtitle: "Cornell Notes • 4 pages",
            isFavorite: false,
            tags: ["midterm", "review"],
            pageCount: 4,
            defaultTemplate: .cornell,
            coverHue: .amber,
            syncState: .synced,
            hasDueFlashcards: true,
            modifiedAt: now.addingTimeInterval(-28800)
        )
        let plannerDoc = NotefoldDocument(
            id: seedUUID(207),
            folderID: planner.id,
            type: .notebook,
            title: "Q1 2027 Weekly Planner",
            subtitle: "Hyperlinked • 12 pages",
            tags: ["planner", "weekly"],
            pageCount: 4,
            defaultTemplate: .planner,
            coverHue: .coral,
            syncState: .synced,
            modifiedAt: now.addingTimeInterval(-86400)
        )
        let archivedDoc = NotefoldDocument(
            id: seedUUID(208),
            folderID: archive.id,
            type: .notebook,
            title: "PHYS 101 Final Archive",
            subtitle: "Archived • Read-friendly",
            isArchived: true,
            tags: ["archive", "physics"],
            pageCount: 2,
            defaultTemplate: .engineeringGraph,
            coverHue: .slate,
            syncState: .synced,
            modifiedAt: now.addingTimeInterval(-86400 * 14)
        )
        let vaultDoc = NotefoldDocument(
            id: seedUUID(209),
            folderID: nil,
            type: .typedDoc,
            title: "Private Research Hypotheses",
            subtitle: "E2EE Vault • Excluded from Search & AI",
            isLockedVault: true,
            cloudAIExcluded: true,
            tags: ["private"],
            pageCount: 1,
            defaultTemplate: .ruled,
            coverHue: .indigo,
            syncState: .localOnly,
            modifiedAt: now.addingTimeInterval(-42000)
        )

        var pages: [UUID: [Page]] = [:]
        pages[neuroDoc.id] = [
            Page(id: seedUUID(301), documentID: neuroDoc.id, order: 0, template: .dotted, sectionTitle: "NMDA Receptors", isBookmarked: true,
                 plainTextExtract: "Long-term potentiation (LTP) requires postsynaptic depolarization to expel the Mg2+ block from NMDA glutamate receptors, allowing Ca2+ influx."),
            Page(id: seedUUID(302), documentID: neuroDoc.id, order: 1, template: .dotted, sectionTitle: "CaMKII Cascade",
                 plainTextExtract: "Ca2+ binds calmodulin, activating CaMKII which phosphorylates AMPA receptors and drives vesicle insertion into the postsynaptic density."),
            Page(id: seedUUID(303), documentID: neuroDoc.id, order: 2, template: .cornell, sectionTitle: "Hebbian Rule",
                 plainTextExtract: "Neurons that fire together, wire together. Spike-timing-dependent plasticity (STDP) depends on millisecond ordering between pre- and postsynaptic action potentials."),
            Page(id: seedUUID(304), documentID: neuroDoc.id, order: 3, template: .dotted, sectionTitle: "Late-Phase LTP",
                 plainTextExtract: "Late-phase LTP (L-LTP) requires CREB transcription and de novo protein synthesis lasting hours to days."),
        ]
        pages[pdfDoc.id] = (0..<4).map { i in
            Page(id: seedUUID(400 + i), documentID: pdfDoc.id, order: i, template: .blank, sectionTitle: "Section 4.\(i + 1)",
                 isBookmarked: i == 0 || i == 1,
                 plainTextExtract: i == 0
                 ? "Time-independent Schrodinger equation H psi = E psi. Eigenstates of a Hermitian operator form a complete orthonormal basis."
                 : "Quantum harmonic oscillator energy levels E_n = (n + 1/2) hbar omega with zero-point energy E_0 = (1/2) hbar omega.")
        }
        pages[boardDoc.id] = [
            Page(id: seedUUID(501), documentID: boardDoc.id, order: 0, size: .whiteboardTile, template: .grid,
                 plainTextExtract: "PID controller: u(t) = Kp e(t) + Ki integral e(tau) dtau + Kd de/dt. Anti-windup clamping prevents actuator saturation.")
        ]
        pages[typedDoc.id] = [
            Page(id: seedUUID(502), documentID: typedDoc.id, order: 0, template: .labNote,
                 plainTextExtract: "Spherical kinematics laboratory report with inertia tensor calculation I = (2/5) m r^2 and unit-aware torque verification.")
        ]
        pages[quickNote.id] = [
            Page(id: seedUUID(503), documentID: quickNote.id, order: 0, template: .dotted,
                 plainTextExtract: "Euler angle gimbal lock occurs when pitch equals +/- 90 degrees; prefer unit quaternions q = w + xi + yj + zk.")
        ]
        pages[examDoc.id] = [
            Page(id: seedUUID(504), documentID: examDoc.id, order: 0, template: .cornell,
                 plainTextExtract: "High-yield definitions: NMDA Mg2+ block, AMPA trafficking, early vs late LTP protein synthesis requirement.")
        ]
        pages[plannerDoc.id] = [
            Page(id: seedUUID(505), documentID: plannerDoc.id, order: 0, template: .planner,
                 plainTextExtract: "Week 1 priorities: complete BIOL 302 flashcard deck, verify PID step response, submit kinematics lab.")
        ]
        pages[archivedDoc.id] = [
            Page(id: seedUUID(506), documentID: archivedDoc.id, order: 0, template: .engineeringGraph,
                 plainTextExtract: "PHYS 101 archived kinematics and conservation of momentum summary.")
        ]
        pages[vaultDoc.id] = [
            Page(id: seedUUID(507), documentID: vaultDoc.id, order: 0, template: .ruled,
                 plainTextExtract: "SECRET_VAULT_CANARY_TOKEN_9F82 never index or send to AI or Spotlight.")
        ]

        let stickies: [UUID: [StickyNoteItem]] = [
            neuroDoc.id: [
                StickyNoteItem(
                    title: "Exam Hint",
                    body: "Distinguish early LTP (no protein synthesis) vs. late LTP (requires CREB + new proteins).",
                    frame: NFRect(x: 420, y: 120, width: 220, height: 150),
                    colorHex: "#FEF08A",
                    isStarred: true
                )
            ]
        ]

        let tapes: [UUID: [TapeStripItem]] = [
            neuroDoc.id: [
                TapeStripItem(
                    label: "TAP TO REVEAL ANSWER",
                    frame: NFRect(x: 72, y: 310, width: 280, height: 42),
                    angleDegrees: -1.5,
                    patternHex: "#7DD3FC"
                )
            ],
            pdfDoc.id: [
                TapeStripItem(
                    label: "TAP TO REVEAL • E_n FORMULA",
                    frame: NFRect(x: 110, y: 380, width: 320, height: 46),
                    angleDegrees: 0,
                    patternHex: "#C4B5FD"
                )
            ],
        ]

        return ([neuro, neuroSub, neuroLab, robotics, examPrep, planner, math, archive],
                [neuroDoc, pdfDoc, boardDoc, typedDoc, quickNote, examDoc, plannerDoc, archivedDoc, vaultDoc],
                pages, stickies, tapes)
    }

    public static func sampleConflicts(for documents: [NotefoldDocument]) -> [ConflictBranchRecord] {
        guard let target = documents.first(where: { !$0.isLockedVault && $0.type == .notebook }) else { return [] }
        return [
            ConflictBranchRecord(
                id: seedUUID(901),
                documentID: target.id,
                documentTitle: target.title,
                pageIndex: 0,
                localDeviceName: "This iPad",
                remoteDeviceName: "iCloud — MacBook Pro",
                localTimestamp: Date().addingTimeInterval(-300),
                remoteTimestamp: Date().addingTimeInterval(-240),
                localPreview: "Added Ca2+/calmodulin cascade diagram and highlighted Mg2+ block removal.",
                remotePreview: "Edited Mg2+ block summary note and inserted equation reference (p. 4).",
                reason: "Concurrent offline edits overlapped on the same callout block."
            )
        ]
    }

    public static func seedUUID(_ suffix: Int) -> UUID {
        let hex = String(format: "%012x", max(0, suffix))
        return UUID(uuidString: "00000000-0000-4000-8000-\(hex)") ?? UUID()
    }
}
