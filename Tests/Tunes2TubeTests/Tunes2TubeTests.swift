import XCTest
@testable import Tunes2Tube

final class Tunes2TubeTests: XCTestCase {
    func testMetadataEmptyByDefault() {
        XCTAssertFalse(AlbumMetadata().hasAny)
    }

    func testMetadataPopulated() {
        var m = AlbumMetadata()
        m.album = "X"
        XCTAssertTrue(m.hasAny)
    }

    func testFfmpegLocatable() throws {
        // Skip when ffmpeg isn't installed (CI without Homebrew).
        try XCTSkipIf(AudioProcessor.locateFfmpeg() == nil, "ffmpeg not installed")
    }
}
