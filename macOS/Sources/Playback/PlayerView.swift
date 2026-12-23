import AVKit
import SwiftUI

/// AVKit's player view: its floating controls include the AirPlay button, and it shows which
/// device the video is playing on while AirPlay is active.
struct PlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .floating
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        view.player = player
    }
}
