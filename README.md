# Frame

An audio tag editor for macOS. Open a folder of music, fix the titles, artists
and artwork, save.

Formerly called "Tag Editor" — the folder is still named `TagEditor`, but the
app, the bundle and the source are all Frame now.

## Using it

**Open Folder…** (⌘O) loads everything in a folder; **Open Files…** (⇧⌘O)
picks individual tracks. The list sits on the left, the editor on the right.

Editable fields: title, artist, album artist, album, year, genre, track number
and total, disc number and total, composer, comment, and cover artwork.

Select several files at once and the editor shows `— multiple values —` for
anything that differs between them. Type over it and every selected file gets
the new value; leave it alone and each keeps its own. That is the fast way to
set an album or artist across a whole folder.

⌘S saves. Unsaved files are marked, and **Revert Selected** throws away
changes on the ones you picked.

## Formats

Reads: mp3, m4a, mp4, aac, aiff, aif, wav, flac, ogg, alac.

Writing mp3 is handled directly. Everything else goes through **ffmpeg**, so
those formats need it installed:

    brew install ffmpeg

Frame says so plainly if it's missing rather than failing quietly. Embedded
cover art works for m4a, m4b, mp4, flac and ogg; wav and aiff have no reliable
place to put one, so artwork there is ignored.

## Building it

    ./build-app.sh

Produces `build/Frame.app`. Ad-hoc signed, so the first launch needs a
right-click ▸ Open. Install with:

    cp -R build/Frame.app /Applications/
