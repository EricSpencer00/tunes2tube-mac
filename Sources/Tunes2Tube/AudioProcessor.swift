import Foundation

struct AudioProcessor {
    private static let ffmpegSearchPaths = [
        "/opt/homebrew/bin/ffmpeg",
        "/usr/local/bin/ffmpeg",
        "/usr/bin/ffmpeg"
    ]

    static func locateFfmpeg() -> URL? {
        for path in ffmpegSearchPaths where FileManager.default.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        task.arguments = ["which", "ffmpeg"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let path = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !path.isEmpty, FileManager.default.isExecutableFile(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        } catch {
            return nil
        }
        return nil
    }

    /// Re-encodes (or copies) `audio` to MP3 with `cover` embedded as ID3v2 APIC.
    /// If the audio is already MP3, uses stream copy for the audio side to avoid re-encoding.
    static func embed(audio: URL,
                      cover: URL,
                      metadata: AlbumMetadata,
                      trackNumber: Int?,
                      outputDir: URL,
                      ffmpeg: URL) throws -> URL {
        let isMP3 = audio.pathExtension.lowercased() == "mp3"
        let baseName = audio.deletingPathExtension().lastPathComponent
        let outURL = outputDir.appendingPathComponent("\(baseName).mp3")

        // ffmpeg refuses to overwrite by default; we want -y for idempotent re-runs.
        var args: [String] = [
            "-y",
            "-i", audio.path,
            "-i", cover.path,
            "-map", "0:a",
            "-map", "1:v",
            "-c:v", "mjpeg",       // ID3v2 APIC payload as JPEG
            "-id3v2_version", "3",
            "-metadata:s:v", "title=Album cover",
            "-metadata:s:v", "comment=Cover (front)"
        ]

        if isMP3 {
            args.append(contentsOf: ["-c:a", "copy"])
        } else {
            args.append(contentsOf: ["-c:a", "libmp3lame", "-b:a", "320k"])
        }

        if !metadata.title.isEmpty {
            args.append(contentsOf: ["-metadata", "title=\(metadata.title)"])
        }
        if !metadata.artist.isEmpty {
            args.append(contentsOf: ["-metadata", "artist=\(metadata.artist)"])
        }
        if !metadata.album.isEmpty {
            args.append(contentsOf: ["-metadata", "album=\(metadata.album)"])
        }
        if !metadata.year.isEmpty {
            args.append(contentsOf: ["-metadata", "date=\(metadata.year)"])
        }
        if let trackNumber {
            args.append(contentsOf: ["-metadata", "track=\(trackNumber)"])
        }

        args.append(outURL.path)

        let task = Process()
        task.executableURL = ffmpeg
        task.arguments = args
        let errPipe = Pipe()
        task.standardError = errPipe
        task.standardOutput = Pipe()

        try task.run()
        task.waitUntilExit()

        if task.terminationStatus != 0 {
            let data = errPipe.fileHandleForReading.readDataToEndOfFile()
            let message = String(data: data, encoding: .utf8) ?? "unknown error"
            throw ProcessingError.ffmpegFailed(message.suffix(800).description)
        }

        return outURL
    }

    /// Copies the cover image into the output folder as `cover.<ext>`,
    /// preserving its original extension (jpg/png/webp).
    @discardableResult
    static func copyCover(from cover: URL, to outputDir: URL) throws -> URL {
        let ext = cover.pathExtension.lowercased().isEmpty ? "jpg" : cover.pathExtension
        let dst = outputDir.appendingPathComponent("cover.\(ext)")
        if FileManager.default.fileExists(atPath: dst.path) {
            try FileManager.default.removeItem(at: dst)
        }
        try FileManager.default.copyItem(at: cover, to: dst)
        return dst
    }
}
