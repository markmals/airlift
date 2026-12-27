---
default: patch
---

# Show when the TV stops playing a video

- When the TV gives up partway through a video, the Mac says so, and so does the iPhone remote, instead of both acting as if the video still plays
- Guards against a crash in macOS 27.4's player controls that could follow such a failure
