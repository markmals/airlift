---
id: guide.dlna-tvs
title: Playing on a TV Without AirPlay
---

# Playing on a TV Without AirPlay

## What it does

Plenty of TVs without AirPlay, among them many of LG's webOS TVs from 2018 and earlier, play video over DLNA: another device tells the TV the address of a video, and the TV fetches it and plays it itself. Airlift gives the TV the same address it gives AirPlay TVs, on its own server on your Mac.

The TV menu at the right end of the player window's title bar lists the DLNA TVs on your network. When you choose one, the TV plays the open video from where you were, playing or paused as it was, and the window becomes the TV's remote: play, pause, skip back or forward 10 seconds, scrub, and see the time. The iPhone remote controls the TV the same way. Changes you make with the TV's own remote show up in Airlift within a second or two.

AirPlay TVs stay in the AirPlay menu in the player's controls. The rules Airlift follows with DLNA TVs are in [AGENTS.md](../AGENTS.md), under "DLNA renderers".

## How to use it

1. Open a video in Airlift.
2. Click the TV button at the right end of the title bar. Airlift looks for TVs each time you open the menu, and a TV it finds appears while the menu is open.
3. Choose the TV. The window says "Connecting to" the TV while it loads the video, then "Playing on" it.
4. To watch on the Mac again, choose This Mac in the same menu, or click Play on This Mac. The TV stops, and the Mac carries on from where the TV was.

Opening another video while a TV plays sends the new one to the same TV. Keep the Mac awake and Airlift open while you watch, because the TV reads the file from Airlift the whole time.

If you leave the TV's player with its own remote (Back or Home, say), Airlift takes the video back to the Mac, paused where the TV stopped.

## What the menu and messages mean

| You see                                                                    | It means                                                                                                                                                                                         |
| -------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Searching for TVs…                                                         | Airlift is asking the network. It takes a few seconds.                                                                                                                                           |
| No TVs Found                                                               | No DLNA TV answered. Check that the TV is on and on the same network as the Mac. Some TVs answer only once a setting for DLNA, media sharing or screen sharing is turned on.                     |
| A message about Local Network access                                       | macOS stopped Airlift from looking. Turn Airlift on in System Settings > Privacy & Security > Local Network.                                                                                     |
| A TV listed but dimmed                                                     | No video is ready yet. Open one first.                                                                                                                                                           |
| "… didn’t start playing the video. It may not support the video’s format." | The TV took the address but never started playing, usually because it can't decode the file. H.264 video in an MP4 file plays on the most TVs. Airlift plays the video on the Mac again, paused. |
| "Airlift lost touch with …"                                                | The TV stopped answering for a few seconds, because it was turned off or the network dropped. Airlift plays the video on the Mac again, paused where the TV was.                                 |
| Any other message at the bottom of the window while a TV plays             | The TV turned down a command, such as a seek, and gave this reason. The video stays on the TV; try again or use the TV's own remote.                                                             |

Airlift sends the TV the video file as it is. Whether the TV shows subtitles stored in the file is up to the TV.
