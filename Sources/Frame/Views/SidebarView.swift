import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var library: LibraryModel

    var body: some View {
        List {
            Section("Library") {
                if let folder = library.rootFolder {
                    Label(folder.lastPathComponent, systemImage: "folder.fill")
                        .lineLimit(1)
                        .help(folder.path)
                } else {
                    Label("No folder open", systemImage: "folder")
                        .foregroundStyle(.secondary)
                }
            }
            Section("Quick Access") {
                Button {
                    library.pickFolder()
                } label: {
                    Label("Open Folder…", systemImage: "folder.badge.plus")
                }
                .buttonStyle(.plain)
                Button {
                    library.pickFiles()
                } label: {
                    Label("Open Files…", systemImage: "doc.badge.plus")
                }
                .buttonStyle(.plain)
            }
            if !library.files.isEmpty {
                Section("Summary") {
                    LabeledContent("Files", value: "\(library.files.count)")
                    LabeledContent("Selected", value: "\(library.selectedFiles.count)")
                    LabeledContent("Modified", value: "\(library.files.filter { $0.isDirty }.count)")
                }
                .font(.callout)
            }
        }
        .listStyle(.sidebar)
    }
}
