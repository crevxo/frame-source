import SwiftUI

struct ContentView: View {
    @EnvironmentObject var library: LibraryModel
    @EnvironmentObject var updater: UpdateChecker

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        } content: {
            FileListView()
                .navigationSplitViewColumnWidth(min: 280, ideal: 360)
        } detail: {
            EditorView()
                .navigationSplitViewColumnWidth(min: 380, ideal: 480)
                .disabled(library.isSaving)
        }
        .navigationTitle("Frame")
        .toolbar { Toolbar() }
        .safeAreaInset(edge: .top) { UpdateBanner(updater: updater) }
        .safeAreaInset(edge: .bottom) { StatusBar() }
        .task { updater.checkOnLaunch() }
    }
}

private struct Toolbar: ToolbarContent {
    @EnvironmentObject var library: LibraryModel
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { library.pickFolder() } label: {
                Label("Open Folder", systemImage: "folder")
            }
            Button { library.pickFiles() } label: {
                Label("Open Files", systemImage: "doc.badge.plus")
            }
            Spacer()
            Button { library.revertSelected() } label: {
                Label("Revert", systemImage: "arrow.uturn.backward")
            }
            .disabled(library.isSaving || library.selectedFiles.allSatisfy { !$0.isDirty })
            Button { library.saveSelected() } label: {
                Label("Save", systemImage: "tray.and.arrow.down")
            }
            .keyboardShortcut("s", modifiers: [.command])
            .disabled(library.isSaving || !library.hasUnsavedChanges)
        }
    }
}

private struct StatusBar: View {
    @EnvironmentObject var library: LibraryModel
    var body: some View {
        HStack(spacing: 8) {
            if library.isWorking {
                ProgressView().controlSize(.small)
            }
            Text(library.statusMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            if library.hasUnsavedChanges {
                Text("• unsaved changes")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Text("\(library.files.count) files")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }
}
