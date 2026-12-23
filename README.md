# Airlift

Airlift is a Mac app for AirPlaying video files to TVs that won't take them from QuickTime. Samsung TVs, and other TVs running Apple's licensed AirPlay receiver, turn down any video stored on the Mac: QuickTime shows a crossed-out play button and logs "receiver doesn't support local media content". The same TVs play video they can download from a web address.

Airlift gives each file you open a web address. It runs a small HTTP server on the Mac, publishes the file at `http://<your Mac's Wi-Fi address>:<port>/media/<token>/<file name>` and plays that address. When you pick the TV in the AirPlay menu, the Mac passes the address on, and the TV streams the file straight from Airlift, seeking with byte-range requests.

## Using it

1. Open a video in Airlift: drag it onto the window, press ⌘O, or choose Open With → Airlift in Finder.
2. Hover over the video and click the AirPlay button in its controls.
3. Pick your TV.

Keep the Mac awake and Airlift open while you watch, because the TV reads the file from Airlift the whole time. Airlift plays what the Mac itself can play (MP4, MOV and M4V); MKV files don't open.

Only files you open are served, each under a random token, and the server lists nothing, so other devices on the network can't browse your Mac.

## Getting started

You need macOS 27 with Xcode 27 selected (`xcode-select -p`) and [Mise](https://mise.jdx.dev).

```sh
mise trust && mise install
mise run setup     # Swift packages, Beads, git hooks, the Xcode workspace
mise run check     # the gate: tests, harness build, lint, records
mise run dev       # build and open the app
mise run install   # a Release build in /Applications
```

Open `apps/apple/Airlift.xcworkspace` in Xcode after `mise run setup`.

## Everyday commands

| Command            | Does                                                                 |
| ------------------ | -------------------------------------------------------------------- |
| `mise run check`   | The blocking gate CI runs.                                           |
| `mise run fmt`     | Formats every file (swift-format, dprint).                           |
| `mise run test`    | Package, tool and macOS app tests.                                   |
| `mise run dev`     | Run the app; `mise run dev -- clip.mp4` opens a video in it.         |
| `mise run logs`    | Each request the server answers: client address, byte range, status. |
| `mise run harness` | Run the Playback feature on its own with a fixture publisher.        |
| `mise run icon`    | Rebuild the app icon from `assets/icon/build_icon.py` (needs `uv`).  |
| `mise run status`  | Where the work stands.                                               |

If a TV can't play something, `mise run logs` shows whether the TV is reaching Airlift at all.

## Layout

```text
apps/apple/          Tuist manifests, the AppKit shell (macOS/), the app icon, Tools/
packages/apple/      DesignSystem and the Playback feature package (with its harness)
assets/icon/         The script that generates the app icon
.github/workflows/   CI, Workbench checks, release preparation and release
```

`AGENTS.md` describes the architecture rules.

## Releasing

Every pull request carries a change file (`workbench change-files create`). On `main`, Knope keeps a release pull request open. Merging it runs the gate (`mise run check`), then ships each enabled channel, then tags `v<version>` and publishes the GitHub release with the notarized zip attached, and finally updates the Homebrew cask in your tap. The channels, each off until you set its repository variable to `true`:

| Channel      | For                                                                                       | Repository variable                        |
| ------------ | ----------------------------------------------------------------------------------------- | ------------------------------------------ |
| TestFlight   | Testers, through App Store Connect                                                        | `TESTFLIGHT_MACOS_RELEASE`                 |
| Developer ID | The public: a notarized `Airlift.zip` on the GitHub release, and the Homebrew cask for it | `DEVELOPER_ID_RELEASE`, `HOMEBREW_RELEASE` |

Both channels ship the same sandboxed app. The cask also needs `HOMEBREW_TAP` (`<owner>/homebrew-tap`). The workflow numbers each build `<run number>.<attempt>`, so a re-run never reuses one; a release run anywhere else needs `--build <number>`. Credentials belong in a GitHub environment named `release`, limited to `main`: the App Store Connect items in `.env.schema`, `DEVELOPER_ID_P12_BASE64`, `DEVELOPER_ID_P12_PASSWORD` and `HOMEBREW_TAP_TOKEN`. Only the jobs that sign, upload or push use that environment. Locally, `mise run release:dry-run -- testflight` (or `-- developer-id`) shows what a release does.

The first release is 0.1.0, whatever its change files say: until a release reaches the repository variable `RELEASE_VERSION` (0.1.0 when unset), the Prepare release workflow uses that variable as the next version. Set it to `1.0.0` to declare a stable release.
