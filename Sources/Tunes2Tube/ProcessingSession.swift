import Foundation
import SwiftUI

@MainActor
final class ProcessingSession: ObservableObject {
    @Published var cover: CoverImage?
    @Published var audios: [AudioInput] = []
    @Published var metadata: AlbumMetadata = .init()
    @Published var state: ProcessingState = .idle
    @Published var outputDirectory: URL?
    @Published var makeVideos = false

    // famousmoji.com
    @Published private(set) var releases: [MojiRelease] = []
    @Published private(set) var release: MojiRelease?
    @Published private(set) var isFetching = false
    @Published private(set) var catalogError: String?
    /// Catalog track for each audio file, keyed by `AudioInput.id`.
    @Published var assignments: [UUID: MojiTrack] = [:]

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
        let added = new.filter { !existing.contains($0.url) }
        audios.append(contentsOf: added)
        assignTracks(to: added)
    }

    func setCover(_ url: URL) {
        cover = CoverImage(url: url)
    }

    func removeAudio(_ audio: AudioInput) {
        audios.removeAll { $0.id == audio.id }
        assignments[audio.id] = nil
    }

    func loadCatalog() {
        fetch { self.releases = try await FamousMojiClient.releases() }
    }

    /// Fills in the cover, tags and track titles from a famousmoji.com release.
    func use(_ release: MojiRelease) {
        fetch {
            let cover = try await FamousMojiClient.cover(for: release)
            self.setCover(cover)
            self.metadata = AlbumMetadata(artist: FamousMojiCatalog.artist, album: release.title, year: release.year)
            self.release = release
            self.assignments = [:]
            self.assignTracks(to: self.audios)
        }
    }

    private func fetch(_ work: @escaping @MainActor () async throws -> Void) {
        guard !isFetching else { return }
        isFetching = true
        catalogError = nil
        Task {
            do { try await work() } catch { catalogError = error.localizedDescription }
            isFetching = false
        }
    }

    private func assignTracks(to files: [AudioInput]) {
        guard let release else { return }
        for file in files {
            assignments[file.id] = FamousMojiCatalog.match(fileName: file.displayName, in: release)
        }
    }

    func reset() {
        cover = nil
        audios = []
        metadata = .init()
        release = nil
        assignments = [:]
        catalogError = nil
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
        let snapshotTracks = release == nil ? nil : assignments
        let withVideos = makeVideos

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
                    var meta = snapshotMeta
                    var number = snapshotAudios.count > 1 ? index + 1 : nil
                    if let snapshotTracks {
                        // Release numbering wins; an unmatched file keeps its own tags.
                        let track = snapshotTracks[audio.id]
                        meta.title = track?.title ?? meta.title
                        number = track?.number
                    }
                    _ = try AudioProcessor.embed(
                        audio: audio.url,
                        cover: coverURL,
                        metadata: meta,
                        trackNumber: number,
                        outputDir: outDir,
                        ffmpeg: ffmpeg
                    )
                    if withVideos {
                        _ = try AudioProcessor.makeVideo(
                            audio: audio.url,
                            cover: coverURL,
                            metadata: meta,
                            outputDir: outDir,
                            ffmpeg: ffmpeg
                        )
                    }
                }

                await MainActor.run {
                    self.state = .finished(outputDir: outDir, count: snapshotAudios.count,
                                           videos: withVideos ? snapshotAudios.count : 0)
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
