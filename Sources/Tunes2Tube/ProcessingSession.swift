import Foundation
import SwiftUI

@MainActor
final class ProcessingSession: ObservableObject {
    @Published var cover: CoverImage?
    @Published var audios: [AudioInput] = []
    @Published var metadata: AlbumMetadata = .init()
    @Published var state: ProcessingState = .idle
    @Published var outputDirectory: URL?

    var canRun: Bool {
        cover != nil && !audios.isEmpty && !isRunning
    }

    var isRunning: Bool {
        if case .running = state { return true }
        return false
    }

    func addAudios(_ urls: [URL]) {
        let allowed: Set<String> = ["mp3", "wav", "flac", "m4a", "aac", "aif", "aiff", "ogg", "opus"]
        let new = urls
            .filter { allowed.contains($0.pathExtension.lowercased()) }
            .map(AudioInput.init)
        let existing = Set(audios.map(\.url))
        audios.append(contentsOf: new.filter { !existing.contains($0.url) })
    }

    func setCover(_ url: URL) {
        cover = CoverImage(url: url)
    }

    func removeAudio(_ audio: AudioInput) {
        audios.removeAll { $0.id == audio.id }
    }

    func reset() {
        cover = nil
        audios = []
        metadata = .init()
        state = .idle
    }

    func run() {
        guard let cover else { return }
        guard !audios.isEmpty else {
            state = .failed(ProcessingError.noAudios.localizedDescription)
            return
        }
        guard let ffmpeg = AudioProcessor.locateFfmpeg() else {
            state = .failed(ProcessingError.ffmpegNotFound.localizedDescription)
            return
        }

        let outDir = outputDirectory ?? defaultOutputDir(for: metadata, cover: cover)
        let snapshotAudios = audios
        let snapshotMeta = metadata
        let coverURL = cover.url

        state = .running(current: 0, total: snapshotAudios.count, file: snapshotAudios.first?.displayName ?? "")

        Task.detached(priority: .userInitiated) {
            do {
                try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
                _ = try AudioProcessor.copyCover(from: coverURL, to: outDir)

                for (index, audio) in snapshotAudios.enumerated() {
                    await MainActor.run {
                        self.state = .running(
                            current: index + 1,
                            total: snapshotAudios.count,
                            file: audio.displayName
                        )
                    }
                    _ = try AudioProcessor.embed(
                        audio: audio.url,
                        cover: coverURL,
                        metadata: snapshotMeta,
                        trackNumber: snapshotAudios.count > 1 ? index + 1 : nil,
                        outputDir: outDir,
                        ffmpeg: ffmpeg
                    )
                }

                await MainActor.run {
                    self.state = .finished(outputDir: outDir, count: snapshotAudios.count)
                }
            } catch {
                await MainActor.run {
                    self.state = .failed(error.localizedDescription)
                }
            }
        }
    }

    private func defaultOutputDir(for meta: AlbumMetadata, cover: CoverImage) -> URL {
        let folder = !meta.album.isEmpty ? meta.album
            : !meta.artist.isEmpty ? meta.artist
            : cover.url.deletingPathExtension().lastPathComponent
        let safe = folder
            .components(separatedBy: CharacterSet(charactersIn: "/:\\"))
            .joined(separator: "-")
        let base = FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music")
        return base.appendingPathComponent("Tunes2Tube").appendingPathComponent(safe)
    }
}
