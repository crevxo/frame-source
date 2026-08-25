import SwiftUI

struct FileListView: View {
    @EnvironmentObject var library: LibraryModel

    var body: some View {
        Group {
            if library.files.isEmpty {
                EmptyState()
            } else {
                Table(of: AudioFile.self, selection: $library.selection) {
                    TableColumn("") { file in
                        Image(systemName: file.isDirty ? "circle.fill" : "circle")
                            .foregroundStyle(file.isDirty ? .orange : .secondary.opacity(0.3))
                            .font(.system(size: 7))
                            .help(file.isDirty ? "Modified" : "Saved")
                    }
                    .width(14)
                    TableColumn("Title") { file in
                        Text(file.tags.title.isEmpty ? file.filename : file.tags.title)
                            .lineLimit(1)
                    }
                    TableColumn("Artist") { file in
                        Text(file.tags.artist).foregroundStyle(.secondary).lineLimit(1)
                    }
                    TableColumn("Album") { file in
                        Text(file.tags.album).foregroundStyle(.secondary).lineLimit(1)
                    }
                    TableColumn("#") { file in
                        Text(file.tags.track).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .width(28)
                    TableColumn("Type") { file in
                        Text(file.ext.uppercased())
                            .font(.caption.monospaced())
                            .foregroundStyle(.tertiary)
                    }
                    .width(48)
                } rows: {
                    ForEach(library.files) { file in
                        TableRow(file)
                    }
                }
                .contextMenu(forSelectionType: AudioFile.ID.self) { ids in
                    Button("Reveal in Finder") {
                        let urls = library.files.filter { ids.contains($0.id) }.map(\.url)
                        NSWorkspace.shared.activateFileViewerSelecting(urls)
                    }
                    Button("Revert") {
                        for f in library.files where ids.contains(f.id) {
                            f.tags = f.original
                            f.recomputeDirty()
                        }
                    }
                }
            }
        }
        .navigationTitle(library.rootFolder?.lastPathComponent ?? "Files")
    }
}

private struct EmptyState: View {
    @EnvironmentObject var library: LibraryModel
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "music.note.list")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(.tertiary)
            Text("No files loaded")
                .font(.title3)
            Text("Open a folder of audio files to start editing tags.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack {
                Button("Open Folder…") { library.pickFolder() }
                    .buttonStyle(.borderedProminent)
                Button("Open Files…") { library.pickFiles() }
            }
            .padding(.top, 6)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
