import XCTest
@testable import Tunes2Tube

final class FamousMojiTests: XCTestCase {
    /// Same shape as famousmoji.com/catalog.js, including the code after the array.
    private let script = #"""
    const C=[{"id":1,"t":"Paper Boats #2","date":"2026-01-02","year":"2026","art":"https://example.com/a.jpg","url":"https://example.com","tracks":[{"n":"Green Lamp","ms":1,"url":"u","prev":"p","no":1,"yt":null},{"n":"Rain [on] \"Tuesday\"","ms":1,"url":"u","prev":"p","no":2,"yt":"abc"},{"n":"Don't Wake The Kettle","ms":1,"url":"u","prev":"p","no":3,"yt":null},{"n":"ガラス・ブリッジ","ms":1,"url":"u","prev":"p","no":4,"yt":"def"}]},
    {"id":2,"t":"4 5 Example","date":"2025-01-02","year":"2025","art":"https://example.com/b.jpg","url":"u","tracks":[{"n":"4 5 Example","ms":1,"url":"u","prev":"p","no":1,"yt":"ghi"}]}];

    const LINKS=[["YouTube","https://www.youtube.com/@FamousMoji00",1]];
    """#

    func testParsesCatalogScript() throws {
        let releases = try FamousMojiCatalog.parse(script)
        XCTAssertEqual(releases.map(\.title), ["Paper Boats #2", "4 5 Example"])
        XCTAssertEqual(releases[0].year, "2026")
        XCTAssertEqual(releases[0].tracks[1].title, #"Rain [on] "Tuesday""#)
        XCTAssertEqual(releases.map(\.missingFromYouTube), [2, 0])
    }

    func testRejectsUnreadableCatalog() {
        for bad in ["", "<!DOCTYPE html>", "const C=[];", #"const C=[{"id":1"#, #"const C=[{"id":1}];"#] {
            XCTAssertThrowsError(try FamousMojiCatalog.parse(bad), bad)
        }
    }

    func testMatchesFilesToTracks() throws {
        let releases = try FamousMojiCatalog.parse(script)
        func number(_ file: String, _ release: Int = 0) -> Int? {
            FamousMojiCatalog.match(fileName: file, in: releases[release])?.number
        }
        XCTAssertEqual(number("Green Lamp.wav"), 1)
        XCTAssertEqual(number("01 - green_lamp.mp3"), 1)
        XCTAssertEqual(number("Famous Moji - Green Lamp.flac"), 1)
        XCTAssertEqual(number("1. Famous Moji - Green Lamp.flac"), 1)
        XCTAssertEqual(number("03 Don’t Wake The Kettle.wav"), 3)
        XCTAssertEqual(number("ガラス・ブリッジ.wav".decomposedStringWithCanonicalMapping), 4)
        XCTAssertEqual(number("4 5 Example.wav", 1), 1)
        XCTAssertEqual(number("01 4 5 Example.wav", 1), 1)
        // No guessing.
        XCTAssertNil(number("Green Lamp (demo).wav"))
        XCTAssertNil(number("bounce 4.wav"))
        XCTAssertNil(number("02.wav"))
    }

    func testHandlesRepeatedNumbersAndTitles() throws {
        let release = try XCTUnwrap(FamousMojiCatalog.parse(#"""
        const C=[{"id":3,"t":"Double","year":"2025","art":"https://example.com/c.jpg","tracks":[
        {"n":"Harbor","no":1,"yt":null},{"n":"Orchard","no":1,"yt":"a"},
        {"n":"Intro","no":2,"yt":null},{"n":"Intro","no":3,"yt":null},
        {"n":"Echo","no":4,"yt":null},{"n":"Echo","no":4,"yt":"b"}]}];
        """#).first)
        func match(_ file: String) -> MojiTrack? { FamousMojiCatalog.match(fileName: file, in: release) }
        // A shared number doesn't matter when the title is unique.
        XCTAssertEqual(match("01 - Harbor.wav")?.title, "Harbor")
        XCTAssertEqual(match("01 - Orchard.wav")?.title, "Orchard")
        // A shared title needs the number.
        XCTAssertEqual(match("03 - Intro.wav")?.number, 3)
        XCTAssertNil(match("Intro.wav"))
        // A number alone, or a title and number that are both shared, is ambiguous.
        XCTAssertNil(match("01.wav"))
        XCTAssertNil(match("04 - Echo.wav"))
    }

    func testWritesTaggedMP3AndVideo() throws {
        guard let ffmpeg = AudioProcessor.locateFfmpeg() else { throw XCTSkip("ffmpeg not installed") }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let audio = dir.appendingPathComponent("in.wav"), cover = dir.appendingPathComponent("in.jpg")
        // An odd-sized cover, since H.264 needs even dimensions.
        for args in [["-f", "lavfi", "-i", "sine=duration=2", audio.path],
                     ["-f", "lavfi", "-i", "testsrc=size=301x299", "-frames:v", "1", cover.path]] {
            let task = try Process.run(ffmpeg, arguments: ["-v", "error"] + args)
            task.waitUntilExit()
            XCTAssertEqual(task.terminationStatus, 0)
        }

        let meta = AlbumMetadata(title: "Last Page", artist: "Famous Moji", album: "Paper Boats #2", year: "2026")
        let mp3 = try AudioProcessor.embed(audio: audio, cover: cover, metadata: meta,
                                           trackNumber: 3, outputDir: dir, ffmpeg: ffmpeg)
        let mp4 = try AudioProcessor.makeVideo(audio: audio, cover: cover, metadata: meta,
                                               outputDir: dir, ffmpeg: ffmpeg)

        let mp3Info = try describe(mp3, ffmpeg)
        for expected in ["Last Page", "Famous Moji", "Paper Boats #2", "attached pic"] {
            XCTAssertTrue(mp3Info.contains(expected), "\(expected) missing from:\n\(mp3Info)")
        }
        let mp4Info = try describe(mp4, ffmpeg)
        for expected in ["Last Page", "h264", "yuv420p", "1920x1080", "aac", "Duration: 00:00:02"] {
            XCTAssertTrue(mp4Info.contains(expected), "\(expected) missing from:\n\(mp4Info)")
        }
    }

    /// `ffmpeg -i file` prints the streams and tags, then exits with an error for lack of an output.
    private func describe(_ file: URL, _ ffmpeg: URL) throws -> String {
        let task = Process(), pipe = Pipe()
        task.executableURL = ffmpeg
        task.arguments = ["-hide_banner", "-i", file.path]
        task.standardError = pipe
        try task.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}
