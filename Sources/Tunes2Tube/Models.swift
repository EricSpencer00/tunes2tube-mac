import Foundation
import AppKit

struct AudioInput: Identifiable, Hashable {
    let id = UUID()
    let url: URL

    var displayName: String { url.lastPathComponent }
    var sizeLabel: String {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let bytes = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let fmt = ByteCountFormatter()
        fmt.allowedUnits = [.useMB, .useKB]
        fmt.countStyle = .file
        return fmt.string(fromByteCount: bytes)
    }
}

struct CoverImage: Hashable {
    let url: URL

    var displayName: String { url.lastPathComponent }
    var nsImage: NSImage? { NSImage(contentsOf: url) }
}

struct AlbumMetadata: Equatable {
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var year: String = ""

    var hasAny: Bool {
        !title.isEmpty || !artist.isEmpty || !album.isEmpty || !year.isEmpty
    }
}

enum ProcessingState: Equatable {
    case idle
    case running(current: Int, total: Int, file: String)
    case finished(outputDir: URL, count: Int, videos: Int)
    case failed(String)
}

enum ProcessingError: LocalizedError {
    case ffmpegNotFound
    case ffmpegFailed(String)
    case unsupportedImage(URL)
    case noAudios

    var errorDescription: String? {
        switch self {
        case .ffmpegNotFound:
            return "ffmpeg not found. Install with: brew install ffmpeg"
        case .ffmpegFailed(let message):
            return "ffmpeg failed: \(message)"
        case .unsupportedImage(let url):
            return "Unsupported image format: \(url.lastPathComponent). Use PNG, JPEG, or WebP."
        case .noAudios:
            return "Add at least one audio file."
        }
    }
}
