import XCTest
import ID3TagEditor
@testable import Frame

final class FrameTests: XCTestCase {
    func testVersionComparison() {
        XCTAssertTrue(UpdateChecker.isNewer("v1.2", than: "1.1"))
        XCTAssertTrue(UpdateChecker.isNewer("v2.0", than: "1.99"))
        XCTAssertFalse(UpdateChecker.isNewer("v1.1", than: "1.1"))
        XCTAssertFalse(UpdateChecker.isNewer("v1.0.9", than: "1.1"))
    }

    func testBundleValidationChecksIdentityAndVersion() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = root.appendingPathComponent("Frame.app")
        let macOS = app.appendingPathComponent("Contents/MacOS")
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        let executable = macOS.appendingPathComponent("Frame")
        XCTAssertTrue(FileManager.default.createFile(atPath: executable.path, contents: Data()))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)

        let plist: [String: Any] = [
            "CFBundleExecutable": "Frame",
            "CFBundleIdentifier": Bundle.main.bundleIdentifier ?? "com.santiagohernandez.frame",
            "CFBundleShortVersionString": "1.2",
            "CFBundlePackageType": "APPL",
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: app.appendingPathComponent("Contents/Info.plist"))

        XCTAssertTrue(UpdateChecker.isWellFormed(app, expectedVersion: "v1.2"))
        XCTAssertFalse(UpdateChecker.isWellFormed(app, expectedVersion: "v1.3"))
    }

    func testClearingMP3RemovesTagAndPreservesAudioBytes() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp3")
        defer { try? FileManager.default.removeItem(at: url) }
        let audioBytes = Data([0xFF, 0xFB, 0x90, 0x64, 0x00, 0x00, 0x00, 0x00])
        let builder = ID32v3TagBuilder()
        _ = builder.title(frame: ID3FrameWithStringContent(content: "Old title"))
        let tagged = try ID3TagEditor().write(tag: builder.build(), mp3: audioBytes)
        try tagged.write(to: url)

        try MetadataWriter.write(TagSet(), to: url)

        XCTAssertEqual(try Data(contentsOf: url), audioBytes)
    }

    func testMP3SavePreservesFieldsFrameDoesNotEdit() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp3")
        defer { try? FileManager.default.removeItem(at: url) }
        let builder = ID32v3TagBuilder()
        _ = builder.title(frame: ID3FrameWithStringContent(content: "Old title"))
        _ = builder.copyright(frame: ID3FrameWithStringContent(content: "Keep me"))
        let tagged = try ID3TagEditor().write(tag: builder.build(), mp3: Data([0xFF, 0xFB, 0x90, 0x64]))
        try tagged.write(to: url)

        var values = TagSet()
        values.title = "New title"
        try MetadataWriter.write(values, to: url)

        let result = try XCTUnwrap(try ID3TagEditor().read(from: url.path))
        XCTAssertEqual((result.frames[.title] as? ID3FrameWithStringContent)?.content, "New title")
        XCTAssertEqual((result.frames[.copyright] as? ID3FrameWithStringContent)?.content, "Keep me")
    }

    func testReadsTrackAndDiscFromM4A() async throws {
        let ffmpeg = "/opt/homebrew/bin/ffmpeg"
        guard FileManager.default.isExecutableFile(atPath: ffmpeg) else { throw XCTSkip("ffmpeg is not installed") }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: url) }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffmpeg)
        process.arguments = ["-loglevel", "error", "-f", "lavfi", "-i", "anullsrc", "-t", "0.1", "-metadata", "track=3/12", "-metadata", "disc=1/2", url.path]
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)

        let tags = await MetadataReader.read(url: url)
        XCTAssertEqual(tags.track, "3")
        XCTAssertEqual(tags.trackTotal, "12")
        XCTAssertEqual(tags.disc, "1")
        XCTAssertEqual(tags.discTotal, "2")
    }
}
