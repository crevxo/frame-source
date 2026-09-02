import Foundation
import AppKit

struct TagSet: Equatable, Sendable {
    var title: String = ""
    var artist: String = ""
    var albumArtist: String = ""
    var album: String = ""
    var year: String = ""
    var genre: String = ""
    var track: String = ""
    var trackTotal: String = ""
    var disc: String = ""
    var discTotal: String = ""
    var composer: String = ""
    var comment: String = ""
    var artworkData: Data? = nil

    var isEmpty: Bool {
        title.isEmpty && artist.isEmpty && albumArtist.isEmpty && album.isEmpty &&
        year.isEmpty && genre.isEmpty && track.isEmpty && trackTotal.isEmpty &&
        disc.isEmpty && discTotal.isEmpty && composer.isEmpty && comment.isEmpty &&
        artworkData == nil
    }

    var artworkImage: NSImage? {
        guard let d = artworkData else { return nil }
        return NSImage(data: d)
    }
}
