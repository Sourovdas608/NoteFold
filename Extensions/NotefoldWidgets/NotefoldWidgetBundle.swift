import SwiftUI
import WidgetKit

// MARK: - Notefold WidgetKit Extension (Strictly Excludes Locked Vault Entries!)

struct NotefoldWidgetEntry: TimelineEntry {
    let date: Date
    let recentTitles: [String]
    let dueFlashcardCount: Int
}

struct NotefoldWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> NotefoldWidgetEntry {
        NotefoldWidgetEntry(date: Date(), recentTitles: ["Lecture 12: Synaptic Plasticity", "Quantum Ch. 4"], dueFlashcardCount: 5)
    }

    func getSnapshot(in context: Context, completion: @escaping (NotefoldWidgetEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NotefoldWidgetEntry>) -> Void) {
        // Locked Vault items are strictly excluded before writing to the shared App Group snapshot (§7.3).
        let defaults = UserDefaults(suiteName: "group.com.notefold.app")
        let titles = defaults?.stringArray(forKey: "nf.widget.recentNonVaultTitles") ?? []
        let due = defaults?.integer(forKey: "nf.widget.dueFlashcardCount") ?? 0
        let entry = NotefoldWidgetEntry(
            date: Date(),
            recentTitles: titles.isEmpty ? ["Open Notefold to start writing"] : Array(titles.prefix(3)),
            dueFlashcardCount: due
        )
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date()
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct NotefoldRecentNotesWidgetView: View {
    let entry: NotefoldWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Notefold", systemImage: "applepencil.and.scribble")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                Text("\(entry.dueFlashcardCount) due")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            ForEach(entry.recentTitles, id: \.self) { title in
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
            }
            Spacer()
            HStack {
                Label("QuickNote", systemImage: "bolt.fill")
                    .font(.system(size: 11, weight: .bold))
                Spacer()
                Text("Vault hidden")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(4)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct NotefoldRecentNotesWidget: Widget {
    let kind = "NotefoldRecentNotesWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: NotefoldWidgetProvider()) { entry in
            NotefoldRecentNotesWidgetView(entry: entry)
        }
        .configurationDisplayName("Notefold Notes & Review")
        .description("Quickly resume non-vault notes and check due flashcards.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct NotefoldWidgetBundle: WidgetBundle {
    var body: some Widget {
        NotefoldRecentNotesWidget()
    }
}
