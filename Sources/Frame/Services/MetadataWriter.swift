import Foundation
import ID3TagEditor

enum WriteError: Error, LocalizedError {
    case unsupportedFormat(String)
    case ffmpegNotFound
    case ffmpegFailed(String)
    case underlying(Error)

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let ext): return "Writing \(ext.uppercased()) tags is not supported yet."
        case .ffmpegNotFound: return "ffmpeg not found. Install with: brew install ffmpeg"
        case .ffmpegFailed(let msg): return "ffmpeg error: \(msg)"
        case .underlying(let e): return e.localizedDescription
        }
    }
}

enum MetadataWriter {
    static func write(_ tags: TagSet, to url: URL) throws {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "mp3":
            try writeMP3(tags, to: url)
        case "m4a", "m4b", "mp4", "aac":
            try writeViaFFmpeg(tags, to: url)
        case "flac", "ogg", "wav", "aiff", "aif", "alac":
            try writeViaFFmpeg(tags, to: url)
        default:
            throw WriteError.unsupportedFormat(ext)
        }
    }

    // MARK: - MP3 via ID3TagEditor

    private static func writeMP3(_ tags: TagSet, to url: URL) throws {
        let editor = ID3TagEditor()
        let builder = ID32v3TagBuilder()
        if !tags.title.isEmpty { _ = builder.title(frame: ID3FrameWithStringContent(content: tags.title)) }
        if !tags.artist.isEmpty { _ = builder.artist(frame: ID3FrameWithStringContent(content: tags.artist)) }
        if !tags.albumArtist.isEmpty { _ = builder.albumArtist(frame: ID3FrameWithStringContent(content: tags.albumArtist)) }
        if !tags.album.isEmpty { _ = builder.album(frame: ID3FrameWithStringContent(content: tags.album)) }
        if !tags.composer.isEmpty { _ = builder.composer(frame: ID3FrameWithStringContent(content: tags.composer)) }
        if !tags.genre.isEmpty { _ = builder.genre(frame: ID3FrameGenre(genre: nil, description: tags.genre)) }
        if let y = Int(tags.year) { _ = builder.recordingYear(frame: ID3FrameWithIntegerContent(value: y)) }
        if let t = Int(tags.track) {
            _ = builder.trackPosition(frame: ID3FramePartOfTotal(part: t, total: Int(tags.trackTotal)))
        }
        if let d = Int(tags.disc) {
            _ = builder.discPosition(frame: ID3FramePartOfTotal(part: d, total: Int(tags.discTotal)))
        }
        if !tags.comment.isEmpty {
            _ = builder.comment(language: .eng, frame: ID3FrameWithLocalizedContent(language: .eng, contentDescription: "", content: tags.comment))
        }
        if let art = tags.artworkData {
            _ = builder.attachedPicture(pictureType: .frontCover, frame: ID3FrameAttachedPicture(picture: art, type: .frontCover, format: detectImageFormat(art)))
        }
        do {
            try editor.write(tag: builder.build(), to: url.path)
        } catch {
            throw WriteError.underlying(error)
        }
    }

    // MARK: - Any format via ffmpeg

    private static func writeViaFFmpeg(_ tags: TagSet, to url: URL) throws {
        guard let ffmpeg = findExecutable("ffmpeg") else { throw WriteError.ffmpegNotFound }

        let tmp = url.deletingLastPathComponent()
            .appendingPathComponent(".\(UUID().uuidString).\(url.pathExtension)")

        var args: [String] = ["-y", "-i", url.path, "-c", "copy", "-map_metadata", "0"]

        // Always emit "-metadata key=value", even when value is empty — ffmpeg only
        // clears a field if you explicitly set it to "". Skipping empty values (the
        // old behavior) let -map_metadata copy the original value straight through,
        // so blanking a field in the UI silently failed to clear it on save.
        func meta(_ key: String, _ value: String) {
            args += ["-metadata", "\(key)=\(value)"]
        }
        meta("title", tags.title)
        meta("artist", tags.artist)
        meta("album_artist", tags.albumArtist)
        meta("album", tags.album)
        meta("date", tags.year)
        meta("genre", tags.genre)
        meta("composer", tags.composer)
        meta("comment", tags.comment)
        meta("track", tags.track.isEmpty ? "" : (tags.trackTotal.isEmpty ? tags.track : "\(tags.track)/\(tags.trackTotal)"))
        meta("disc", tags.disc.isEmpty ? "" : (tags.discTotal.isEmpty ? tags.disc : "\(tags.disc)/\(tags.discTotal)"))

        // Write artwork via temp file if present. Name it with the artwork's real
        // extension — ffmpeg picks its demuxer from the extension, and a PNG saved
        // as ".jpg" fails to decode.
        var artTmp: URL? = nil
        if let art = tags.artworkData {
            let ext = detectImageFormat(art) == .png ? "png" : "jpg"
            let at = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
            try? art.write(to: at)
            artTmp = at
        }
        defer { artTmp.map { try? FileManager.default.removeItem(at: $0) } }

        // m4a/mp4/flac/ogg all support an embedded cover via an attached-pic stream.
        // wav/aiff have no reliable equivalent, so artwork there is a no-op.
        let ext = url.pathExtension.lowercased()
        let artCapable: Set<String> = ["m4a", "m4b", "mp4", "flac", "ogg"]
        if let at = artTmp, artCapable.contains(ext) {
            args += ["-i", at.path, "-map", "0", "-map", "1",
                     "-disposition:v:0", "attached_pic"]
        } else if artTmp == nil, artCapable.contains(ext) {
            // Without an explicit -map, `-c copy` carries any existing cover-art
            // stream straight through — so removing artwork did nothing until we
            // drop the video stream ourselves.
            args += ["-vn"]
        }

        args.append(tmp.path)

        let result = shell(ffmpeg, args: args)
        if result.status != 0 {
            try? FileManager.default.removeItem(at: tmp)
            throw WriteError.ffmpegFailed(result.stderr.suffix(400).description)
        }
        _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
    }

    // MARK: - Helpers

    private static func findExecutable(_ name: String) -> String? {
        let candidates = [
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "/usr/bin/\(name)"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private static func shell(_ exe: String, args: [String]) -> (status: Int32, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: exe)
        proc.arguments = args
        proc.standardOutput = Pipe()
        let errPipe = Pipe()
        proc.standardError = errPipe
        try? proc.run()
        proc.waitUntilExit()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        let stderr = String(data: errData, encoding: .utf8) ?? ""
        return (proc.terminationStatus, stderr)
    }

    private static func detectImageFormat(_ data: Data) -> ID3PictureFormat {
        if data.count >= 3 && data[0] == 0xFF && data[1] == 0xD8 && data[2] == 0xFF { return .jpeg }
        return .png
    }
}
