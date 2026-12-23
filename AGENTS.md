# Contributor Guidelines

**Airlift** is a macOS app that plays a local video through a small HTTP server on the Mac, so AirPlay receivers that refuse media stored on the sender can still play it. Samsung TVs (and other TVs running Apple's licensed AirPlay receiver) reject local files with `AVErrorExternalPlaybackNotSupportedForAsset` (-11870 / -17226, "receiver doesn't support local media content"), but play a URL they can fetch. Airlift publishes the file at `http://<LAN IPv4>:<port>/media/<token>/<file name>` and plays that URL in an `AVPlayer`; when the user picks the TV in the AirPlay menu, AVFoundation hands the URL to the TV, which streams the file from Airlift with byte-range requests.

## Layout

- `Core/`: the `AirliftCore` SwiftPM package. HTTP/1.1 request parsing, `Range` handling, the response logic (`MediaResponse`, pure), the token catalog, the Network.framework listener (`MediaServer`, `HTTPConnection`), and LAN address selection. No SwiftUI or AVFoundation; tests run with `swift test`.
- `macOS/`: the SwiftUI app. `PlaybackModel` publishes the opened file and drives the `AVPlayer`; `PlayerView` wraps `AVPlayerView`, whose controls include the AirPlay button.
- `Project.swift` generates the Xcode project with Tuist; the `.xcodeproj` and `.xcworkspace` are gitignored.

## Tasks

`mise tasks` lists everything. The main ones:

```sh
mise run build     # tuist generate + Debug build into .derived-data
mise run run       # build and open the app; `mise run run -- path/to/video.mp4` opens a file
mise run test      # Core's Swift Testing suite
mise run install   # Release build copied to /Applications
mise run logs      # stream the server's request log (client address, range, status)
mise run fmt       # swift-format; `mise run lint` checks it
```

## Invariants

- Only published files are served, by an unguessable token; the server never lists anything.
- URLs handed to the player use the Mac's Wi-Fi or Ethernet address, never `localhost`: the TV resolves the URL itself.
- The app is unsandboxed and signed to run locally; it isn't distributed.
