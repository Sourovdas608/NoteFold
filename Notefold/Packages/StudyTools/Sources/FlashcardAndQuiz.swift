import Foundation
import NotefoldCore
import TypedDocEngine

// MARK: - Flashcards (SM-2 / FSRS-Style Spaced Repetition Scheduler)

public enum ReviewRating: String, CaseIterable, Codable, Sendable, Identifiable {
    case again = "Again"
    case hard = "Hard"
    case good = "Good"
    case easy = "Easy"

    public var id: String { rawValue }
}

public struct Flashcard: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var deckID: UUID
    public var front: String
    public var back: String
    public var sourceDocumentID: UUID?
    public var sourceLabel: String
    public var sourcePage: Int
    public var repetitions: Int
    public var intervalDays: Double
    public var easeFactor: Double
    public var dueDate: Date
    public var lastReviewedAt: Date?

    public init(
        id: UUID = UUID(),
        deckID: UUID,
        front: String,
        back: String,
        sourceDocumentID: UUID? = nil,
        sourceLabel: String = "Lecture 12",
        sourcePage: Int = 1,
        repetitions: Int = 0,
        intervalDays: Double = 0,
        easeFactor: Double = 2.5,
        dueDate: Date = Date(),
        lastReviewedAt: Date? = nil
    ) {
        self.id = id
        self.deckID = deckID
        self.front = front
        self.back = back
        self.sourceDocumentID = sourceDocumentID
        self.sourceLabel = sourceLabel
        self.sourcePage = sourcePage
        self.repetitions = repetitions
        self.intervalDays = intervalDays
        self.easeFactor = easeFactor
        self.dueDate = dueDate
        self.lastReviewedAt = lastReviewedAt
    }

    public var isDue: Bool { dueDate <= Date() }
}

public struct FlashcardDeck: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var title: String
    public var hue: FolderHue
    public var cards: [Flashcard]

    public var dueCount: Int { cards.filter(\.isDue).count }

    public init(id: UUID = UUID(), title: String, hue: FolderHue = .indigo, cards: [Flashcard] = []) {
        self.id = id
        self.title = title
        self.hue = hue
        self.cards = cards
    }
}

public enum SpacedRepetitionScheduler {
    /// Applies SM-2 / FSRS-informed interval progression.
    public static func review(card: Flashcard, rating: ReviewRating, now: Date = Date()) -> Flashcard {
        var next = card
        next.lastReviewedAt = now

        switch rating {
        case .again:
            next.repetitions = 0
            next.intervalDays = 0.007 // ~10 minutes
            next.easeFactor = max(1.3, card.easeFactor - 0.2)
        case .hard:
            next.repetitions = max(1, card.repetitions)
            next.intervalDays = card.intervalDays < 1 ? 0.5 : card.intervalDays * 1.2
            next.easeFactor = max(1.3, card.easeFactor - 0.15)
        case .good:
            if card.repetitions == 0 {
                next.intervalDays = 1
            } else if card.repetitions == 1 {
                next.intervalDays = 6
            } else {
                next.intervalDays = (card.intervalDays * card.easeFactor).rounded()
            }
            next.repetitions = card.repetitions + 1
        case .easy:
            next.repetitions = card.repetitions + 1
            next.intervalDays = card.intervalDays < 1 ? 4 : (card.intervalDays * card.easeFactor * 1.3).rounded()
            next.easeFactor = min(3.2, card.easeFactor + 0.15)
        }
        next.dueDate = now.addingTimeInterval(next.intervalDays * 86_400)
        return next
    }

    public static func exportDeckJSON(_ deck: FlashcardDeck) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(deck)
    }

    public static func importDeckJSON(_ data: Data) throws -> FlashcardDeck {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(FlashcardDeck.self, from: data)
    }

    public static func sampleDecks() -> [FlashcardDeck] {
        let neuroID = UUID()
        let qmID = UUID()
        return [
            FlashcardDeck(
                id: neuroID,
                title: "BIOL 302 • Synaptic Plasticity",
                hue: .indigo,
                cards: [
                    Flashcard(deckID: neuroID, front: "What ion channel block must be expelled before Ca2+ enters NMDA receptors?", back: "Voltage-dependent Mg2+ block removed by postsynaptic depolarization.", sourceLabel: "Lecture 12", sourcePage: 1),
                    Flashcard(deckID: neuroID, front: "What distinguishes Late-Phase LTP from Early-Phase LTP?", back: "Late-Phase LTP requires CREB transcription and de novo protein synthesis.", sourceLabel: "Lecture 12", sourcePage: 4),
                    Flashcard(deckID: neuroID, front: "Which kinase phosphorylates AMPA receptors after Ca2+/calmodulin binding?", back: "CaMKII (Calcium/calmodulin-dependent protein kinase II).", sourceLabel: "Lecture 12", sourcePage: 2),
                ]
            ),
            FlashcardDeck(
                id: qmID,
                title: "Quantum Mechanics • Ch. 4",
                hue: .teal,
                cards: [
                    Flashcard(deckID: qmID, front: "State the energy eigenvalues of the 1D quantum harmonic oscillator.", back: "E_n = (n + 1/2) ħω for n = 0, 1, 2, …", sourceLabel: "Quantum Ch. 4", sourcePage: 2),
                    Flashcard(deckID: qmID, front: "What is the commutator [a, a†] of ladder operators?", back: "[a, a†] = 1", sourceLabel: "Quantum Ch. 4", sourcePage: 2),
                ]
            ),
        ]
    }
}

// MARK: - Quiz Engine with Deterministic Calculation Check

public struct QuizQuestion: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let prompt: String
    public let options: [String]
    public let correctIndex: Int
    public let sourceCitation: String
    public let sourcePage: Int
    public let verificationExpression: String?
    public let claimedNumericAnswer: Double?
    public var arithmeticVerified: Bool

    public init(
        id: UUID = UUID(),
        prompt: String,
        options: [String],
        correctIndex: Int,
        sourceCitation: String,
        sourcePage: Int,
        verificationExpression: String? = nil,
        claimedNumericAnswer: Double? = nil,
        arithmeticVerified: Bool = false
    ) {
        self.id = id
        self.prompt = prompt
        self.options = options
        self.correctIndex = correctIndex
        self.sourceCitation = sourceCitation
        self.sourcePage = sourcePage
        self.verificationExpression = verificationExpression
        self.claimedNumericAnswer = claimedNumericAnswer
        if let expr = verificationExpression, let claimed = claimedNumericAnswer {
            self.arithmeticVerified = UnitCalcEngine.verifyNumericAnswer(expression: expr, claimedValue: claimed)
        } else {
            self.arithmeticVerified = arithmeticVerified
        }
    }

    public static func sampleQuestions() -> [QuizQuestion] {
        [
            QuizQuestion(
                prompt: "A 2 kg robot arm link accelerates at 5 m/s^2. What net force is required?",
                options: ["5 N", "10 N", "12 N", "20 N"],
                correctIndex: 1,
                sourceCitation: "Spherical Kinematics Lab",
                sourcePage: 1,
                verificationExpression: "2 kg * 5 m / (1 s^2)",
                claimedNumericAnswer: 10
            ),
            QuizQuestion(
                prompt: "Convert a 120-minute lecture recording into hours for the study schedule.",
                options: ["1.5 hr", "2 hr", "2.5 hr", "3 hr"],
                correctIndex: 1,
                sourceCitation: "2026 Planner",
                sourcePage: 1,
                verificationExpression: "120 min -> hr",
                claimedNumericAnswer: 7200
            ),
            QuizQuestion(
                prompt: "Which receptor event directly triggers CaMKII activation during LTP?",
                options: ["GABA-A hyperpolarization", "NMDA Mg2+ unblock & Ca2+ influx", "Dopamine reuptake", "Myelin compaction"],
                correctIndex: 1,
                sourceCitation: "Lecture 12: Synaptic Plasticity",
                sourcePage: 1
            ),
        ]
    }
}
