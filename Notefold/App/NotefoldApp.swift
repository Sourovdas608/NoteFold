import SwiftUI

@main
struct NotefoldApp: App {
    @State private var appState = NotefoldAppState()

    var body: some Scene {
        WindowGroup {
            NotefoldRootView(state: appState)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New QuickNote") {
                    appState.createInstantQuickNote()
                }
                .keyboardShortcut("n", modifiers: [.command])

                Button("New Document…") {
                    appState.showNewDocSheet = true
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }
            CommandGroup(after: .sidebar) {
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
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    appState.showSettingsSheet = true
                }
                .keyboardShortcut(",", modifiers: [.command])
            }
        }
    }
}
