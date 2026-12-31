import NotefoldCore
import SwiftUI

// MARK: - Screens 02 & 03: Library & Nested Folders (Unified Navigation Contract)

public struct LibraryWorkspaceView: View {
    @Bindable var state: NotefoldAppState
    @Environment(\.colorScheme) private var colorScheme
    @State private var newFolderParentID: UUID? = nil
    @State private var showNewFolderAlert = false
    @State private var newFolderName = ""
    @State private var renameFolderTargetID: UUID? = nil
    @State private var showRenameFolderAlert = false
    @State private var renameFolderName = ""

    public init(state: NotefoldAppState) {
        self.state = state
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NFSpacing.section) {
                headerBar
                if state.selectedSmartCollection == .conflicts {
                    conflictBanner
                }
                if state.sidebarItem == .lockedVault && !state.isVaultUnlocked {
                    VaultLockedGateView(state: state)
                        .padding(.top, 24)
                } else {
                    if state.selectedSmartCollection == nil && state.sidebarItem == .allNotes && state.selectedFolderID == nil {
                        foldersSection
                    }
                    recentDocumentsSection
                }
            }
            .padding(24)
        }
        .background(NFColorToken.surfaceCanvas)
        .alert("New Folder", isPresented: $showNewFolderAlert) {
            TextField("Folder name", text: $newFolderName)
            Button("Create") {
                let clean = newFolderName.trimmingCharacters(in: .whitespaces)
                if !clean.isEmpty {
                    state.folders.append(Folder(parentID: newFolderParentID, name: clean, hue: FolderHue.allCases.randomElement() ?? .indigo, icon: .folder))
                    state.saveWorkspaceMetaAsync()
                }
                newFolderName = ""
            }
            Button("Cancel", role: .cancel) { newFolderName = "" }
        }
        .alert("Rename Folder", isPresented: $showRenameFolderAlert) {
            TextField("Folder name", text: $renameFolderName)
            Button("Save") {
                if let fid = renameFolderTargetID {
                    state.renameFolder(fid, to: renameFolderName)
                }
                renameFolderTargetID = nil
                renameFolderName = ""
            }
            Button("Cancel", role: .cancel) {
                renameFolderTargetID = nil
                renameFolderName = ""
            }
        }
    }

    private var headerBar: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(headerTitle)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(NFColorToken.textPrimary)
                    Text("\(state.filteredDocuments.count) \(state.filteredDocuments.count == 1 ? "item" : "items") • Local-first workspace")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(NFColorToken.textSecondary)
                }
                Spacer()

                // Contextual offline / sync indicator (only shown on real state)
                if state.isOfflineSimulated {
                    Label("Offline", systemImage: "wifi.slash")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NFColorToken.statusWarning)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(NFColorToken.statusWarning.opacity(0.14), in: Capsule())
                }

                // Multi-select toggle
                Button {
                    state.isMultiSelectMode.toggle()
                    if !state.isMultiSelectMode { state.selectedDocIDsForBulk.removeAll() }
                } label: {
                    Text(state.isMultiSelectMode ? "Done" : "Select")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NFColorToken.brandRoyalAzure)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 40)
                }

                // Primary + New CTA (WCAG >= 5.17:1 Light / 5.61:1 Dark)
                Button {
                    state.showNewDocSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                        Text("New")
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(NFColorToken.brandRoyalAzureFill, in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(colorScheme == .dark ? NFColorToken.borderInteractive.opacity(0.6) : .clear, lineWidth: 1)
                    )
                }
                .accessibilityLabel("Create new document")
            }

            // Utility row: Pill Search + Sort + Grid/List
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(NFColorToken.textSecondary)
                    TextField("Search handwriting, PDFs, text...", text: $state.librarySearchQuery)
                        .font(.system(size: 14))
                        .foregroundStyle(NFColorToken.textPrimary)
                    Button {
                        state.primaryDestination = .search
                    } label: {
                        Image(systemName: "mic")
                            .foregroundStyle(NFColorToken.accentCyanText)
                            .frame(width: 30, height: 30)
                    }
                    .accessibilityLabel("Voice search")
                    Button {
                        state.primaryDestination = .search
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .foregroundStyle(NFColorToken.textSecondary)
                            .frame(width: 30, height: 30)
                    }
                    .accessibilityLabel("Search filters")
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(NFColorToken.surfaceElevated, in: Capsule())
                .nfInteractiveFieldBorder(cornerRadius: 22)

                Menu {
                    ForEach(LibrarySortOrder.allCases) { order in
                        Button {
                            state.sortOrder = order
                        } label: {
                            Label(order.rawValue, systemImage: state.sortOrder == order ? "checkmark" : "")
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(state.sortOrder.rawValue)
                        Image(systemName: "arrow.down")
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(NFColorToken.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(NFColorToken.surfaceElevated, in: Capsule())
                    .nfInteractiveFieldBorder(cornerRadius: 22)
                }

                Picker("Layout", selection: $state.isGridView) {
                    Image(systemName: "square.grid.2x2").tag(true)
                    Image(systemName: "list.bullet").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 96)
            }

            if state.isMultiSelectMode && !state.selectedDocIDsForBulk.isEmpty {
                HStack(spacing: 12) {
                    Text("\(state.selectedDocIDsForBulk.count) selected")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NFColorToken.textPrimary)
                    Spacer()
                    Button("Archive") {
                        for id in state.selectedDocIDsForBulk { state.toggleArchive(id) }
                        state.selectedDocIDsForBulk.removeAll()
                    }
                    Button("Export") { state.showExportSheet = true }
                    Button("Trash", role: .destructive) {
                        for id in state.selectedDocIDsForBulk { state.moveToTrash(id) }
                        state.selectedDocIDsForBulk.removeAll()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(NFColorToken.calloutSurface, in: RoundedRectangle(cornerRadius: NFRadius.chip))
            }
        }
    }

    private var headerTitle: String {
        if let smart = state.selectedSmartCollection { return smart.title }
        if let fid = state.selectedFolderID, let f = state.folders.first(where: { $0.id == fid }) { return f.name }
        return state.sidebarItem.title
    }

    private var conflictBanner: some View {
        let openConflicts = state.conflicts.filter { !$0.resolved }
        return Group {
            if !openConflicts.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(NFColorToken.statusWarning)
                    Text("\(openConflicts.count) sync conflict branch preserved safely — review before merging.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(NFColorToken.textPrimary)
                    Spacer()
                    Button("Compare & Resolve") { state.showConflictSheet = true }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NFColorToken.brandRoyalAzure)
                }
                .padding(14)
                .background(NFColorToken.statusWarning.opacity(0.12), in: RoundedRectangle(cornerRadius: NFRadius.card))
                .overlay(RoundedRectangle(cornerRadius: NFRadius.card).strokeBorder(NFColorToken.statusWarning.opacity(0.45), lineWidth: 1))
            }
        }
    }

    private var foldersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Folders")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(NFColorToken.textPrimary)
                Spacer()
                Button("+ New Folder") {
                    newFolderParentID = nil
                    showNewFolderAlert = true
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(NFColorToken.brandRoyalAzure)
            }

            let topFolders = state.folders.filter { $0.parentID == nil }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 185, maximum: 260), spacing: NFSpacing.gutter)], spacing: NFSpacing.gutter) {
                ForEach(topFolders) { folder in
                    FolderCardView(
                        folder: folder,
                        itemCount: state.documents.filter { $0.folderID == folder.id && $0.deletedAt == nil }.count,
                        onOpen: {
                            state.selectedSmartCollection = nil
                            state.selectedFolderID = folder.id
                        },
                        onNewSubfolder: {
                            newFolderParentID = folder.id
                            newFolderName = ""
                            showNewFolderAlert = true
                        },
                        onRename: {
                            renameFolderTargetID = folder.id
                            renameFolderName = folder.name
                            showRenameFolderAlert = true
                        },
                        onDelete: {
                            state.deleteFolder(folder.id)
                        }
                    )
                }
            }
        }
    }

    private var recentDocumentsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(state.selectedSmartCollection == .trash ? "Recently Deleted (30-Day Retention)" : "Recent Documents")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(NFColorToken.textPrimary)
                Spacer()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(DocumentFilterTab.allCases) { tab in
                            let selected = state.documentFilterTab == tab
                            Button(tab.rawValue) {
                                state.documentFilterTab = tab
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(selected ? .white : NFColorToken.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(selected ? NFColorToken.brandRoyalAzureFill : NFColorToken.surfaceElevated, in: Capsule())
                            .overlay(Capsule().strokeBorder(selected ? .clear : NFColorToken.borderInteractive.opacity(0.45), lineWidth: 0.8))
                        }
                    }
                }
            }

            let docs = state.filteredDocuments
            if docs.isEmpty {
                NFEmptyStateView(
                    systemImage: "doc.badge.plus",
                    title: "Nothing here yet",
                    subtitle: "Create a Notebook, QuickNote, Whiteboard, Typed Doc, or import a PDF.",
                    actionTitle: "+ New Document"
                ) {
                    state.showNewDocSheet = true
                }
                .frame(minHeight: 240)
            } else if state.isGridView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200, maximum: 260), spacing: NFSpacing.gutter)], spacing: NFSpacing.gutter) {
                    ForEach(docs) { doc in
                        DocumentThumbnailCard(doc: doc, state: state)
                    }
                }
            } else {
                VStack(spacing: 8) {
                    ForEach(docs) { doc in
                        DocumentListRowView(doc: doc, state: state)
                    }
                }
            }
        }
    }
}

struct FolderCardView: View {
    let folder: Folder
    let itemCount: Int
    let onOpen: () -> Void
    let onNewSubfolder: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let fill = NFColorToken.folderFill(folder.hue)
        let fg = NFColorToken.folderText(folder.hue)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: folder.icon.rawValue)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(fg)
                    .frame(width: 34, height: 34)
                    .background(fg.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Spacer()
                Menu {
                    Button("Open Folder", systemImage: "folder", action: onOpen)
                    Button("New Subfolder", systemImage: "folder.badge.plus", action: onNewSubfolder)
                    Button("Rename Folder", systemImage: "pencil", action: onRename)
                    Divider()
                    Button("Remove Folder", systemImage: "trash", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(fg.opacity(0.85))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Folder options for \(folder.name)")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.name)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(fg)
                    .lineLimit(1)
                Text("\(itemCount) \(itemCount == 1 ? "item" : "items") • Updated today")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(fg.opacity(0.86))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill, in: RoundedRectangle(cornerRadius: NFRadius.card, style: .continuous))
        .shadow(color: colorScheme == .dark ? fill.opacity(0.32) : .black.opacity(0.08), radius: colorScheme == .dark ? 12 : 6, x: 0, y: 4)
        .contentShape(RoundedRectangle(cornerRadius: NFRadius.card, style: .continuous))
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Folder \(folder.name), \(itemCount) \(itemCount == 1 ? "item" : "items")")
        .accessibilityAddTraits(.isButton)
    }
}

struct DocumentThumbnailCard: View {
    let doc: NotefoldDocument
    @Bindable var state: NotefoldAppState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDarkThumb = (colorScheme == .dark && state.smartPaperInversionDefault && !doc.disableDarkPaperInversion)
        let selected = state.selectedDocIDsForBulk.contains(doc.id)

        Button {
            if state.isMultiSelectMode {
                if selected { state.selectedDocIDsForBulk.remove(doc.id) }
                else { state.selectedDocIDsForBulk.insert(doc.id) }
            } else {
                state.openDocument(doc.id)
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .topLeading) {
                    PaperTemplateCanvas(template: doc.defaultTemplate, isDarkInverted: isDarkThumb, showLabels: false)
                        .frame(height: 152)
                        .overlay(alignment: .center) {
                            VStack(spacing: 4) {
                                Image(systemName: doc.type.systemImage)
                                    .font(.system(size: 26, weight: .light))
                                    .foregroundStyle(isDarkThumb ? NFColorToken.inkInvertedBlue : NFColorToken.brandIndigo.opacity(0.65))
                                if doc.isLockedVault {
                                    Label("E2EE", systemImage: "lock.fill")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(NFColorToken.statusSuccess)
                                }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: NFRadius.thumb, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: NFRadius.thumb, style: .continuous)
                                .strokeBorder(selected ? NFColorToken.brandRoyalAzure : NFColorToken.borderSubtle, lineWidth: selected ? 2.5 : 0.8)
                        )

                    HStack {
                        if doc.type == .pdf {
                            Text("PDF")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(NFColorToken.inkOnLightPastel)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(NFColorToken.folderFill(.coral), in: Capsule())
                        } else if doc.type == .quickNote {
                            Text("QUICK")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(NFColorToken.inkOnLightPastel)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(NFColorToken.folderFill(.amber), in: Capsule())
                        }
                        Spacer()
                        Image(systemName: doc.syncState == .synced ? "icloud.fill" : (doc.syncState == .conflict ? "exclamationmark.icloud.fill" : "internaldrive"))
                            .font(.system(size: 11))
                            .foregroundStyle(doc.syncState == .conflict ? NFColorToken.statusWarning : NFColorToken.textSecondary)
                            .padding(5)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .padding(8)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text(doc.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(NFColorToken.textPrimary)
                            .lineLimit(1)
                        Spacer()
                        if doc.isFavorite {
                            Image(systemName: "star.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(NFColorToken.folderFill(.amber))
                        }
                    }
                    Text(doc.subtitle.isEmpty ? "\(doc.pageCount) pages • \(doc.type.label)" : doc.subtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(NFColorToken.textSecondary)
                        .lineLimit(1)
                }
            }
            .padding(NFSpacing.cardPad)
            .background(NFColorToken.surfaceElevated, in: RoundedRectangle(cornerRadius: NFRadius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: NFRadius.card, style: .continuous).strokeBorder(NFColorToken.borderSubtle, lineWidth: 0.7))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(doc.isFavorite ? "Unfavorite" : "Favorite", systemImage: "star") { state.toggleFavorite(doc.id) }
            if doc.type == .quickNote {
                Button("Merge into Notebook...", systemImage: "arrow.triangle.merge") {
                    state.activeDocumentID = doc.id
                    state.showQuickNoteMergeSheet = true
                }
            }
            Button(doc.isArchived ? "Unarchive" : "Archive", systemImage: "archivebox") { state.toggleArchive(doc.id) }
            Button("Export...", systemImage: "square.and.arrow.up") {
                state.openDocument(doc.id)
                state.showExportSheet = true
            }
            Divider()
            if doc.deletedAt != nil {
                Button("Restore from Trash", systemImage: "arrow.uturn.backward") { state.restoreFromTrash(doc.id) }
                Button("Delete Permanently", systemImage: "trash.slash", role: .destructive) { state.deletePermanently(doc.id) }
            } else {
                Button("Move to Trash", systemImage: "trash", role: .destructive) { state.moveToTrash(doc.id) }
            }
        }
    }
}

struct DocumentListRowView: View {
    let doc: NotefoldDocument
    @Bindable var state: NotefoldAppState

    var body: some View {
        Button {
            state.openDocument(doc.id)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: doc.type.systemImage)
                    .font(.system(size: 18))
                    .foregroundStyle(NFColorToken.brandRoyalAzure)
                    .frame(width: 40, height: 40)
                    .background(NFColorToken.calloutSurface, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(doc.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(NFColorToken.textPrimary)
                    Text("\(doc.type.label) • \(doc.pageCount) pages • \(doc.tags.map { "#\($0)" }.joined(separator: " "))")
                        .font(.system(size: 12))
                        .foregroundStyle(NFColorToken.textSecondary)
                }
                Spacer()
                if doc.isFavorite {
                    Image(systemName: "star.fill").foregroundStyle(NFColorToken.folderFill(.amber))
                }
            }
            .padding(12)
            .background(NFColorToken.surfaceElevated, in: RoundedRectangle(cornerRadius: NFRadius.thumb))
            .overlay(RoundedRectangle(cornerRadius: NFRadius.thumb).strokeBorder(NFColorToken.borderSubtle, lineWidth: 0.7))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Unified Collapsible Sidebar (§4.1 & §4.2)

public struct UnifiedLibrarySidebarView: View {
    @Bindable var state: NotefoldAppState

    public init(state: NotefoldAppState) {
        self.state = state
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand header
            HStack(spacing: 10) {
                Image(systemName: "applepencil.and.scribble")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(NFColorToken.brandIndigo, in: RoundedRectangle(cornerRadius: 8))
                Text("Notefold")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(NFColorToken.brandIndigo)
                Spacer()
                Button {
                    state.isSidebarVisible = false
                } label: {
                    Image(systemName: "sidebar.left")
                        .foregroundStyle(NFColorToken.textSecondary)
                        .frame(width: 34, height: 34)
                }
                .accessibilityLabel("Collapse sidebar")
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 10)

            // Primary destinations strip (all 5 fit cleanly without clipping or mid-word wrap)
            HStack(spacing: 4) {
                ForEach(PrimaryDestination.allCases) { dest in
                    let active = state.primaryDestination == dest && state.activeDocumentID == nil
                    Button {
                        state.activeDocumentID = nil
                        state.primaryDestination = dest
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: dest.systemImage)
                                .font(.system(size: 14, weight: .medium))
                            Text(dest.shortTitle)
                                .font(.system(size: 9, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(active ? .white : NFColorToken.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(active ? NFColorToken.brandRoyalAzureFill : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(dest.title)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 8)

            Divider().overlay(NFColorToken.borderSubtle)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Unified Library Items
                    VStack(alignment: .leading, spacing: 2) {
                        sidebarSectionLabel("LIBRARY")
                        ForEach(LibrarySidebarItem.allCases) { item in
                            sidebarRow(
                                title: item.title,
                                icon: item.systemImage,
                                count: state.count(for: item),
                                isSelected: state.primaryDestination == .library && state.selectedSmartCollection == nil && state.selectedFolderID == nil && state.sidebarItem == item,
                                badgeColor: item == .lockedVault ? NFColorToken.statusSuccess : NFColorToken.textSecondary
                            ) {
                                state.activeDocumentID = nil
                                state.primaryDestination = .library
                                state.selectedSmartCollection = nil
                                state.selectedFolderID = nil
                                state.sidebarItem = item
                            }
                        }
                    }

                    // Smart Collections
                    VStack(alignment: .leading, spacing: 2) {
                        sidebarSectionLabel("SMART COLLECTIONS")
                        ForEach(SmartCollection.allCases) { smart in
                            sidebarRow(
                                title: smart.title,
                                icon: smart.systemImage,
                                count: state.count(for: smart),
                                isSelected: state.primaryDestination == .library && state.selectedSmartCollection == smart,
                                badgeColor: smart == .conflicts && state.count(for: smart) > 0 ? NFColorToken.statusWarning : NFColorToken.textSecondary
                            ) {
                                state.activeDocumentID = nil
                                state.primaryDestination = .library
                                state.selectedFolderID = nil
                                state.selectedSmartCollection = smart
                            }
                        }
                    }

                    // Nested Folders Tree (Supports 8+ nesting levels cleanly!)
                    VStack(alignment: .leading, spacing: 2) {
                        sidebarSectionLabel("FOLDERS")
                        FolderTreeBranch(state: state, parentID: nil, depth: 0)
                    }
                }
                .padding(10)
            }

            Divider().overlay(NFColorToken.borderSubtle)

            // Footer: Storage bar + Settings + Trash
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Local Storage")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NFColorToken.textSecondary)
                    Spacer()
                    Text(state.formattedLocalStorageUsage)
                        .font(.system(size: 11))
                        .foregroundStyle(NFColorToken.textSecondary)
                }
                ProgressView(value: state.localStorageProgressFraction)
                    .tint(NFColorToken.brandRoyalAzure)

                HStack {
                    Button {
                        state.showSettingsSheet = true
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(NFColorToken.textPrimary)
                            .frame(minHeight: 36)
                    }
                    Spacer()
                    Button {
                        state.activeDocumentID = nil
                        state.primaryDestination = .library
                        state.selectedSmartCollection = .trash
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(NFColorToken.textSecondary)
                            .frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("Trash")
                }
            }
            .padding(12)
        }
        .frame(width: 260)
        .background(.regularMaterial)
        .overlay(alignment: .trailing) {
            Rectangle().fill(NFColorToken.borderSubtle).frame(width: 0.5)
        }
    }

    private func sidebarSectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(NFColorToken.textSecondary)
            .padding(.horizontal, 10)
            .padding(.bottom, 2)
    }

    private func sidebarRow(title: String, icon: String, count: Int, isSelected: Bool, badgeColor: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isSelected ? NFColorToken.brandRoyalAzure : NFColorToken.textSecondary)
                    .frame(width: 20)
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? NFColorToken.textPrimary : NFColorToken.textPrimary.opacity(0.9))
                Spacer()
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(badgeColor)
                }
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .background(isSelected ? NFColorToken.brandRoyalAzure.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}

struct FolderTreeBranch: View {
    @Bindable var state: NotefoldAppState
    let parentID: UUID?
    let depth: Int

    var body: some View {
        let children = state.folders.filter { $0.parentID == parentID }.sorted { $0.sortIndex < $1.sortIndex }
        ForEach(children) { folder in
            VStack(alignment: .leading, spacing: 2) {
                Button {
                    state.activeDocumentID = nil
                    state.primaryDestination = .library
                    state.selectedSmartCollection = nil
                    state.selectedFolderID = folder.id
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(NFColorToken.folderFill(folder.hue))
                            .frame(width: 8, height: 8)
                        Image(systemName: folder.icon.rawValue)
                            .font(.system(size: 12))
                            .foregroundStyle(NFColorToken.textSecondary)
                        Text(folder.name)
                            .font(.system(size: 13, weight: state.selectedFolderID == folder.id ? .semibold : .regular))
                            .foregroundStyle(NFColorToken.textPrimary)
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.leading, CGFloat(10 + min(depth, 10) * 14))
                    .padding(.trailing, 8)
                    .frame(minHeight: 32)
                    .background(state.selectedFolderID == folder.id ? NFColorToken.brandRoyalAzure.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                FolderTreeBranch(state: state, parentID: folder.id, depth: depth + 1)
            }
        }
    }
}
