import XCTest
@testable import Tunes2Tube

final class FamousMojiTests: XCTestCase {
    /// Same shape as famousmoji.com/catalog.js, including the code after the array.
    private let script = #"""
    const C=[{"id":1,"t":"INTMSO #2","date":"2026-08-30","year":"2026","art":"https://example.com/a.jpg","url":"https://example.com","tracks":[{"n":"Boys Do Cry","ms":319160,"url":"u","prev":"p","no":1,"yt":null},{"n":"Ghosts [of] \"Quahog\"","ms":1,"url":"u","prev":"p","no":2,"yt":"abc"},{"n":"I'm Not Taking My Sneakers Off","ms":1,"url":"u","prev":"p","no":3,"yt":null},{"n":"スニーカーズ・オ・ツール","ms":1,"url":"u","prev":"p","no":4,"yt":"def"}]},
    {"id":2,"t":"6 7 Hardtekk","date":"2025-12-21","year":"2025","art":"https://example.com/b.jpg","url":"u","tracks":[{"n":"6 7 Hardtekk","ms":1,"url":"u","prev":"p","no":1,"yt":"ghi"}]}];

    const LINKS=[["YouTube","https://www.youtube.com/@FamousMoji00",1]];
    """#

    func testParsesCatalogScript() throws {
        let releases = try FamousMojiCatalog.parse(script)
        XCTAssertEqual(releases.map(\.title), ["INTMSO #2", "6 7 Hardtekk"])
        XCTAssertEqual(releases[0].year, "2026")
        XCTAssertEqual(releases[0].tracks[1].title, #"Ghosts [of] "Quahog""#)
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
        XCTAssertEqual(number("Boys Do Cry.wav"), 1)
        XCTAssertEqual(number("01 - boys_do_cry.mp3"), 1)
        XCTAssertEqual(number("Famous Moji - Boys Do Cry.flac"), 1)
        XCTAssertEqual(number("1. Famous Moji - Boys Do Cry.flac"), 1)
        XCTAssertEqual(number("03 I’m Not Taking My Sneakers Off.wav"), 3)
        XCTAssertEqual(number("スニーカーズ・オ・ツール.wav".decomposedStringWithCanonicalMapping), 4)
        XCTAssertEqual(number("6 7 Hardtekk.wav", 1), 1)
        XCTAssertEqual(number("01 6 7 Hardtekk.wav", 1), 1)
        // No guessing.
        XCTAssertNil(number("Boys Do Cry (demo).wav"))
        XCTAssertNil(number("bounce 4.wav"))
        XCTAssertNil(number("02.wav"))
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

        let meta = AlbumMetadata(title: "Finale", artist: "Famous Moji", album: "INTMSO #2", year: "2026")
        let mp3 = try AudioProcessor.embed(audio: audio, cover: cover, metadata: meta,
                                           trackNumber: 3, outputDir: dir, ffmpeg: ffmpeg)
        let mp4 = try AudioProcessor.makeVideo(audio: audio, cover: cover, metadata: meta,
                                               outputDir: dir, ffmpeg: ffmpeg)

        let mp3Info = try describe(mp3, ffmpeg)
        for expected in ["Finale", "Famous Moji", "INTMSO #2", "attached pic"] {
            XCTAssertTrue(mp3Info.contains(expected), "\(expected) missing from:\n\(mp3Info)")
        }
        let mp4Info = try describe(mp4, ffmpeg)
        for expected in ["Finale", "h264", "yuv420p", "1920x1080", "aac", "Duration: 00:00:02"] {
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
