import SwiftUI

@main
struct NotefoldApp: App {
    @State private var appState = NotefoldAppState()

    var body: some Scene {
        WindowGroup {
            NotefoldRootView(state: appState)
        }
        .commands {
            // Use a dedicated CommandMenu on iPadOS so UIMenuBuilder never crashes
            // trying to anchor to absent system placements (e.g. .sidebar / .appSettings).
            CommandMenu("Notefold") {
                Button("New QuickNote") {
                    appState.createInstantQuickNote()
                }
                .keyboardShortcut("n", modifiers: [.command])

                Button("New Document…") {
                    appState.showNewDocSheet = true
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Divider()

                Button("Command Palette") {
                    appState.showCommandPalette = true
                }
                .keyboardShortcut("k", modifiers: [.command])

                Button("Universal Search") {
                    appState.activeDocumentID = nil
                    appState.primaryDestination = .search
                }
                .keyboardShortcut("f", modifiers: [.command])

                Button("Toggle Sidebar") {
                    appState.isSidebarVisible.toggle()
                }
                .keyboardShortcut("s", modifiers: [.command, .control])

                Button("Toggle AI Study Agent") {
                    appState.isAIDrawerOpen.toggle()
                }
                .keyboardShortcut("j", modifiers: [.command])

                Divider()

                Button("Settings…") {
                    appState.showSettingsSheet = true
                }
                // iPadOS 26.3 reserves Cmd+, for system Settings; avoid duplicate shortcut warning.
            }
        }
    }
}
