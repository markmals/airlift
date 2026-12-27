---
id: guide.iphone-remote
title: Controlling Airlift From an iPhone
---

# Controlling Airlift From an iPhone

## What it does

Airlift for iPhone is a remote for the video Airlift plays on your Mac. It shows the open video's title, whether it is playing, its current time and its length, and lets you play, pause, scrub to any point, and skip back or forward 10 seconds. The Mac stays the player: the iPhone sends commands to Airlift on the Mac, and the Mac's player moves the TV, exactly as if you had used its own controls. The iPhone plays nothing.

The iPhone and the Mac trust each other through a key Airlift keeps in your iCloud Keychain, so only your own devices can control playback. Anyone else on the same Wi-Fi, such as a host's devices on a rental's network, can't control your video or see what it is. The rules the remote follows are in [AGENTS.md](../AGENTS.md), under "The remote".

## How to use it

You need:

- The iPhone app, installed from pkg (pkg.malstrom.me). It is available to pkg administrators only and needs iOS 27.
- Airlift on a Mac signed in to the same Apple Account as the iPhone, with iCloud Keychain turned on for both (System Settings or Settings, then your name, then iCloud, then Passwords and Keychain).
- The iPhone on the same Wi-Fi network as the Mac.

Then:

1. Open Airlift on the Mac. It creates the remote key the first time, and iCloud Keychain carries it to your iPhone. That can take a few minutes the very first time.
2. Open Airlift on the iPhone. The first time, iOS asks whether Airlift may find devices on your local network: allow it.
3. The iPhone finds your Mac and shows what Airlift is playing. With several of your Macs running Airlift, choose the one to control; the iPhone picks that Mac first next time, and you can switch to another at any time.
4. Play, pause, scrub, or skip back or forward 10 seconds. The controls work while Airlift has a video ready; otherwise the iPhone says that nothing is open, that the video is getting ready, or why Airlift couldn't play it.

The iPhone keeps up with changes made on the Mac, so a pause or seek in Airlift's own controls shows up on the iPhone within a moment.

## Worked example

Airlift on the Mac is playing "Dig - S01E02" on the TV, and you open Airlift on the iPhone → the iPhone shows Dig - S01E02, playing, 12:04 of 51:30. You skip back 10 seconds → the Mac's player and the TV jump to 11:54, and the iPhone shows 11:54.

## Limits and edge cases

- The iPhone app works only while it is open. When you switch away or lock the iPhone, it disconnects; when you come back, it reconnects by itself.
- If you pause or seek with the TV's own remote, the iPhone shows it only if the TV reports the change back to the Mac. Some TVs don't, and the iPhone then shows what the Mac believes until the next change the Mac sees.
- The iPhone tells you when something stands in the way:
  - Local network access is off: turn on Local Network for Airlift in the iPhone's Settings, under Privacy & Security.
  - The key hasn't reached the iPhone: open Airlift on a Mac signed in to the same Apple Account with iCloud Keychain on, then wait for iCloud Keychain to sync.
  - It found Airlift but couldn't verify it: that Mac uses another Apple Account, or iCloud Keychain hasn't synced the key yet.
  - No Airlift is on the network: open Airlift on the Mac, and check that the iPhone and the Mac are on the same Wi-Fi.
  - The Mac's Airlift and the iPhone app can't talk to each other: update whichever one the iPhone names.
  - The connection dropped: the iPhone reconnects by itself while it is open.
- Airlift on the Mac accepts the remote only in builds signed with Airlift's team, which every release is. A Mac build signed to run locally, such as `mise run build`, plays to the TV as usual but doesn't accept the remote; `mise run logs` says why.
- The remote doesn't open videos, change the volume, or choose the AirPlay receiver: do those on the Mac.
