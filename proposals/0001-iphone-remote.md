---
id: proposal.0001
title: iPhone Remote for Playback
authors: [Mark Malstrom]
status: awaiting-implementation
pull-request: https://github.com/markmals/airlift/pull/3
issues: []
supersedes: []
---

# iPhone Remote for Playback

## Summary

An iPhone app that controls the video Airlift plays on the Mac: play, pause, scrub and skip 10 seconds, showing the title, time and duration. It finds the person's Macs on the local network and trusts only those holding a key shared through their iCloud Keychain.

## Motivation

While Airlift plays a video on the TV, its window on the Mac is often minimized because the person is working on something else, and the TV's remote may be across the room. The phone is always at hand. With an Apple TV, the person would reach for the Apple TV Remote on their iPhone. Airlift's receivers have no equivalent:

- The TV's own remote pauses and seeks, but it isn't always within reach.
- The Mac's player means leaving what the person is doing to find the window.
- Apple's Remote in Control Center drives an AirPlay smart TV only after the TV is added to the person's Home app. The TV Airlift exists for is often someone else's, such as an Airbnb's, which the person can't or shouldn't add to their Home. Even then it is a set of buttons, with no scrubbing to a time and no view of Airlift's time and duration.

The workaround today is to get up for the TV remote or bring the Mac's player forward. The person who needs this is Airlift's author; the iPhone app goes to pkg administrators only.

## Domain grounding

### Established context

- AirPlay video from an `AVPlayer` is external playback: the receiver fetches the media, and the sender's player keeps the controls and drives the receiver ([AVPlayer external playback](https://developer.apple.com/documentation/avfoundation/avplayer/isexternalplaybackactive), [WWDC14 503](https://developer.apple.com/videos/play/wwdc2014/503/), an Apple Media Engineer in [forum 680462](https://developer.apple.com/forums/thread/680462)). Airlift already depends on this: the TV follows seeks made in the Mac's player ([VISION.md](../VISION.md), Minimum viable product). A command applied to the Mac's player reaches the TV, so the remote never talks to the TV.
- The sender's periodic time observer keeps firing during AirPlay ([forum 780154](https://developer.apple.com/forums/thread/780154)). Developers report `timeControlStatus` going stale with Apple TV receivers until the next play or pause ([forum 674269](https://developer.apple.com/forums/thread/674269)) and seek quirks on Samsung, LG and Sony receivers ([forum 761051](https://developer.apple.com/forums/thread/761051)).
- `AVPlayerView` sets the rate to 0 while the person scrubs on the Mac and usually restores it, with no API to detect it (Apple engineer, [forum 663489](https://developer.apple.com/forums/thread/663489)).
- Nothing Apple ships lets an iPhone control a third-party Mac app's playback. The Remote in Control Center, and iOS 27's Remote app, control an AirPlay smart TV that has been added to the Home app ([Apple Support 108778](https://support.apple.com/en-us/108778)).
- Network framework is Apple's transport for an app talking to its own app on another device. Multipeer Connectivity is deprecated in the 27 SDKs; Wi-Fi Aware and DeviceDiscoveryUI are unavailable on macOS ([TN3151](https://developer.apple.com/documentation/technotes/tn3151-choosing-the-right-networking-api), [TN3213](https://developer.apple.com/documentation/technotes/tn3213-moving-from-multipeer-connectivity-to-network-framework)).
- TLS with a pre-shared key (TLS-PSK) works in Network framework only with TLS 1.2, never with QUIC, and only on the `NWListener`/`NWConnection` API ([TN3213](https://developer.apple.com/documentation/technotes/tn3213-moving-from-multipeer-connectivity-to-network-framework)). CryptoKit has no password-authenticated key exchange, so a short typed code can't safely become a key ([CryptoKit](https://developer.apple.com/documentation/cryptokit)).
- iCloud Keychain syncs synchronizable items to the person's other devices, and apps share items through a Team-ID-prefixed access group ([kSecAttrSynchronizable](https://developer.apple.com/documentation/security/ksecattrsynchronizable), [Sharing access to keychain items](https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps)). Those items live only in the data protection keychain, whose access groups a Mac app may use only when a provisioning profile authorizes them ([TN3137](https://developer.apple.com/documentation/technotes/tn3137-on-mac-keychains)). Developer ID apps may use keychain sharing ([Supported capabilities (macOS)](https://developer.apple.com/help/account/reference/supported-capabilities-macos/)).
- Local network privacy ([TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy)): on iOS, browsing Bonjour and connecting to a local address need the person's permission, asked on first use. A backgrounded app whose permission is undecided is denied without an alert. There is no API to read the state; a browser fails with `kDNSServiceErr_PolicyDenied` and a connection waits with `NWPath.UnsatisfiedReason.localNetworkDenied`. On macOS 15 and later, advertising Bonjour needs the permission and accepting connections doesn't. Apps list their service types in `NSBonjourServices`.
- iOS suspends an app shortly after it leaves the foreground, and it can't keep a connection open there ([iOS Background Execution Limits](https://developer.apple.com/forums/thread/685525)). Appearing in the iPhone's Now Playing requires the phone itself to play audio ([WWDC19 501](https://developer.apple.com/videos/play/wwdc2019/501/)).
- Every device on a network sees its Bonjour advertisements, and the default instance name is the device's name ([TN3213](https://developer.apple.com/documentation/technotes/tn3213-moving-from-multipeer-connectivity-to-network-framework), Design for privacy).

### Relevant constraints and principles

- Private by construction ([VISION.md](../VISION.md)): the media server serves only published files under random tokens and lists nothing. On a shared Wi-Fi, such as an Airbnb's with the host's devices and whatever earlier guests left on it, a control channel must not let anyone else control playback, learn what's playing or obtain a media URL.
- Native Mac app first ([VISION.md](../VISION.md)): the Mac stays the player. The iPhone app plays nothing.
- One model ([AGENTS.md](../AGENTS.md), State): the window's state is `PlaybackModel`, and nothing mirrors it into another store. The remote reads and drives that model.
- App Review guideline 4.2.3(i), that an app should work without installing another app, would be the main risk for a remote-only app in the App Store ([App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)). pkg needs no App Review and installs only on devices in the build's profile.

### Quality bar

- A command from the iPhone moves the TV as quickly as the same action in the Mac's player.
- On a shared network, nothing passes the control channel's handshake without the key; another device learns only that something on the network runs Airlift.
- The iPhone app recovers by itself when it returns to the foreground, and every failure it reports tells the person what to do.

### Remaining uncertainty

- No Apple source says outright that a synchronizable item a Mac app writes is readable by the iOS app with the same access group; the access-group model implies it. Implementation verifies this first, and if it fails the work returns to this proposal.
- Apple publishes no iCloud Keychain sync delay.
- Whether the Samsung receiver reports a pause or seek made with the TV's own remote back to the Mac's player is undocumented. Preview runs it as a hand test. Where it doesn't, the iPhone shows what the Mac's player believes until the next change the Mac sees.
- Whether the release workflow can create a Developer ID provisioning profile through automatic signing with only the App Store Connect API key is unverified.

## Existing baseline

No remote exists. The closest baselines:

- The media server ([MediaServer.swift](../packages/apple/Playback/Sources/PlaybackServices/MediaServer.swift), [LocalNetworkPublisher.swift](../packages/apple/Playback/Sources/PlaybackServices/LocalNetworkPublisher.swift)) is an `NWListener` with async adapters that serves the TV. Its privacy rules carry over to the remote by analogy; the remote leaves the server itself untouched.
- [PlaybackModel](../packages/apple/Playback/Sources/PlaybackFeature/PlaybackModel.swift) owns the `AVPlayer` and exposes only `open(_:)`. The Mac's play, pause and seek come from `AVPlayerView`'s own controls, so the model has no transport operations or time. `PlaybackStatus.playing` means the player has the published URL, which collides with the remote's playing and paused.
- Apple's [Connecting iPadOS and visionOS apps over the local network](https://developer.apple.com/documentation/visionos/connecting-ipados-and-visionos-apps-over-the-local-network) is a companion that controls another device's app: a Bonjour listener on the controlled device, a browser on the controller, `Codable` messages. Its trust-on-first-use certificates are what this proposal avoids.
- Apple's [Building a custom peer-to-peer protocol](https://developer.apple.com/documentation/network/building-a-custom-peer-to-peer-protocol) uses TLS-PSK on `NWListener`/`NWConnection`. Its key comes from a short passcode, which anyone who records one handshake can guess offline. This proposal keeps the TLS-PSK shape with a 256-bit key.
- Apple's iTunes Remote pairs with Music on the Mac through the person's Apple Account (Home Sharing) or a code ([Apple Support](https://support.apple.com/guide/music/set-up-the-itunes-remote-app-mus4cd95db32/mac)): precedent for trust by account.
- The apple-utility template Airlift came from had an iOS UIKit shell, `<Name>UIKit` targets and `test:ios` ([structuring-swift-packages](../.agents/skills/structuring-swift-packages/SKILL.md)); commit `efe7152` removed them. The iPhone app returns in that shape.
- Mark's other iOS apps publish to pkg through a `publish` task, `apps/apple/pkg-server.toml` and `apps/apple/Config/Publish.xcconfig`.

## Proposed solution

Airlift on the Mac gains a second listener, separate from the media server, for remotes. It advertises over Bonjour under a name that says nothing about the Mac, and it answers only connections that hold the remote key: a random 256-bit secret that Airlift keeps in the person's iCloud Keychain. A new iPhone app reads the same key, finds the Macs on the network that accept it, and shows the open video's title, whether it plays, and its time. Its commands go to the Mac's `PlaybackModel`, whose player already drives the TV.

```text
The Mac plays "Dig - S01E02" on the TV; the person opens Airlift on the iPhone
  → the iPhone shows Dig - S01E02, playing, 12:04 of 51:30
The person skips back 10 seconds on the iPhone
  → the Mac's player seeks to 11:54, the TV requests a new byte range, the iPhone shows 11:54
A phone on the same Wi-Fi with another Apple Account opens Airlift
  → its handshakes fail; it controls nothing and learns only that Airlift runs nearby
```

## Detailed design

### Concepts

- The remote key is one random 256-bit secret per Apple Account, shared by the person's devices through iCloud Keychain. Holding it is what trust means; there is no per-device pairing.
- A Mac running Airlift identifies itself to remotes by an install ID, random and created once per Mac user account, and by its computer name for display. Both travel only inside the encrypted channel. Its Bonjour instance name is random per launch, so a network observer can't follow the Mac from one network to the next.
- Playback state, sent by the Mac, is the model's status (nothing open, getting the video ready, ready, or failed with Airlift's message), the open video's title, and, when ready, the transport: playing or paused, current time, rate, and duration when known.
- Commands, sent by a remote, are play, pause, seek to a time, and skip by a signed interval. Play and pause are separate commands, so a remote showing stale state can't invert what the person meant. Skip is relative and resolved on the Mac against its own current time.

### Playback package

- [PlaybackModel](../packages/apple/Playback/Sources/PlaybackFeature/PlaybackModel.swift) gains named transport operations, `play()`, `pause()`, `seek(to:)` and `skip(by:)`, applied to its player, and observable transport state derived from the player: `timeControlStatus`, a periodic time observer and the item's duration, read again whenever `isExternalPlaybackActive` changes. Seek and skip clamp to the start and the duration. The latest seek wins; an earlier pending seek is abandoned. With no ready video, the operations do nothing.
- `PlaybackStatus.playing` becomes `.ready`, meaning the player has the published URL, because playing or paused is now transport state.
- The media server, `MediaPublisher` and `PlaybackAppKit` don't change.

### Remote package

A new package, `packages/apple/Remote`, follows [structuring-swift-packages](../.agents/skills/structuring-swift-packages/SKILL.md): macOS 27 and iOS 27, the same Cider requirement as the other manifests.

- `RemoteDomain`: the messages (hello with a protocol version, playback state, commands) as `Codable` values; time extrapolation (position plus rate times elapsed time, capped at the duration); protocol-version compatibility.
- `RemoteFeature`: the iPhone's `@MainActor @Observable` `RemoteModel` (the Macs found, the chosen Mac, its playback state, the connection's state) with named operations `play()`, `pause()`, `seek(to:)`, `skip(by:)` and `choose(_:)`; the contracts for the key store, the browser and the connection.
- `RemoteServices`: the Mac's control server (listener, Bonjour advertisement, connections), the iPhone's browser and connection, and the iCloud Keychain key store.
- `RemoteUIKit`: the iPhone's screens.
- `RemoteTestSupport`: fakes of the contracts.
- Neither feature imports the other. The Mac shell adapts `PlaybackModel` to the control server: it gives the server the model's playback state and maps commands to the model's operations.

### The control channel

- Bonjour service type `_airlift-remote._tcp`, listed in `NSBonjourServices` in both apps. Peer-to-peer Wi-Fi is off: the devices share the TV's network, and peer-to-peer Wi-Fi slows it.
- TCP with TLS 1.2, the remote key as the pre-shared key and an AES-GCM PSK cipher suite, on the `NWListener`/`NWConnection` API the media server already uses. WebSocket framing carries one JSON message per frame. A connection that fails the handshake receives nothing.
- After the handshake, both sides send hello with their protocol version, and the Mac adds its install ID and computer name. Incompatible versions close the connection, and the iPhone tells the person which app to update.
- The Mac sends the playback state on connect, whenever the status, title, playing or paused, or duration changes, after each seek completes, and at least every 5 seconds while playing. The iPhone advances the time between updates.
- The channel carries playback state and commands only. It never carries a media URL, token or file path, and it has no command that opens, lists or reveals files.
- The Mac accepts several remotes at once. All of them receive the same state, and commands apply in the order they arrive.

### Remote key

- The key is a generic-password keychain item: synchronizable, accessible after first unlock, in the access group `$(AppIdentifierPrefix)me.malstrom.airlift`, which is both apps' app ID, so no extra group is needed.
- The Mac creates the key when none exists. If two Macs create one before either syncs, iCloud Keychain keeps one; the Mac reads the key for every handshake, so the devices agree once sync completes.
- When the Mac can't use the keychain (a build without the entitlement, or a keychain error), it starts no listener, advertises nothing and logs why under the existing subsystem, which `mise run logs` streams. Playing to the TV is unaffected.

### The Mac app

- The remote is on whenever Airlift runs in a build that carries the keychain entitlement. There is no setting.
- [App.entitlements](../apps/apple/macOS/App.entitlements): team-signed builds add `keychain-access-groups` with the group above. A Mac app that claims it must embed a provisioning profile authorizing it, which a build signed to run locally (`-`) can't, so those builds keep today's entitlements and run without the remote. How builds select the entitlements, such as a second entitlements file chosen by a build setting, is the implementation's choice.
- [Project.swift](../apps/apple/Project.swift): `NSLocalNetworkUsageDescription` explains the iPhone remote as well as the TV, and `NSBonjourServices` lists `_airlift-remote._tcp`.
- The Mac's interface doesn't change.

### The iPhone app

- [Project.swift](../apps/apple/Project.swift) gains the `Airlift-iOS` target: iPhone only, iOS 27.0, the bundle ID `me.malstrom.airlift` shared with the Mac app, display name Airlift, and a UIKit shell in `apps/apple/iOS/` that owns the lifecycle, scenes and navigation as AppKit does on the Mac. Its tests, `Airlift-iOSTests`, live in `apps/apple/iOS/Tests`. Its Info.plist has `NSLocalNetworkUsageDescription` (Airlift finds the person's Mac) and `NSBonjourServices`; its entitlements have the keychain access group. Its version comes from [Version.xcconfig](../apps/apple/Config/Version.xcconfig).
- In the foreground, the app finds the person's Macs running Airlift on the current network. It tries every advertised instance and lists the Macs that complete the handshake by computer name. With one Mac, it controls that Mac directly. With several, the person chooses, and the app prefers that Mac, by install ID, next time.
- It shows the chosen Mac's playback state: nothing open; getting the video ready; the title, playing or paused, current time and duration; or Airlift's failure message.
- The person can play, pause, scrub to any time, and skip back or forward 10 seconds. The controls act only while a video is ready.
- Leaving the foreground closes the connection. Returning finds the Mac and reconnects without the person doing anything.
- The local network alert first appears when the app first looks for Macs, from the foreground.
- The app tells the person what went wrong and what to do when:
  - local network access is denied: allow it in Settings;
  - no remote key has reached the iPhone: open Airlift on a Mac signed in to the same Apple Account with iCloud Keychain on, then wait for it to sync;
  - it found Airlift it couldn't verify and no Mac it could: that Mac uses another Apple Account, or iCloud Keychain hasn't synced yet;
  - no Airlift is on this network: open Airlift on the Mac and join the same Wi-Fi;
  - the Mac's Airlift and the iPhone app speak incompatible versions: which one to update;
  - the connection drops: it reconnects by itself while in the foreground.
- Every control works with VoiceOver, scrubbing included, and VoiceOver reads the current time.
- The app plays nothing and runs nothing in the background.

### Tooling and distribution

- [mise.toml](../mise.toml):
  - `test:packages` also tests the Remote package. A new `test:ios` runs the iOS app's tests on an iPhone simulator, and `test` and `check` include it.
  - `build` and `test:macos` stay signed to run locally, because CI has no signing identity. CI therefore covers everything except the real keychain.
  - `dev` and `install` sign with the team (Apple Development, automatic signing, `APPLE_TEAM_ID` through Varlock), so the Mac app a reviewer runs has the remote.
  - A new `publish` task builds the iPhone app with development signing and publishes it to pkg.malstrom.me from `apps/apple/pkg-server.toml` and `apps/apple/Config/Publish.xcconfig`, as Mark's other iOS apps do.
  - A new `harness:remote` task builds and opens the Remote harness in the simulator.
- pkg makes the app available to pkg administrators only. Its first publish must not reach All members: for example, publish naming a custom group with no addresses, then run `pkg server apps access me.malstrom.airlift --clear` and delete the group.
- The iPhone app never goes to App Store Connect, because adding iOS to the Mac app's record would make a universal purchase that can't be undone. The release workflow and `apple-tools release` stay Mac-only.
- [ReleasePlan.swift](../apps/apple/Tools/Sources/AppleToolsCore/ReleasePlan.swift): the Developer ID archive uses the keychain entitlement and signs with a provisioning profile that authorizes it, through automatic signing with the App Store Connect key or an explicit profile. TestFlight's App Store profile already authorizes the app ID group. `release:dry-run` prints the new steps.
- [Workspace.swift](../apps/apple/Workspace.swift) adds the Remote harness, `packages/apple/Remote/Tests/Harnesses/iOS`: an iPhone host with fixture services that can show every state above.

### Records

- [AGENTS.md](../AGENTS.md):
  - Purpose and layout: the iPhone remote, and rows for `apps/apple/iOS/`, `packages/apple/Remote/` and its harness.
  - Commands: `test:ios`, `harness:remote` and `publish`, and the signing of `dev` and `install`.
  - Platform rules: "Airlift is macOS-only … there is no iOS or iPadOS target" becomes: Airlift is a Mac app with an iPhone remote, which controls the Mac's playback and plays nothing; there is no iPad target; the iPhone app targets iOS 27. The shell rule covers UIKit on iOS.
  - A new paragraph, The remote, beside The media server, holding the rules of the control channel and the remote key above.
  - Tests: the Remote suites, the control server over loopback with a test key, the iOS app's tests on a simulator, and the real keychain verified by hand.
  - Distribution: the iPhone app goes through pkg to administrators only and never to App Store Connect; which builds carry the keychain entitlement.
  - Preview: the steps below.
- [README.md](../README.md) mentions the iPhone remote and what it needs.
- A new guide, `guides/iphone-remote.md`: getting the iPhone app, what it needs (the same Apple Account with iCloud Keychain on, the same Wi-Fi, local network access), using it, and each failure it reports.
- [VISION.md](../VISION.md), in the vision update after acceptance, gains a goal: the person controls what plays from their iPhone, without the Mac's window or the TV's remote. Native Mac app first and the Files-app item in Beyond the minimum stay as they are.

## Compatibility

- Every Mac build that carries the keychain entitlement, the public Developer ID and TestFlight builds included, advertises the remote on the network while Airlift runs and creates the remote key in the person's iCloud Keychain, whether or not they have the iPhone app. On a Mac where Airlift has never asked, the person may see a local network alert. Playing to the TV doesn't change.
- Developer ID builds now embed a provisioning profile. The signing identity and bundle ID stay the same, so [INFERENCE] the local network and file permissions people already granted carry over.
- Renaming `PlaybackStatus.playing` to `.ready` breaks source only inside this repository.

## Implications on adoption

- The iPhone app needs iOS 27 and installs only through pkg, for administrators, on devices in its development profile.
- The remote works when the Mac and the iPhone use the same Apple Account with iCloud Keychain on, share a network, and the iPhone has local network access.
- `mise run dev` and `mise run install` need `APPLE_TEAM_ID` and an Apple Development certificate on the Mac.
- Removing the iPhone target and the listener reverses the change. The keychain item would stay in people's iCloud Keychain, unused.

## Scope

- Transport operations and state in `PlaybackModel`, and the status rename.
- The Remote package, with its tests and the iPhone harness.
- The Mac shell's wiring of the control server, and the Mac's entitlements and Info.plist.
- The iPhone app target and its tests.
- The mise tasks, the pkg configuration and the Developer ID signing in the release tool.
- AGENTS.md, README.md, the guide and a change file.

### Out of scope

- Lock Screen, Control Center, Live Activity, widget and Shortcuts controls: each tap would have to reconnect, and a time display there can't stay current without a push server, which Airlift doesn't have.
- An iPad app.
- Opening or choosing videos, volume, and choosing the AirPlay receiver from the iPhone. Opening files would also turn the channel into a way to browse the Mac.
- Resetting the key, forgetting devices, and remotes on other Apple Accounts.
- Playing video on the iPhone, which the vision keeps beyond the minimum.
- App Store and TestFlight distribution of the iPhone app.
- Any Mac interface for the remote.

## Preview

- Artifact: a team-signed Mac build from `mise run dev`, the iPhone app published to pkg for administrators with `mise run publish`, and `mise run harness:remote` in the simulator.
- Reason: pkg for administrators is the app's real channel and is private by its access, so the preview is the build that ships. Remote states that depend on someone else's network or Apple Account are cheapest to exercise in the harness.
- Steps:
  1. Open a video in the Mac build and pick the TV in the player's AirPlay menu.
  2. Install Airlift from pkg on the iPhone, open it on the same Wi-Fi and allow local network access. The Mac appears with the title, playing, and a time that advances with the Mac's.
  3. Pause, play, scrub, and skip back and forward from the iPhone. The Mac's player and the TV follow, and `mise run logs` shows the TV requesting new byte ranges after each seek.
  4. Pause and seek with the Mac's controls, then with the TV's remote, and see whether the iPhone follows. Report the TV-remote result in the readiness report.
  5. Send the iPhone app to the background, change playback on the Mac, and return: it reconnects and shows the current state. Quit Airlift on the Mac and see the iPhone say so; relaunch it and see it reconnect.
  6. Open a build signed to run locally (`mise run build`) and play to the TV: it plays as before, without the remote.
  7. In `mise run harness:remote`, walk through every fixture state: several Macs, nothing open, getting ready, failed, local network denied, no key, Airlift that can't be verified, no Airlift, incompatible versions, and a dropped connection.
- Cleanup: none. Later publishes replace the build on pkg.

## Policies and decisions checked

- `policies/` and `decisions/` hold no records, only their READMEs, so none apply. This proposal adds none; its lasting rules go into AGENTS.md beside the media server's.
- Private by construction (vision principle): honored by the separate listener, the key, the non-identifying advertisement, and the channel's refusal to carry media URLs, tokens or file commands.
- Native Mac app first (vision principle): honored. The Mac stays the player, and the iPhone app plays nothing.
- AGENTS.md says Airlift is macOS-only and forbids changing a deployment target without a proposal. This proposal revises the first and is the proposal the second requires.

## Future directions

- A Control Center or Lock Screen control for play and pause, accepting a reconnect on every tap.
- Resetting the remote key from the Mac.
- Remotes on other Apple Accounts, paired with a code through a password-authenticated key exchange.
- The vision's iPhone player for files in the Files app, in the same app.
- An iPad app.

## Alternatives considered

- Doing nothing, the TV's remote, or the Control Center Remote: the Motivation covers each. The TV is often not the person's to add to Home, and that remote can't scrub or show Airlift's time.
- Only Now Playing on the Mac (`MPNowPlayingInfoCenter`): it controls Airlift from the Mac's media keys and Control Center, and never reaches the iPhone.
- Pairing each iPhone by scanning a QR code with a per-iPhone key: as secure, works with builds signed to run locally, and lets the Mac forget one iPhone. Not chosen: trust by Apple Account needs no pairing step and limits control to the person's own devices.
- A typed code with certificates trusted on first use, as in Apple's companion sample: whoever is on the network during that first contact can intercept it, which is the Airbnb case, and it needs a certificate library.
- Control routes on the media server: anything that can reach the media could reach control, which breaks Private by construction.
- Multipeer Connectivity, Wi-Fi Aware, DeviceDiscoveryUI and a CloudKit relay: deprecated, unavailable on macOS, or too slow for commands.
- Network framework's newer Swift API over QUIC: it has no pre-shared keys, so it would need certificates and a way to trust them.
- A remote off until the person turns it on in Airlift on the Mac: public Macs would get no listener or key until asked. Not chosen: the remote should work with nothing to set up.
- A separate bundle ID for the iPhone app: it keeps a future App Store record separate but needs an explicit shared keychain group. One app ID makes the default group the shared one and suits a future iPhone player in the same app; pkg is unaffected either way.
- A play-pause toggle command: a remote with stale state would invert the person's intent.

## Open questions

None.
