import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers

@MainActor
final class LibraryModel: ObservableObject {
    @Published var files: [AudioFile] = []
    @Published var rootFolder: URL? = nil
    @Published var selection: Set<AudioFile.ID> = []
    @Published var statusMessage: String = "Open a folder or files to begin."
    @Published var isWorking: Bool = false

    var selectedFiles: [AudioFile] {
        files.filter { selection.contains($0.id) }
    }

    var hasUnsavedChanges: Bool {
        files.contains { $0.isDirty }
    }

    // MARK: - File pickers

    func pickFolder() {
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
        rootFolder = url
        isWorking = true
        statusMessage = "Scanning \(url.lastPathComponent)…"
        Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            var found: [URL] = []
            if let it = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
                for case let f as URL in it {
                    if MetadataReader.supportedExtensions.contains(f.pathExtension.lowercased()) {
                        found.append(f)
                    }
                }
            }
            await MainActor.run {
                self.loadURLs(found)
            }
        }
    }

    func loadURLs(_ urls: [URL]) {
        let supported = urls.filter { MetadataReader.supportedExtensions.contains($0.pathExtension.lowercased()) }
        isWorking = true
        statusMessage = "Reading \(supported.count) file\(supported.count == 1 ? "" : "s")…"
        Task.detached(priority: .userInitiated) {
            // Read metadata concurrently — each file is an independent I/O op, so this
            // scales with core count instead of reading thousands of files one at a time.
            let loaded = await withTaskGroup(of: AudioFile.self) { group in
                for url in supported {
                    group.addTask {
                        let t = MetadataReader.read(url: url)
                        return AudioFile(url: url, tags: t)
                    }
                }
                var results: [AudioFile] = []
                results.reserveCapacity(supported.count)
                for await file in group { results.append(file) }
                return results
            }
            await MainActor.run {
                self.files = loaded.sorted { $0.filename.localizedStandardCompare($1.filename) == .orderedAscending }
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
        let dirty = files.filter { $0.isDirty }
        guard !dirty.isEmpty else { return }
        isWorking = true
        statusMessage = "Saving \(dirty.count) file\(dirty.count == 1 ? "" : "s")…"
        let snapshot: [(AudioFile, TagSet)] = dirty.map { ($0, $0.tags) }
        Task.detached(priority: .userInitiated) {
            var ok = 0
            var errors: [String] = []

            await withTaskGroup(of: (String, Error?).self) { group in
                for (file, tags) in snapshot {
                    group.addTask {
                        do {
                            try MetadataWriter.write(tags, to: file.url)
                            return (file.filename, nil)
                        } catch {
                            return (file.filename, error)
                        }
                    }
                }
                for await (name, error) in group {
                    if let error {
                        errors.append("\(name): \(error)")
                    } else {
                        ok += 1
                    }
                }
            }
            let finalOK = ok
            let finalErrors = errors
            await MainActor.run {
                for (file, _) in snapshot {
                    file.markClean()
                }
                self.isWorking = false
                if finalErrors.isEmpty {
                    self.statusMessage = "Saved \(finalOK) file\(finalOK == 1 ? "" : "s")."
                } else {
                    self.statusMessage = "Saved \(finalOK), \(finalErrors.count) failed. (\(finalErrors.first ?? ""))"
                }
                self.objectWillChange.send()
            }
        }
    }

    func revertSelected() {
        for file in selectedFiles {
            file.tags = file.original
            file.recomputeDirty()
        }
        objectWillChange.send()
    }
}
