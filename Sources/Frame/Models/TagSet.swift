import Foundation
import AppKit

struct TagSet: Equatable {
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

    var artworkImage: NSImage? {
        guard let d = artworkData else { return nil }
        return NSImage(data: d)
    }
}
