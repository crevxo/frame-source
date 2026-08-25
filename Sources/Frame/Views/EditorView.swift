import SwiftUI
import AppKit

struct EditorView: View {
    @EnvironmentObject var library: LibraryModel

    var body: some View {
        let sel = library.selectedFiles
        ScrollView {
            if sel.isEmpty {
                EmptyEditor()
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    Header(count: sel.count, files: sel)
                    ArtworkPane(files: sel)
                    Divider()
                    TagFields(files: sel)
                }
                .padding(22)
            }
        }
        .background(.background)
        .navigationTitle(sel.count <= 1 ? (sel.first?.filename ?? "Editor") : "\(sel.count) files")
    }
}

private struct EmptyEditor: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "tag")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(.tertiary)
            Text("Select files to edit their tags")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

private struct Header: View {
    let count: Int
    let files: [AudioFile]
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(count == 1 ? (files.first?.filename ?? "") : "Editing \(count) files")
                    .font(.title2.weight(.semibold))
                    .lineLimit(1)
                if count == 1, let url = files.first?.url {
                    Text(url.deletingLastPathComponent().path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else if count > 1 {
                    Text("Common values shown; blanks mean values differ. Editing a blank field will overwrite all selected files.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
    }
}

private struct ArtworkPane: View {
    @EnvironmentObject var library: LibraryModel
    let files: [AudioFile]

    var artwork: NSImage? {
        let datas = files.map { $0.tags.artworkData }
        guard let first = datas.first, let d = first, datas.allSatisfy({ $0 == first }) else { return nil }
        return NSImage(data: d)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(.quaternary)
                    .frame(width: 140, height: 140)
                if let img = artwork {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 140, height: 140)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(.tertiary)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.separator))
            VStack(alignment: .leading, spacing: 8) {
                Text("Artwork")
                    .font(.headline)
                HStack {
                    Button("Choose Image…") {
                        library.pickArtwork(for: Set(files.map(\.id)))
                    }
                    Button("Remove", role: .destructive) {
                        library.setArtwork(nil, for: Set(files.map(\.id)))
                    }
                    .disabled(artwork == nil)
                }
                Text("JPEG or PNG. Embedded into ID3v2 front-cover frame.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

private struct TagFields: View {
    @EnvironmentObject var library: LibraryModel
    let files: [AudioFile]

    var ids: Set<AudioFile.ID> { Set(files.map(\.id)) }

    func common(_ kp: KeyPath<TagSet, String>) -> String {
        let vals = files.map { $0.tags[keyPath: kp] }
        return vals.allSatisfy { $0 == vals.first } ? (vals.first ?? "") : ""
    }

    func placeholder(_ kp: KeyPath<TagSet, String>) -> String {
        let vals = files.map { $0.tags[keyPath: kp] }
        return vals.allSatisfy { $0 == vals.first } ? "" : "— multiple values —"
    }

    var body: some View {
        VStack(spacing: 14) {
            row("Title", kp: \TagSet.title) { $0.title = $1 }
            row("Artist", kp: \TagSet.artist) { $0.artist = $1 }
            row("Album Artist", kp: \TagSet.albumArtist) { $0.albumArtist = $1 }
            row("Album", kp: \TagSet.album) { $0.album = $1 }
            HStack(spacing: 12) {
                row("Year", kp: \TagSet.year, width: 90) { $0.year = $1 }
                row("Genre", kp: \TagSet.genre) { $0.genre = $1 }
            }
            HStack(spacing: 12) {
                row("Track #", kp: \TagSet.track, width: 70) { $0.track = $1 }
                row("of", kp: \TagSet.trackTotal, width: 70) { $0.trackTotal = $1 }
                row("Disc #", kp: \TagSet.disc, width: 70) { $0.disc = $1 }
                row("of", kp: \TagSet.discTotal, width: 70) { $0.discTotal = $1 }
            }
            row("Composer", kp: \TagSet.composer) { $0.composer = $1 }
            commentRow
        }
    }

    @ViewBuilder
    func row(_ label: String, kp: KeyPath<TagSet, String>, width: CGFloat? = nil, set: @escaping (inout TagSet, String) -> Void) -> some View {
        let binding = Binding<String>(
            get: { common(kp) },
            set: { newValue in library.apply({ set(&$0, newValue) }, to: ids) }
        )
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            TextField(placeholder(kp), text: binding)
                .textFieldStyle(.roundedBorder)
                .frame(width: width)
        }
    }

    var commentRow: some View {
        let binding = Binding<String>(
            get: { common(\TagSet.comment) },
            set: { newValue in library.apply({ $0.comment = newValue }, to: ids) }
        )
        return VStack(alignment: .leading, spacing: 4) {
            Text("Comment").font(.caption).foregroundStyle(.secondary)
            TextEditor(text: binding)
                .font(.body)
                .frame(minHeight: 72)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 6).fill(.background))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator))
        }
    }
}
