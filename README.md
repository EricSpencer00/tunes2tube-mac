# tunes2tube-mac

A local macOS app that takes **one cover image + one or more audio files** and
spits out **MP3 files with the cover embedded as ID3v2 artwork**, plus the
cover image copied alongside. Inspired by
[tunes2tube](https://www.tunes2tube.com/) but everything runs on-device — no
account, no upload, no telemetry.

> macOS 13+ • SwiftUI • Shells out to `ffmpeg` for ID3v2 APIC embedding

![status](https://img.shields.io/badge/status-MVP-blue)
![license](https://img.shields.io/badge/license-MIT-green)

---

## What it does

1. Drag a `.png` / `.jpg` / `.webp` into the cover slot.
2. Drag in one or more audio files (`mp3 wav flac m4a aac aiff ogg opus`).
3. Optionally fill in album / artist / year tags.
4. Hit **Run** (`⌘↩`).

For each audio file the app produces an `.mp3` with the cover embedded as an
ID3v2 APIC frame. The cover image itself is also copied into the output
folder, so you have a clean album-cover file ready to use elsewhere.

If an input is already MP3 the audio stream is copied (lossless, no
re-encode). Anything else is encoded with `libmp3lame` at 320 kbps.

Output goes to `~/Music/Tunes2Tube/<Album-or-Artist>/` by default.

## Install ffmpeg

The app shells out to ffmpeg. Install once:

```sh
brew install ffmpeg
```

It's looked up at `/opt/homebrew/bin/ffmpeg`, `/usr/local/bin/ffmpeg`, or via
`which ffmpeg`. If none of those exist the app shows a clear error.

## Build & run

Requires Xcode 15 or newer (Swift 5.9 / macOS 13 SDK).

```sh
# Run in dev mode (no .app bundle, normal SwiftUI window)
make run

# Or open in Xcode
open Package.swift
```

To produce a redistributable `.app`:

```sh
make app
open build/Tunes2Tube.app
```

The Makefile assembles a real `.app` bundle (Info.plist, ad-hoc codesigned)
around the `swift build` output. It won't be notarized — that requires an
Apple Developer ID.

## Tests

```sh
make test
```

## YouTube upload — intentionally not included

The original `tunes2tube` web tool publishes the resulting video to YouTube.
Doing that locally requires a Google OAuth client registered in
[Google Cloud Console](https://console.cloud.google.com/), and the YouTube
Data API can't be used without one. Per the project brief, **anything that
requires GCP is dropped** to keep the app fully local and frictionless.

If you want to publish, the recommended workflow is:

1. Use this app to produce the tagged MP3 + cover image.
2. Drop those into your favourite video tool (or `ffmpeg -loop 1 -i cover.jpg
   -i song.mp3 -shortest -tune stillimage -c:v libx264 -c:a copy out.mp4`).
3. Upload to YouTube manually.

This keeps the app's contract tight: it makes files, you decide where they go.

## Project layout

```
Package.swift                 SwiftPM manifest (macOS 13, executable)
Makefile                      run / build / app / test
Sources/Tunes2Tube/
  Tunes2TubeApp.swift         @main entry
  ContentView.swift           Drop zones + form
  ProcessingSession.swift     @MainActor view model
  AudioProcessor.swift        ffmpeg wrapper
  Models.swift                Value types + error enum
Tests/Tunes2TubeTests/
  Tunes2TubeTests.swift
```

## Roadmap

- [ ] Per-track title editing (currently uses the filename)
- [ ] Bitrate / quality toggle for re-encoded inputs
- [ ] Optional video output (`ffmpeg -loop 1 …`) for YouTube without GCP
- [ ] Universal binary release in GitHub Releases
- [ ] Sparkle auto-update

PRs welcome.

## License

[MIT](./LICENSE)
