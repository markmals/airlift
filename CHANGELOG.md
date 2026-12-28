## 0.1.0 (2026-12-28)

### Features

#### Control playback from an iPhone

- Play, pause, scrub and skip 10 seconds from Airlift for iPhone
- Shows the title, time and length of what the Mac plays
- Trusts only your own devices, through a key in iCloud Keychain
- Mac builds embed a provisioning profile so they can use that key

#### Play local videos on AirPlay TVs that refuse files from a Mac

Open a video from the open panel, by dropping it on the window, or with Open With in Finder, then pick your TV in the player's AirPlay menu. Airlift serves the file over your local network and hands the TV its address, so Samsung TVs and other receivers that turn down media stored on a Mac play it, seeking included.

### Fixes

#### New app icon: a helicopter airlifting a screen

Airlift's icon is now an orange helicopter carrying a screen on a sling, in place of the gold aviator's wings. It fills the icon from top to bottom, so it no longer looks lost in empty space. In Dark mode it sits on the system's dark background, and in Clear and Tinted modes the window and play button stay visible.

#### Show when the TV stops playing a video

- When the TV gives up partway through a video, the Mac says so, and so does the iPhone remote, instead of both acting as if the video still plays
- Guards against a crash in macOS 27.4's player controls that could follow such a failure
