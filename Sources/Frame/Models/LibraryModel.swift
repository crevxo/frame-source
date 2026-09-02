import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers

@MainActor
final class LibraryModel: ObservableObject {
    private struct LoadedFile: Sendable {
        let url: URL
        let tags: TagSet
    }

    private struct SaveItem: Sendable {
        let id: AudioFile.ID
        let url: URL
        let filename: String
        let tags: TagSet
    }

    private struct SaveResult: Sendable {
        let item: SaveItem
        let errorDescription: String?
    }

    @Published var files: [AudioFile] = []
    @Published var rootFolder: URL? = nil
    @Published var selection: Set<AudioFile.ID> = []
    @Published var statusMessage: String = "Open a folder or files to begin."
    @Published var isWorking: Bool = false
    @Published private(set) var isSaving: Bool = false

    private var loadGeneration = UUID()

    var selectedFiles: [AudioFile] {
        files.filter { selection.contains($0.id) }
    }

    var hasUnsavedChanges: Bool {
        files.contains { $0.isDirty }
    }

    // MARK: - File pickers

    func pickFolder() {
        guard confirmCanReplaceLibrary() else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Open"
        if panel.runModal() == .OK, let url = panel.url {
            loadFolder(url)
        }
    }

    func pickFiles() {
        guard confirmCanReplaceLibrary() else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.audio, .mp3, .mpeg4Audio, UTType("public.aifc-audio") ?? .audio, .wav]
        panel.prompt = "Open"
        if panel.runModal() == .OK {
            loadURLs(panel.urls)
        }
    }

    func loadFolder(_ url: URL) {
        let generation = UUID()
        loadGeneration = generation
        rootFolder = url
        isWorking = true
        statusMessage = "Scanning \(url.lastPathComponent)…"
        Task.detached(priority: .userInitiated) {
            let found = Self.scanFolder(url)
            await MainActor.run {
                guard self.loadGeneration == generation else { return }
                self.loadURLs(found, generation: generation)
            }
        }
    }

    func loadURLs(_ urls: [URL]) {
        let generation = UUID()
        loadGeneration = generation
        rootFolder = nil
        loadURLs(urls, generation: generation)
    }

    private func loadURLs(_ urls: [URL], generation: UUID) {
        let supported = urls.filter { MetadataReader.supportedExtensions.contains($0.pathExtension.lowercased()) }
        isWorking = true
        statusMessage = "Reading \(supported.count) file\(supported.count == 1 ? "" : "s")…"
        Task.detached(priority: .userInitiated) {
            // Read metadata concurrently — each file is an independent I/O op, so this
            // scales with core count instead of reading thousands of files one at a time.
            let loaded = await withTaskGroup(of: LoadedFile.self) { group in
                for url in supported {
                    group.addTask {
                        let tags = await MetadataReader.read(url: url)
                        return LoadedFile(url: url, tags: tags)
                    }
                }
                var results: [LoadedFile] = []
                results.reserveCapacity(supported.count)
                for await file in group { results.append(file) }
                return results
            }
            await MainActor.run {
                guard self.loadGeneration == generation else { return }
                self.files = loaded
                    .map { AudioFile(url: $0.url, tags: $0.tags) }
                    .sorted { $0.filename.localizedStandardCompare($1.filename) == .orderedAscending }
                self.selection = []
                self.isWorking = false
                self.statusMessage = "Loaded \(self.files.count) file\(self.files.count == 1 ? "" : "s")."
            }
        }
    }

    // MARK: - Editing

    func apply(_ change: (inout TagSet) -> Void, to ids: Set<AudioFile.ID>) {
        for file in files where ids.contains(file.id) {
            var t = file.tags
            change(&t)
            file.tags = t
            file.recomputeDirty()
        }
        objectWillChange.send()
    }

    func setArtwork(_ data: Data?, for ids: Set<AudioFile.ID>) {
        apply({ $0.artworkData = data }, to: ids)
    }

    func pickArtwork(for ids: Set<AudioFile.ID>) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) {
            setArtwork(Self.normalizeArtwork(data), for: ids)
        }
    }

    // The picker accepts any image (HEIC, TIFF, BMP, GIF…), but embedded tag
    // artwork is only ever written out as JPEG or PNG. Re-encoding here — rather
    // than writing the raw picked bytes under a guessed label — is what keeps a
    // HEIC screenshot from ending up saved as "PNG" data that no player can decode.
    private static func normalizeArtwork(_ data: Data) -> Data {
        let isJPEG = data.count >= 3 && data[0] == 0xFF && data[1] == 0xD8 && data[2] == 0xFF
        let isPNG = data.count >= 8 && data[0] == 0x89 && data[1] == 0x50 && data[2] == 0x4E && data[3] == 0x47
        if isJPEG || isPNG { return data }
        guard let image = NSImage(data: data),
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            return data
        }
        return png
    }

    // MARK: - Save

    func saveSelected() {
        guard !isSaving else { return }
        let dirty = files.filter { $0.isDirty }
        guard !dirty.isEmpty else { return }
        isWorking = true
        isSaving = true
        statusMessage = "Saving \(dirty.count) file\(dirty.count == 1 ? "" : "s")…"
        let snapshot = dirty.map { SaveItem(id: $0.id, url: $0.url, filename: $0.filename, tags: $0.tags) }
        Task.detached(priority: .userInitiated) {
            var ok = 0
            var errors: [String] = []

            let results = await withTaskGroup(of: SaveResult.self) { group in
                for item in snapshot {
                    group.addTask {
                        do {
                            try MetadataWriter.write(item.tags, to: item.url)
                            return SaveResult(item: item, errorDescription: nil)
                        } catch {
                            return SaveResult(item: item, errorDescription: error.localizedDescription)
                        }
                    }
                }
                var results: [SaveResult] = []
                results.reserveCapacity(snapshot.count)
                for await result in group {
                    results.append(result)
                    if let error = result.errorDescription {
                        errors.append("\(result.item.filename): \(error)")
                    } else {
                        ok += 1
                    }
                }
                return results
            }
            let finalOK = ok
            let finalErrors = errors
            await MainActor.run {
                for result in results where result.errorDescription == nil {
                    guard let file = self.files.first(where: { $0.id == result.item.id }) else { continue }
                    file.original = result.item.tags
                    file.recomputeDirty()
                }
                self.isWorking = false
                self.isSaving = false
                if finalErrors.isEmpty {
                    self.statusMessage = "Saved \(finalOK) file\(finalOK == 1 ? "" : "s")."
                } else {
                    self.statusMessage = "Saved \(finalOK), \(finalErrors.count) failed. (\(finalErrors.first ?? ""))"
                }
                self.objectWillChange.send()
            }
        }
    }

    nonisolated private static func scanFolder(_ url: URL) -> [URL] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var found: [URL] = []
        while let file = enumerator.nextObject() as? URL {
            if MetadataReader.supportedExtensions.contains(file.pathExtension.lowercased()) {
                found.append(file)
            }
        }
        return found
    }

    func confirmDiscardChangesIfNeeded() -> Bool {
        guard hasUnsavedChanges else { return true }
        let alert = NSAlert()
        alert.messageText = "Discard unsaved changes?"
        alert.informativeText = "Your tag edits have not been saved."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Discard Changes")
        return alert.runModal() == .alertSecondButtonReturn
    }

    func confirmCanTerminate() -> Bool {
        guard !isSaving else {
            let alert = NSAlert()
            alert.messageText = "Please wait for saving to finish"
            alert.informativeText = "Quitting now could leave an audio file incomplete."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "OK")
            alert.runModal()
            return false
        }
        return confirmDiscardChangesIfNeeded()
    }

    private func confirmCanReplaceLibrary() -> Bool {
        guard !isSaving else { return false }
        return confirmDiscardChangesIfNeeded()
    }

    func revertSelected() {
        for file in selectedFiles {
            file.tags = file.original
            file.recomputeDirty()
        }
        objectWillChange.send()
    }
}
