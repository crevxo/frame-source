import Foundation
import AVFoundation
import ID3TagEditor

enum MetadataReader {
    static let supportedExtensions: Set<String> = ["mp3", "m4a", "mp4", "aac", "aiff", "aif", "wav", "flac", "ogg", "alac"]

    static func read(url: URL) -> TagSet {
        if url.pathExtension.lowercased() == "mp3" {
            if let t = readMP3(url: url) { return t }
        }
        return readAVMetadata(url: url)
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

    private static func readAVMetadata(url: URL) -> TagSet {
        var set = TagSet()
        let asset = AVURLAsset(url: url)
        let formats: [AVMetadataFormat] = [.id3Metadata, .iTunesMetadata, .quickTimeMetadata, .quickTimeUserData]
        var items: [AVMetadataItem] = asset.metadata
        for f in formats {
            items.append(contentsOf: asset.metadata(forFormat: f))
        }
        for item in items {
            guard let key = item.commonKey?.rawValue ?? (item.key as? String) else { continue }
            let value = (item.stringValue ?? "")
            switch key.lowercased() {
            case "title", "©nam", "tit2": if set.title.isEmpty { set.title = value }
            case "artist", "©art", "tpe1": if set.artist.isEmpty { set.artist = value }
            case "albumname", "album", "©alb", "talb": if set.album.isEmpty { set.album = value }
            case "albumartist", "aart", "tpe2": if set.albumArtist.isEmpty { set.albumArtist = value }
            case "creationdate", "©day", "tyer", "tdrc": if set.year.isEmpty { set.year = String(value.prefix(4)) }
            case "type", "genre", "©gen", "tcon": if set.genre.isEmpty { set.genre = value }
            case "composer", "©wrt", "tcom": if set.composer.isEmpty { set.composer = value }
            case "comment", "©cmt", "comm": if set.comment.isEmpty { set.comment = value }
            case "artwork", "covr", "apic":
                if set.artworkData == nil { set.artworkData = item.dataValue }
            default: break
            }
        }
        return set
    }
}
