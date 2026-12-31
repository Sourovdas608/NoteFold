import NotefoldCore
import StudyTools
import SwiftUI

// MARK: - Screen 10: Universal OCR Search & Confidence Review

public struct UniversalSearchView: View {
    @Bindable var state: NotefoldAppState
    @State private var query = ""
    @State private var reviewDraftText = ""
    @State private var selectedResult: SearchResultItem? = nil

    public init(state: NotefoldAppState) {
        self.state = state
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Universal Search & OCR Review")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(NFColorToken.textPrimary)
                    Text("Workspace-global FTS5 + vector index • Locked Vault strictly excluded")
                        .font(.system(size: 12))
                        .foregroundStyle(NFColorToken.textSecondary)
                }
                Spacer()
                Picker("OCR Language", selection: $state.preferredOCRLanguage) {
                    Text("English (en-US)").tag("en-US")
                    Text("বাংলা (bn-BD)").tag("bn-BD")
                }
                .pickerStyle(.menu)
            }

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(NFColorToken.textSecondary)
                TextField("Search typed notes, PDFs, OCR handwriting, transcripts...", text: $query)
                    .font(.system(size: 15))
                    .onChange(of: query) { _, newVal in state.performUniversalSearch(newVal) }
                if !query.isEmpty {
                    Button { query = ""; state.searchResults = [] } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(NFColorToken.textSecondary) }
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(NFColorToken.surfaceElevated, in: Capsule())
            .nfInteractiveFieldBorder(cornerRadius: 24)

            if state.searchResults.isEmpty {
                NFEmptyStateView(
                    systemImage: "doc.text.magnifyingglass",
                    title: query.isEmpty ? "Search across your workspace" : "No matching passages",
                    subtitle: query.isEmpty ? "Try searching \"NMDA\", \"Schrodinger\", \"PID\", or \"torque\"." : "Locked Vault documents are never indexed here."
                )
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(state.searchResults) { hit in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("\(hit.documentTitle) · Page \(hit.pageIndex + 1)")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(NFColorToken.brandRoyalAzure)
                                    Spacer()
                                    Text(hit.sourceType.rawValue.uppercased())
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(NFColorToken.textSecondary)
                                    if hit.isLowConfidence {
                                        Label("Low OCR confidence (\(Int((hit.confidence * 100).rounded()))%) — please verify", systemImage: "exclamationmark.triangle.fill")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(NFColorToken.statusWarning)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(NFColorToken.statusWarning.opacity(0.14), in: Capsule())
                                    }
                                }
                                Text(hit.snippet)
                                    .font(.system(size: 13))
                                    .foregroundStyle(NFColorToken.textPrimary)
                                HStack {
                                    Button("Open Page") { state.openDocument(hit.documentID, pageIndex: hit.pageIndex) }
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(NFColorToken.brandRoyalAzure)
                                    if hit.sourceType == .htrHandwriting || hit.sourceType == .ocrImage {
                                        Button("Review Converted Text") {
                                            selectedResult = hit
                                            reviewDraftText = hit.snippet
                                        }
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(NFColorToken.accentVioletText)
                                    }
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(NFColorToken.surfaceElevated, in: RoundedRectangle(cornerRadius: NFRadius.card))
                            .overlay(RoundedRectangle(cornerRadius: NFRadius.card).strokeBorder(NFColorToken.borderSubtle, lineWidth: 0.8))
                        }
                    }
                }
            }
        }
        .padding(24)
        .background(NFColorToken.surfaceCanvas)
        .sheet(item: $selectedResult) { item in
            VStack(alignment: .leading, spacing: 14) {
                Text("HTR / OCR Review (Original Ink Preserved)")
                    .font(.system(size: 18, weight: .bold))
                Text("Editing this recognized text creates a reviewed text copy — your handwritten strokes are NEVER overwritten.")
                    .font(.system(size: 12))
                    .foregroundStyle(NFColorToken.textSecondary)
                TextEditor(text: $reviewDraftText)
                    .frame(minHeight: 160)
                    .padding(8)
                    .background(NFColorToken.surfaceCanvas, in: RoundedRectangle(cornerRadius: 10))
                HStack {
                    Spacer()
                    Button("Cancel") { selectedResult = nil }
                    Button("Save Reviewed Copy") {
                        state.saveReviewedOCRCopy(for: item, text: reviewDraftText)
                        selectedResult = nil
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(NFColorToken.brandRoyalAzureFill)
                }
            }
            .padding(24)
            .frame(minWidth: 460)
        }
    }
}

// MARK: - Screen 11: Study Hub (Flashcards SM-2/FSRS, Quiz w/ Deterministic Calc Check, Timekeeper)

public struct StudyHubView: View {
    @Bindable var state: NotefoldAppState
    @State private var selectedTab = 0
    @State private var activeDeckIndex = 0
    @State private var activeCardIndex = 0
    @State private var showAnswer = false
    @State private var quizAnswers: [UUID: Int] = [:]

    public init(state: NotefoldAppState) {
        self.state = state
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Study Hub")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(NFColorToken.textPrimary)
                    Spacer()
                    Picker("Section", selection: $selectedTab) {
                        Text("Flashcards").tag(0)
                        Text("Practice Quiz").tag(1)
                        Text("Timekeeper").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 340)
                }

                if selectedTab == 0 {
                    flashcardSection
                } else if selectedTab == 1 {
                    quizSection
                } else {
                    timekeeperSection
                }
            }
            .padding(24)
        }
        .background(NFColorToken.surfaceCanvas)
    }

    private var flashcardSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) {
                ForEach(Array(state.decks.enumerated()), id: \.element.id) { idx, deck in
                    Button {
                        activeDeckIndex = idx; activeCardIndex = 0; showAnswer = false
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(deck.title).font(.system(size: 15, weight: .bold)).foregroundStyle(NFColorToken.folderText(deck.hue))
                            Text("\(deck.dueCount) due • \(deck.cards.count) cards").font(.system(size: 12)).foregroundStyle(NFColorToken.folderText(deck.hue).opacity(0.85))
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(NFColorToken.folderFill(deck.hue), in: RoundedRectangle(cornerRadius: NFRadius.card))
                    }
                    .buttonStyle(.plain)
                }
            }

            if activeDeckIndex < state.decks.count, !state.decks[activeDeckIndex].cards.isEmpty {
                let deck = state.decks[activeDeckIndex]
                let safeIdx = activeCardIndex % deck.cards.count
                let card = deck.cards[safeIdx]

                VStack(spacing: 18) {
                    HStack {
                        Text("Source: \(card.sourceLabel) · p. \(card.sourcePage)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(NFColorToken.brandRoyalAzure)
                        Spacer()
                        Text("Ease \(String(format: "%.2f", card.easeFactor)) • Interval \(String(format: "%.1fd", card.intervalDays))")
                            .font(.system(size: 11))
                            .foregroundStyle(NFColorToken.textSecondary)
                    }
                    Text(showAnswer ? card.back : card.front)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(NFColorToken.textPrimary)
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 32)
                        .frame(maxWidth: .infinity)

                    if showAnswer {
                        HStack(spacing: 12) {
                            ForEach(ReviewRating.allCases) { rating in
                                Button(rating.rawValue) {
                                    let updated = SpacedRepetitionScheduler.review(card: card, rating: rating)
                                    state.decks[activeDeckIndex].cards[safeIdx] = updated
                                    state.saveWorkspaceMetaAsync()
                                    state.syncWidgetSnapshot()
                                    showAnswer = false
                                    activeCardIndex = (safeIdx + 1) % deck.cards.count
                                    state.showToast("Scheduled (\(rating.rawValue)) → next review updated.")
                                }
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(ratingColor(rating), in: Capsule())
                            }
                        }
                    } else {
                        Button("Reveal Answer") { showAnswer = true }
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 36)
                            .frame(minHeight: 48)
                            .background(NFColorToken.brandRoyalAzureFill, in: Capsule())
                    }
                }
                .padding(24)
                .background(NFColorToken.surfaceElevated, in: RoundedRectangle(cornerRadius: NFRadius.modal))
                .overlay(RoundedRectangle(cornerRadius: NFRadius.modal).strokeBorder(NFColorToken.borderSubtle, lineWidth: 1))
            }
        }
    }

    private func ratingColor(_ r: ReviewRating) -> Color {
        switch r {
        case .again: return NFColorToken.statusDanger
        case .hard: return NFColorToken.statusWarning
        case .good: return NFColorToken.statusSuccess
        case .easy: return NFColorToken.brandRoyalAzureFill
        }
    }

    private var quizSection: some View {
        VStack(spacing: 14) {
            ForEach(state.quizQuestions) { q in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Source: \(q.sourceCitation) · p. \(q.sourcePage)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(NFColorToken.textSecondary)
                        Spacer()
                        if q.arithmeticVerified {
                            Label("Arithmetic Verified ✓", systemImage: "checkmark.seal.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(NFColorToken.statusSuccess)
                        }
                    }
                    Text(q.prompt).font(.system(size: 16, weight: .semibold)).foregroundStyle(NFColorToken.textPrimary)
                    ForEach(Array(q.options.enumerated()), id: \.offset) { idx, opt in
                        let picked = quizAnswers[q.id] == idx
                        let isCorrect = idx == q.correctIndex
                        Button {
                            quizAnswers[q.id] = idx
                        } label: {
                            HStack {
                                Image(systemName: picked ? (isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill") : "circle")
                                    .foregroundStyle(picked ? (isCorrect ? NFColorToken.statusSuccess : NFColorToken.statusDanger) : NFColorToken.borderInteractive)
                                Text(opt).foregroundStyle(NFColorToken.textPrimary)
                                Spacer()
                            }
                            .padding(10)
                            .background(NFColorToken.surfaceCanvas, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                .background(NFColorToken.surfaceElevated, in: RoundedRectangle(cornerRadius: NFRadius.card))
            }
        }
    }

    private var timekeeperSection: some View {
        VStack(spacing: 20) {
            Picker("Mode", selection: $state.timekeeper.mode) {
                ForEach(TimekeeperMode.allCases) { m in Text(m.rawValue).tag(m) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 320)

            Text(state.timekeeper.formattedDisplay)
                .font(.system(size: 64, weight: .bold, design: .monospaced))
                .foregroundStyle(NFColorToken.brandIndigo)

            HStack(spacing: 14) {
                Button(state.timekeeper.isRunning ? "Pause" : "Start") {
                    state.timekeeper.isRunning.toggle()
                }
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 36)
                .frame(minHeight: 48)
                .background(NFColorToken.brandRoyalAzureFill, in: Capsule())

                Button("Reset") { state.timekeeper.reset() }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(NFColorToken.textPrimary)
                    .padding(.horizontal, 24)
                    .frame(minHeight: 48)
                    .background(NFColorToken.surfaceElevated, in: Capsule())
                    .overlay(Capsule().strokeBorder(NFColorToken.borderInteractive, lineWidth: 1))
            }

            Toggle("Enable Optional Study Streaks (Off by default — non-manipulative)", isOn: $state.timekeeper.streaksEnabled)
                .font(.system(size: 13))
                .frame(maxWidth: 420)
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .background(NFColorToken.surfaceElevated, in: RoundedRectangle(cornerRadius: NFRadius.modal))
    }
}
