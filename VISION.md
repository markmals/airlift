---
title: A Vision for Airlift
updated: 2026-12-30
---

# A Vision for Airlift

## Introduction

Airlift is a Mac app for people who keep video files on their Mac and watch them on a TV over AirPlay. Samsung TVs, and other TVs running Apple's licensed AirPlay receiver, refuse any video stored on the sending Mac: QuickTime shows a crossed-out play button, even for a file the TV could decode. The same receivers play video they can fetch from a web address. Airlift closes that gap by serving the file over the local network and handing the receiver its address, so a TV that refuses local files plays them anyway. TVs without AirPlay that play network video over DLNA get the same address.

## Goals

- Any video the Mac can play reaches any AirPlay receiver that plays network video, or any TV without AirPlay that plays it over DLNA, without converting the file.
- Playing a file through Airlift feels like playing it in QuickTime: open it, pick the TV, watch, seek.
- When a video doesn't reach the TV, the person can see why: no network, a server that didn't start, or a receiver that never asked for the file.
- The Mac shares nothing beyond the file the person opened.
- From their iPhone, the person can play, pause and seek what the Mac is playing, and nobody else on the network can.

## Minimum viable product

A person opens a local video in Airlift (from the open panel, by dropping it on the window, or with Open With in Finder), picks a Samsung TV in the player's AirPlay menu, and the TV plays the file and follows seeks, while the Mac serves only that file at an unguessable address.

## Design principles

- **Serve, don't convert.** The TV receives the original file over HTTP with byte ranges. Transcoding would add waiting and lose quality; it is worth considering only for a format the TV itself can't decode.
- **Native Mac app first.** The player is AVKit's, the window and menus are AppKit's, and AirPlay is the system's own picker, so Airlift behaves like the Mac's other media apps and needs no AirPlay protocol of its own. DLNA, which macOS doesn't offer, is the one protocol Airlift speaks itself, and only as a remote control: it tells a TV what to fetch and never runs a DLNA media server.
- **Private by construction.** The server serves only published files under random tokens and lists nothing, so another device on the network learns nothing it wasn't handed. A convenience that widens what the server exposes, such as a browsable library, loses to this principle.

## Beyond the minimum

- A queue or playlist that plays several files in a row on the TV, beyond the minimum because one file at a time already solves the refusal.
- Subtitles from text tracks or sidecar files sent in a form a receiver's web player understands, beyond the minimum because playback works without them.
- An iPhone or iPad version for files in the Files app, beyond the minimum because the problem Airlift was made for is on the Mac.

## Non-goals

- Implementing the AirPlay protocol — the system's AirPlay sender already pairs, encrypts and hands off URLs, and a second implementation would fall behind Apple's.
- A media library or server for other apps — Plex and Jellyfin already do that, and a library would contradict serving only what the person opened.
- Streaming to devices outside the local network — the TV and the Mac share a network in every case Airlift exists for, and a public address would expose the Mac.

## Revision history

| Date       | Change                                     | Related proposal                                 |
| ---------- | ------------------------------------------ | ------------------------------------------------ |
| 2026-12-22 | Created this vision.                       | N/A                                              |
| 2026-12-27 | Added controlling playback from an iPhone. | [proposal.0001](proposals/0001-iphone-remote.md) |
| 2026-12-30 | Added playing on DLNA TVs without AirPlay. | N/A                                              |
