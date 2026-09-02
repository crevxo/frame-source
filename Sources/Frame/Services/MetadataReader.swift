import Foundation
import AVFoundation
import ID3TagEditor

enum MetadataReader {
    static let supportedExtensions: Set<String> = ["mp3", "m4a", "mp4", "aac", "aiff", "aif", "wav", "flac", "ogg", "alac"]

    static func read(url: URL) async -> TagSet {
        if url.pathExtension.lowercased() == "mp3" {
            if let t = readMP3(url: url) { return t }
        }
        return await readAVMetadata(url: url)
    }

    private static func readMP3(url: URL) -> TagSet? {
        do {
            let editor = ID3TagEditor()
            guard let tag = try editor.read(from: url.path) else { return nil }
            var set = TagSet()
            let r = ID3TagContentReader(id3Tag: tag)
            set.title = r.title() ?? ""
            set.artist = r.artist() ?? ""
            set.albumArtist = r.albumArtist() ?? ""
            set.album = r.album() ?? ""
            set.genre = r.genre()?.description ?? ""
            if let y = r.recordingYear() { set.year = String(y) }
            if let track = r.trackPosition() {
                set.track = String(track.position)
                if let t = track.total { set.trackTotal = String(t) }
            }
            if let disc = r.discPosition() {
                set.disc = String(disc.position)
                if let t = disc.total { set.discTotal = String(t) }
            }
            set.composer = r.composer() ?? ""
            if let first = r.comments().first {
                set.comment = first.content
            }
            if let art = r.attachedPictures().first {
                set.artworkData = art.picture
            }
            return set
        } catch {
            return nil
        }
    }

    private static func readAVMetadata(url: URL) async -> TagSet {
        var set = TagSet()
        let asset = AVURLAsset(url: url)
        let formats: [AVMetadataFormat] = [.id3Metadata, .iTunesMetadata, .quickTimeMetadata, .quickTimeUserData]
        var items = (try? await asset.load(.metadata)) ?? []
        for f in formats {
            items.append(contentsOf: (try? await asset.loadMetadata(for: f)) ?? [])
        }
        for item in items {
            guard let rawKey = item.commonKey?.rawValue ?? (item.key as? String) ?? item.identifier?.rawValue else { continue }
            let key = String(rawKey.split(separator: "/").last ?? Substring(rawKey)).lowercased()
            let value = (try? await item.load(.stringValue)) ?? ""
            let data = try? await item.load(.dataValue)
            switch key.lowercased() {
            case "title", "©nam", "tit2": if set.title.isEmpty { set.title = value }
            case "artist", "©art", "tpe1": if set.artist.isEmpty { set.artist = value }
            case "albumname", "album", "©alb", "talb": if set.album.isEmpty { set.album = value }
            case "albumartist", "aart", "tpe2": if set.albumArtist.isEmpty { set.albumArtist = value }
            case "creationdate", "©day", "tyer", "tdrc": if set.year.isEmpty { set.year = String(value.prefix(4)) }
            case "type", "genre", "©gen", "tcon": if set.genre.isEmpty { set.genre = value }
            case "composer", "©wrt", "tcom": if set.composer.isEmpty { set.composer = value }
            case "comment", "©cmt", "comm": if set.comment.isEmpty { set.comment = value }
            case "tracknumber", "track", "trkn":
                if set.track.isEmpty { applyPosition(value, data: data, part: &set.track, total: &set.trackTotal) }
            case "discnumber", "disc", "disk", "disknumber":
                if set.disc.isEmpty { applyPosition(value, data: data, part: &set.disc, total: &set.discTotal) }
            case "artwork", "covr", "apic":
                if set.artworkData == nil { set.artworkData = data }
            default: break
            }
        }
        return set
    }

    private static func applyPosition(_ value: String, data: Data?, part: inout String, total: inout String) {
        let numbers = value.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        if let first = numbers.first {
            part = String(first)
            if numbers.count > 1 { total = String(numbers[1]) }
            return
        }

        // iTunes stores `trkn` and `disk` as big-endian binary integers:
        // two reserved bytes, then the item number and total.
        guard let bytes = data.map(Array.init), bytes.count >= 6 else { return }
        let item = Int(bytes[2]) << 8 | Int(bytes[3])
        let count = Int(bytes[4]) << 8 | Int(bytes[5])
        if item > 0 { part = String(item) }
        if count > 0 { total = String(count) }
    }
}
