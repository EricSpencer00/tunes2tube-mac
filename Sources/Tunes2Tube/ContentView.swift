import SwiftUI
import UniformTypeIdentifiers
import AppKit

struct ContentView: View {
    @EnvironmentObject private var session: ProcessingSession

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 16) {
                FamousMojiPicker()
                CoverDropView()
                MetadataForm()
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(minWidth: 320, idealWidth: 360)

            VStack(alignment: .leading, spacing: 12) {
                AudiosPane()
                StatusBar()
            }
            .padding(20)
            .frame(minWidth: 360)
        }
    }
}

// MARK: - Famous Moji

private struct FamousMojiPicker: View {
    @EnvironmentObject private var session: ProcessingSession

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if session.releases.isEmpty {
                    Button("Load famousmoji.com releases", action: session.loadCatalog)
                } else {
                    Menu(session.release?.title ?? "Choose a release") {
                        ForEach(session.releases) { release in
                            Button(label(for: release)) { session.use(release) }
                        }
                    }
                }
                if session.isFetching { ProgressView().controlSize(.small) }
            }
            .disabled(session.isFetching || session.isRunning)

            if let error = session.catalogError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            } else if let release = session.release, release.missingFromYouTube > 0 {
                Text("\(release.missingFromYouTube) of \(release.tracks.count) tracks not on YouTube")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func label(for release: MojiRelease) -> String {
        release.missingFromYouTube == 0
            ? release.title
            : "\(release.title) (\(release.missingFromYouTube) not on YouTube)"
    }
}

// MARK: - Cover drop

private struct CoverDropView: View {
    @EnvironmentObject private var session: ProcessingSession
    @State private var isTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Cover")
                .font(.headline)

            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                    .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary.opacity(0.5))
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isTargeted ? Color.accentColor.opacity(0.08) : Color.clear)
                    )

                if let cover = session.cover, let image = cover.nsImage {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(8)
                        .accessibilityLabel("Album cover preview")
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 32))
                            .foregroundStyle(.secondary)
                        Text("Drop image here\nor click to choose")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .font(.subheadline)
                    }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .contentShape(Rectangle())
            .onTapGesture(perform: pickCover)
            .onDrop(of: [.fileURL], isTargeted: $isTargeted, perform: handleDrop)

            if let cover = session.cover {
                HStack {
                    Text(cover.displayName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Replace", action: pickCover)
                        .buttonStyle(.borderless)
                        .font(.caption)
                }
            }
        }
    }

    private func pickCover() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image, .png, .jpeg]
        if panel.runModal() == .OK, let url = panel.url {
            session.setCover(url)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            DispatchQueue.main.async { session.setCover(url) }
        }
        return true
    }
}

// MARK: - Metadata form

private struct MetadataForm: View {
    @EnvironmentObject private var session: ProcessingSession

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tags")
                .font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                row("Album", text: $session.metadata.album)
                row("Artist", text: $session.metadata.artist)
                row("Year", text: $session.metadata.year)
            }
            Text(session.release == nil
                 ? "Applied to every output. Per-track titles use the filename."
                 : "Applied to every output. Titles and numbers come from the matched track.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func row(_ label: String, text: Binding<String>) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .trailing)
            TextField("", text: text, prompt: Text(label))
                .textFieldStyle(.roundedBorder)
        }
    }
}

// MARK: - Audios pane

private struct AudiosPane: View {
    @EnvironmentObject private var session: ProcessingSession
    @State private var isTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Audio")
                    .font(.headline)
                Spacer()
                Toggle("YouTube video", isOn: $session.makeVideos)
                    .toggleStyle(.checkbox)
                    .help("Also write a 1080p MP4 of the cover and the audio")
                Button("Add…") { pickAudios() }
                    .keyboardShortcut("o", modifiers: [.command])
                Button("Run", action: session.run)
                    .keyboardShortcut(.return, modifiers: [.command])
                    .buttonStyle(.borderedProminent)
                    .disabled(!session.canRun)
            }

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                    .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary.opacity(0.4))
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isTargeted ? Color.accentColor.opacity(0.08) : Color.clear)
                    )

                if session.audios.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "waveform")
                            .font(.system(size: 28))
                            .foregroundStyle(.secondary)
                        Text("Drop audio files here\nMP3, WAV, FLAC, M4A, AAC, AIFF, OGG, OPUS")
                            .multilineTextAlignment(.center)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(session.audios) { audio in
                            HStack {
                                Image(systemName: "music.note")
                                    .foregroundStyle(.secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(audio.displayName)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Text(audio.sizeLabel)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let release = session.release {
                                    TrackPicker(release: release, track: $session.assignments[audio.id])
                                }
                                Button {
                                    session.removeAudio(audio)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                    .listStyle(.inset)
                    .scrollContentBackground(.hidden)
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $isTargeted, perform: handleDrop)
            .frame(minHeight: 200)
        }
    }

    private func pickAudios() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.audio, .mp3, .wav, .mpeg4Audio, .aiff]
        if panel.runModal() == .OK {
            session.addAudios(panel.urls)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        let group = DispatchGroup()
        var urls: [URL] = []
        for provider in providers {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { urls.append(url) }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            session.addAudios(urls)
        }
        return true
    }
}

private struct TrackPicker: View {
    let release: MojiRelease
    @Binding var track: MojiTrack?

    var body: some View {
        Picker("Track", selection: $track) {
            Text("No track").tag(MojiTrack?.none)
            ForEach(Array(release.tracks.enumerated()), id: \.offset) { _, track in
                Text("\(track.number). \(track.title)\(track.isOnYouTube ? "" : " (not on YouTube)")")
                    .tag(MojiTrack?.some(track))
            }
        }
        .labelsHidden()
        .frame(maxWidth: 180)
    }
}

// MARK: - Status

private struct StatusBar: View {
    @EnvironmentObject private var session: ProcessingSession

    var body: some View {
        HStack(spacing: 10) {
            switch session.state {
            case .idle:
                Image(systemName: "circle.dotted")
                    .foregroundStyle(.secondary)
                Text(readinessText)
                    .foregroundStyle(.secondary)
            case .running(let current, let total, let file):
                ProgressView(value: Double(current), total: Double(total))
                    .frame(width: 120)
                Text("\(current)/\(total) — \(file)")
                    .lineLimit(1)
                    .truncationMode(.middle)
            case .finished(let dir, let count, let videos):
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("Wrote \(count) MP3\(count == 1 ? "" : "s")"
                     + (videos > 0 ? ", \(videos) video\(videos == 1 ? "" : "s")" : "") + " + cover")
                Spacer()
                Button("Reveal in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([dir])
                }
                Button("Start over") { session.reset() }
            case .failed(let message):
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                Text(message)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .foregroundStyle(.red)
            }
            Spacer(minLength: 0)
        }
        .font(.subheadline)
        .padding(.top, 4)
    }

    private var readinessText: String {
        if session.cover == nil { return "Add a cover image to begin." }
        if session.audios.isEmpty { return "Add at least one audio file." }
        return "Ready. ⌘↩ to run."
    }
}

#Preview {
    ContentView()
        .environmentObject(ProcessingSession())
}
