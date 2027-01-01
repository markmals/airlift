# Airlift

Airlift is a Mac app for AirPlaying video files to TVs that won't take them from QuickTime. Samsung TVs, and other TVs running Apple's licensed AirPlay receiver, turn down any video stored on the Mac: QuickTime shows a crossed-out play button and logs "receiver doesn't support local media content". The same TVs play video they can download from a web address.

Airlift gives each file you open a web address. It runs a small HTTP server on the Mac, publishes the file at `http://<your Mac's Wi-Fi address>:<port>/media/<token>/<file name>` and plays that address. When you pick the TV in the AirPlay menu, the Mac passes the address on, and the TV streams the file straight from Airlift, seeking with byte-range requests.

## Using it

1. Open a video in Airlift: drag it onto the window, press ⌘O, or choose Open With → Airlift in Finder.
2. Hover over the video and click the AirPlay button in its controls.
3. Pick your TV.

Keep the Mac awake and Airlift open while you watch, because the TV reads the file from Airlift the whole time. Airlift plays what the Mac itself can play (MP4, MOV and M4V); MKV files don't open.

Only files you open are served, each under a random token, and the server lists nothing, so other devices on the network can't browse your Mac.

## TVs without AirPlay

TVs without AirPlay, such as many of LG's webOS TVs from 2018 and earlier, often play video over DLNA instead: they fetch a video from an address another device gives them. Click the TV button at the right end of Airlift's title bar, choose the TV, and Airlift hands it the same address. The window then works as the TV's remote, and so does the iPhone app. [Playing on a TV Without AirPlay](guides/dlna-tvs.md) covers using it and what its messages mean.

## iPhone remote

Airlift for iPhone plays, pauses, scrubs and skips the video Airlift plays on your Mac, and shows its title and time. It finds your Mac on the local network and trusts it through a key Airlift keeps in your iCloud Keychain, so it needs the same Apple Account on both devices, with iCloud Keychain on, and the same Wi-Fi. It is published to pkg for pkg administrators. [Controlling Airlift From an iPhone](guides/iphone-remote.md) covers using it and what each message it shows means.

## Getting started

You need macOS 27 with Xcode 27 selected (`xcode-select -p`), an iOS 27 simulator, and [Mise](https://mise.jdx.dev). `mise run dev` and `mise run install` sign the Mac app with your team, so they also need `APPLE_TEAM_ID` in `.env.local` (or the environment), an Apple Development certificate and your Xcode account (the first build registers the Mac with your team); `mise run build` and the gate need neither.

```sh
mise trust && mise install
mise run setup     # Swift packages, Beads, git hooks, the Xcode workspace
mise run check     # the gate: tests, harness builds, lint, records
mise run dev       # build the Mac app signed with your team, with the remote, and open it
mise run install   # a Release build signed with your team, in /Applications
```

Open `apps/apple/Airlift.xcworkspace` in Xcode after `mise run setup`.

## Everyday commands

| Command                           | Does                                                                                                      |
| --------------------------------- | --------------------------------------------------------------------------------------------------------- |
| `mise run check`                  | The blocking gate CI runs.                                                                                |
| `mise run fmt`                    | Formats every file (swift-format, dprint).                                                                |
| `mise run test`                   | Package, tool, macOS app and iPhone app tests.                                                            |
| `mise run dev`                    | Run the Mac app; `mise run dev -- clip.mp4` opens a video in it.                                          |
| `mise run logs`                   | Each request the server answers (client address, byte range, status), the remote's listener and DLNA TVs. |
| `mise run harness`                | Run the Playback feature on its own with a fixture publisher and fixture TVs.                             |
| `mise run harness:remote`         | Run the iPhone remote in the simulator with fixture Macs.                                                 |
| `mise run publish -- --notes "…"` | Build the iPhone app and publish it to pkg.                                                               |
| `mise run icon`                   | Rebuild the app icon from `assets/icon/build_icon.py` (needs `uv`).                                       |
| `mise run status`                 | Where the work stands.                                                                                    |

If a TV can't play something, `mise run logs` shows whether the TV is reaching Airlift at all. If the iPhone finds no Mac, it shows whether the remote is listening.

## Layout

```text
apps/apple/          Tuist manifests, the AppKit shell (macOS/), the iPhone shell (iOS/), the app icon, Tools/
packages/apple/      DesignSystem and the Playback and Remote feature packages (each with its harness)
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

Both channels ship the same sandboxed app, signed with a provisioning profile so it can use the remote's keychain group. The iPhone app isn't part of a release: `mise run publish` sends it to pkg. The cask also needs `HOMEBREW_TAP` (`<owner>/homebrew-tap`). The workflow numbers each build `<run number>.<attempt>`, so a re-run never reuses one; a release run anywhere else needs `--build <number>`. Credentials belong in a GitHub environment named `release`, limited to `main`: the App Store Connect items in `.env.schema`, `DEVELOPER_ID_P12_BASE64`, `DEVELOPER_ID_P12_PASSWORD` and `HOMEBREW_TAP_TOKEN`. Only the jobs that sign, upload or push use that environment. Locally, `mise run release:dry-run -- testflight` (or `-- developer-id`) shows what a release does.

The first release is 0.1.0, whatever its change files say: until a release reaches the repository variable `RELEASE_VERSION` (0.1.0 when unset), the Prepare release workflow uses that variable as the next version. Set it to `1.0.0` to declare a stable release.

## License

MIT. See [LICENSE](LICENSE).
