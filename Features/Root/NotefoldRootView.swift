import NotefoldCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Adaptive Root Shell (Breakpoints < 820pt / < 680pt, Multi-Tab Bar, Recovery Banner, Privacy Veil)

public struct NotefoldRootView: View {
    @Bindable var state: NotefoldAppState
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var systemScheme

    public init(state: NotefoldAppState) {
        self.state = state
    }

    public var body: some View {
        GeometryReader { geo in
            let isCompact = geo.size.width < 820
            let isNarrow = geo.size.width < 680

            ZStack {
                if !state.hasCompletedOnboarding {
                    OnboardingView(state: state)
                } else {
                    mainShell(isCompact: isCompact, isNarrow: isNarrow)
                }

                // Mandatory Toast Banner
                if let toast = state.toastMessage {
                    VStack {
                        Spacer()
                        Text(toast)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(NFColorToken.brandIndigo, in: Capsule())
                            .shadow(radius: 10)
                            .padding(.bottom, 28)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
                }

                // Mandatory Privacy Veil (UIScreen.isCaptured or App Switcher while Vault unlocked)
                if state.isPrivacyVeilActive && state.isVaultUnlocked {
                    ZStack {
                        Color.black.opacity(0.92).ignoresSafeArea()
                        VStack(spacing: 12) {
                            Image(systemName: "eye.slash.fill").font(.system(size: 44)).foregroundStyle(.white)
                            Text("Notefold Privacy Veil Active")
                                .font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                            Text("Vault contents are hidden during screen capture or app switching.")
                                .font(.system(size: 13)).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                }
            }
            .preferredColorScheme(preferredScheme)
            .onChange(of: geo.size.width) { _, w in
                if w < 820 && state.isSidebarVisible {
                    state.isSidebarVisible = false
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active && state.isVaultUnlocked {
                state.isPrivacyVeilActive = true
            } else if phase == .active {
                state.isPrivacyVeilActive = isAnyScreenCaptured()
                state.consumePendingAppIntent()
            }
        }
        #if canImport(UIKit)
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in
            state.isPrivacyVeilActive = isAnyScreenCaptured()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.userDidTakeScreenshotNotification)) { _ in
            if state.isVaultUnlocked {
                state.showToast("Screenshot detected while Vault is unlocked — protect sensitive notes.")
            }
        }
        #endif
        .sheet(isPresented: $state.showNewDocSheet) { NewDocumentSheetView(state: state) }
        .sheet(isPresented: $state.showCommandPalette) { CommandPaletteSheetView(state: state) }
        .sheet(isPresented: $state.showAIConsentSheet) { AIConsentSheetView(state: state) }
        .sheet(isPresented: $state.showExportSheet) { ExportSheetView(state: state) }
        .sheet(isPresented: $state.showHistorySheet) { VersionHistorySheetView(state: state) }
        .sheet(isPresented: $state.showConflictSheet) { ConflictDiffSheetView(state: state) }
        .sheet(isPresented: $state.showSettingsSheet) { SettingsView(state: state) }
        .sheet(isPresented: $state.showVaultSetupSheet) { RecoveryKey24SheetView(state: state) }
        .sheet(isPresented: $state.showQuickNoteMergeSheet) { QuickNoteMergeSheetView(state: state) }
        #if canImport(UIKit)
        .sheet(isPresented: $state.showShareSheet) {
            if let url = state.lastExportedURL {
                ShareSheetView(activityItems: [url])
            }
        }
        #endif
    }

    private func isAnyScreenCaptured() -> Bool {
        #if canImport(UIKit)
        return UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .contains { $0.screen.isCaptured }
        #else
        return false
        #endif
    }

    private var preferredScheme: ColorScheme? {
        switch state.appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    private func mainShell(isCompact: Bool, isNarrow: Bool) -> some View {
        HStack(spacing: 0) {
            if state.isSidebarVisible && !isCompact {
                UnifiedLibrarySidebarView(state: state)
            }

            VStack(spacing: 0) {
                // Mandatory non-blocking Crash-Recovery Banner
                if let cand = state.recoveryCandidates.first {
                    HStack(spacing: 12) {
                        Image(systemName: "lifepreserver.fill").foregroundStyle(NFColorToken.statusWarning)
                        Text("Recovered \(cand.uncommittedStrokeCount) uncommitted strokes in \(cand.documentTitle).")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(NFColorToken.textPrimary)
                        Spacer()
                        Button("Save as Copy") { state.dismissRecoveryCandidate(cand.id, saveAsCopy: true) }
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(NFColorToken.brandRoyalAzure)
                        Button("Dismiss") { state.dismissRecoveryCandidate(cand.id, saveAsCopy: false) }
                            .font(.system(size: 12))
                            .foregroundStyle(NFColorToken.textSecondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(NFColorToken.statusWarning.opacity(0.14))
                }

                // Safari-style Multi-Tab Document Bar
                if !state.openTabIDs.isEmpty {
                    multiTabBar
                }

                // Main Content Router
                Group {
                    if let doc = state.activeDocument {
                        switch doc.type {
                        case .notebook, .quickNote:
                            NotebookCanvasView(doc: doc, state: state)
                        case .pdf:
                            PDFReaderView(doc: doc, state: state)
                        case .whiteboard:
                            WhiteboardCanvasView(doc: doc, state: state)
                        case .typedDoc:
                            TypedDocEditorView(doc: doc, state: state)
                        }
                    } else {
                        switch state.primaryDestination {
                        case .home:
                            HomeDashboardView(state: state)
                        case .library:
                            LibraryWorkspaceView(state: state)
                        case .search:
                            UniversalSearchView(state: state)
                        case .study:
                            StudyHubView(state: state)
                        case .whiteboards:
                            WhiteboardsGalleryView(state: state)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if state.isAIDrawerOpen && !isNarrow && state.activeDocument?.type != .typedDoc {
                AIStudyAgentDrawerView(state: state)
            }
        }
        .sheet(isPresented: Binding(
            get: { state.isAIDrawerOpen && isNarrow },
            set: { if !$0 { state.isAIDrawerOpen = false } }
        )) {
            AIStudyAgentDrawerView(state: state)
        }
    }

    private var multiTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                Button { state.activeDocumentID = nil } label: {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(state.activeDocumentID == nil ? NFColorToken.brandRoyalAzure : NFColorToken.textSecondary)
                        .frame(width: 32, height: 28)
                }
                ForEach(state.openTabIDs, id: \.self) { id in
                    if let doc = state.documents.first(where: { $0.id == id }) {
                        let active = state.activeDocumentID == id
                        HStack(spacing: 6) {
                            Button {
                                state.openDocument(id)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: doc.type.systemImage).font(.system(size: 11))
                                    Text(doc.title).font(.system(size: 12, weight: active ? .semibold : .regular)).lineLimit(1)
                                }
                                .foregroundStyle(active ? NFColorToken.textPrimary : NFColorToken.textSecondary)
                            }
                            .buttonStyle(.plain)
                            Button { state.closeTab(id) } label: {
                                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(NFColorToken.textSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(active ? NFColorToken.surfaceElevated : NFColorToken.surfaceCanvas, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(active ? NFColorToken.brandRoyalAzure.opacity(0.4) : NFColorToken.borderSubtle, lineWidth: 0.8))
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
        }
        .background(NFColorToken.surfaceCanvas)
        .overlay(alignment: .bottom) { Rectangle().fill(NFColorToken.borderSubtle).frame(height: 0.5) }
    }
}

// MARK: - Home, Whiteboards Gallery & Supporting Action Sheets

struct HomeDashboardView: View {
    @Bindable var state: NotefoldAppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Welcome back")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(NFColorToken.textPrimary)
                        Text("Pick up where you left off or capture a thought instantly.")
                            .font(.system(size: 14))
                            .foregroundStyle(NFColorToken.textSecondary)
                    }
                    Spacer()
                    Button {
                        state.createInstantQuickNote()
                    } label: {
                        Label("Instant QuickNote", systemImage: "bolt.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(NFColorToken.inkOnLightPastel)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 44)
                            .background(NFColorToken.folderFill(.amber), in: Capsule())
                    }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 16)], spacing: 16) {
                    ForEach(state.filteredDocuments.prefix(6)) { doc in
                        DocumentThumbnailCard(doc: doc, state: state)
                    }
                }
            }
            .padding(24)
        }
        .background(NFColorToken.surfaceCanvas)
    }
}

struct WhiteboardsGalleryView: View {
    @Bindable var state: NotefoldAppState

    var body: some View {
        let boards = state.documents.filter { $0.type == .whiteboard && $0.deletedAt == nil }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Infinite Whiteboards")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(NFColorToken.textPrimary)
                    Spacer()
                    Button("+ New Whiteboard") {
                        state.createDocument(type: .whiteboard, title: "Board \(boards.count + 1)", template: .grid, hue: .teal)
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(NFColorToken.brandRoyalAzureFill, in: Capsule())
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 16)], spacing: 16) {
                    ForEach(boards) { doc in
                        DocumentThumbnailCard(doc: doc, state: state)
                    }
                }
            }
            .padding(24)
        }
        .background(NFColorToken.surfaceCanvas)
    }
}

struct NewDocumentSheetView: View {
    @Bindable var state: NotefoldAppState
    @State private var docType: DocumentType = .notebook
    @State private var title = ""
    @State private var template: PaperTemplate = .dotted
    @State private var paperSize: PaperSizePreset = .a4
    @State private var hue: FolderHue = .indigo

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Create New Document").font(.system(size: 22, weight: .bold))
            Picker("Type", selection: $docType) {
                ForEach(DocumentType.allCases) { t in Text(t.label).tag(t) }
            }
            .pickerStyle(.segmented)

            TextField("Document title", text: $title)
                .textFieldStyle(.roundedBorder)

            if docType == .notebook || docType == .quickNote {
                Picker("Paper Size", selection: $paperSize) {
                    ForEach([PaperSizePreset.a4, .a5, .usLetter, .legal, .b5]) { s in Text(s.rawValue).tag(s) }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(PaperTemplate.allCases) { tpl in
                            Button {
                                template = tpl
                            } label: {
                                VStack(spacing: 4) {
                                    PaperTemplateCanvas(template: tpl, isDarkInverted: false, showLabels: false)
                                        .frame(width: 74, height: 92)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(template == tpl ? NFColorToken.brandRoyalAzure : NFColorToken.borderInteractive.opacity(0.45), lineWidth: template == tpl ? 2 : 1))
                                    Text(tpl.rawValue).font(.system(size: 10)).foregroundStyle(NFColorToken.textPrimary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Button("Cancel") { state.showNewDocSheet = false }
                Button("Create") {
                    state.createDocument(type: docType, title: title, template: template, paperSize: paperSize, hue: hue)
                    state.showNewDocSheet = false
                }
                .buttonStyle(.borderedProminent)
                .tint(NFColorToken.brandRoyalAzureFill)
            }
        }
        .padding(24)
        .frame(minWidth: 540)
    }
}

struct CommandPaletteSheetView: View {
    @Bindable var state: NotefoldAppState
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Type a command or document name (Cmd+K)...", text: $query)
                .font(.system(size: 16))
                .textFieldStyle(.roundedBorder)
            List {
                Button("New QuickNote") { state.createInstantQuickNote(); state.showCommandPalette = false }
                Button("Open Settings") { state.showSettingsSheet = true; state.showCommandPalette = false }
                Button("Toggle AI Study Agent") { state.isAIDrawerOpen.toggle(); state.showCommandPalette = false }
                Button("Open Universal Search") { state.activeDocumentID = nil; state.primaryDestination = .search; state.showCommandPalette = false }
                ForEach(state.documents.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }.prefix(8)) { doc in
                    Button(doc.title) { state.openDocument(doc.id); state.showCommandPalette = false }
                }
            }
        }
        .padding(20)
        .frame(minWidth: 480, minHeight: 360)
    }
}

struct QuickNoteMergeSheetView: View {
    @Bindable var state: NotefoldAppState

    var body: some View {
        let notebooks = state.documents.filter { $0.type == .notebook && $0.deletedAt == nil }
        VStack(alignment: .leading, spacing: 14) {
            Text("Merge QuickNote into Notebook")
                .font(.system(size: 20, weight: .bold))
            Text("Non-destructive merge appends this QuickNote to the chosen notebook and archives the original.")
                .font(.system(size: 12)).foregroundStyle(NFColorToken.textSecondary)
            List(notebooks) { nb in
                Button(nb.title) {
                    if let qID = state.activeDocumentID {
                        state.mergeQuickNote(qID, into: nb.id)
                    }
                    state.showQuickNoteMergeSheet = false
                }
            }
            HStack { Spacer(); Button("Cancel") { state.showQuickNoteMergeSheet = false } }
        }
        .padding(20)
        .frame(minWidth: 420, minHeight: 320)
    }
}

#if canImport(UIKit)
struct ShareSheetView: UIViewControllerRepresentable {
    let activityItems: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
