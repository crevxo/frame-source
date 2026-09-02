import SwiftUI
import AppKit

final class FrameAppDelegate: NSObject, NSApplicationDelegate {
    var shouldTerminate: (() -> Bool)?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        shouldTerminate?() == false ? .terminateCancel : .terminateNow
    }
}

@main
struct FrameApp: App {
    @NSApplicationDelegateAdaptor(FrameAppDelegate.self) private var appDelegate
    @StateObject private var library = LibraryModel()
    @StateObject private var updater = UpdateChecker()

    var body: some Scene {
        WindowGroup("Frame") {
            ContentView()
                .environmentObject(library)
                .environmentObject(updater)
                .frame(minWidth: 980, minHeight: 600)
                .onAppear {
                    updater.canInstall = { library.confirmCanTerminate() }
                    appDelegate.shouldTerminate = {
                        updater.isInstalling || library.confirmCanTerminate()
                    }
                }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: true))
        .commands {
            // MARK: File menu
            CommandGroup(replacing: .newItem) {
                Button("Open Folder…") { library.pickFolder() }
                    .keyboardShortcut("o", modifiers: [.command])
                Button("Open Files…") { library.pickFiles() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
                Divider()
            }
            CommandGroup(after: .saveItem) {
                Button("Save Tags") { library.saveSelected() }
                    .keyboardShortcut("s", modifiers: [.command])
                    .disabled(library.isSaving || !library.hasUnsavedChanges)
                Button("Revert Selected") { library.revertSelected() }
                    .disabled(library.isSaving || library.selectedFiles.allSatisfy { !$0.isDirty })
                Divider()
                Button("Reveal in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting(library.selectedFiles.map(\.url))
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(library.selectedFiles.isEmpty)
            }

            // MARK: Edit menu
            CommandGroup(after: .pasteboard) {
                Divider()
                Button("Select All") {
                    library.selection = Set(library.files.map(\.id))
                }
                .keyboardShortcut("a", modifiers: [.command])
                .disabled(library.files.isEmpty)
                Button("Select None") {
                    library.selection = []
                }
                .keyboardShortcut("d", modifiers: [.command])
                .disabled(library.selection.isEmpty)
            }

            // MARK: Tags menu
            CommandMenu("Tags") {
                Button("Save Tags") { library.saveSelected() }
                    .keyboardShortcut("s", modifiers: [.command])
                    .disabled(library.isSaving || !library.hasUnsavedChanges)
                Button("Revert Selected") { library.revertSelected() }
                    .disabled(library.isSaving || library.selectedFiles.allSatisfy { !$0.isDirty })
                Divider()
                Button("Set Artwork…") {
                    library.pickArtwork(for: library.selection)
                }
                .disabled(library.isSaving || library.selection.isEmpty)
                Button("Remove Artwork") {
                    library.setArtwork(nil, for: library.selection)
                }
                .disabled(library.isSaving || library.selection.isEmpty)
                Divider()
                Button("Clear All Tags in Selection") {
                    library.apply({
                        $0 = TagSet()
                    }, to: library.selection)
                }
                .disabled(library.isSaving || library.selection.isEmpty)
            }
        }
    }
}
