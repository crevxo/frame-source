import Foundation

final class AudioFile: Identifiable, ObservableObject, Hashable {
    let id = UUID()
    let url: URL
    @Published var tags: TagSet
    @Published var original: TagSet
    @Published var isDirty: Bool = false

    init(url: URL, tags: TagSet) {
        self.url = url
        self.tags = tags
        self.original = tags
    }

    var filename: String { url.lastPathComponent }
    var ext: String { url.pathExtension.lowercased() }

    func markClean() {
        original = tags
        isDirty = false
    }

    func recomputeDirty() {
        isDirty = tags != original
    }

    static func == (lhs: AudioFile, rhs: AudioFile) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
