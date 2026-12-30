import AppIntents
import Foundation

// MARK: - iPadOS App Intents / Siri Shortcuts (Vault-Fenced per §2.5 & §7.3)

struct CreateQuickNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Create QuickNote"
    static let description = IntentDescription("Opens an instant blank QuickNote in Notefold with no folder prompt.")
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Title")
    var noteTitle: String?

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(noteTitle ?? "QuickNote", forKey: "nf.intent.pendingQuickNote")
        return .result()
    }
}

struct SearchNotefoldIntent: AppIntent {
    static let title: LocalizedStringResource = "Search Notefold"
    static let description = IntentDescription("Searches non-vault notebooks, PDFs, and typed docs. Locked Vault documents are always excluded.")
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Query")
    var query: String

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(query, forKey: "nf.intent.pendingSearch")
        return .result()
    }
}

struct StartFocusTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Focus Timer"
    static let description = IntentDescription("Starts the Notefold Pomodoro Timekeeper.")
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Minutes", default: 25)
    var minutes: Int

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(max(1, min(minutes, 120)), forKey: "nf.intent.pendingTimerMinutes")
        return .result()
    }
}

struct ReviewDueCardsIntent: AppIntent {
    static let title: LocalizedStringResource = "Review Due Flashcards"
    static let description = IntentDescription("Opens the Study Hub to review due SM-2/FSRS flashcards.")
    static let openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(true, forKey: "nf.intent.pendingStudyReview")
        return .result()
    }
}

struct NotefoldShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CreateQuickNoteIntent(),
            phrases: ["Create a QuickNote in \(.applicationName)", "New quick note in \(.applicationName)"],
            shortTitle: "QuickNote",
            systemImageName: "bolt.fill"
        )
        AppShortcut(
            intent: StartFocusTimerIntent(),
            phrases: ["Start focus timer in \(.applicationName)"],
            shortTitle: "Focus Timer",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: ReviewDueCardsIntent(),
            phrases: ["Review flashcards in \(.applicationName)"],
            shortTitle: "Review Cards",
            systemImageName: "rectangle.on.rectangle.angled"
        )
    }
}
