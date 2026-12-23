import SwiftUI
import UniformTypeIdentifiers

struct PlayerScreen: View {
    @Bindable var playback: PlaybackModel

    var body: some View {
        content
            .frame(minWidth: 640, minHeight: 360)
            .overlay(alignment: .bottom) {
                if let failure = playback.failure {
                    Text(failure)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .glassEffect()
                        .padding(.bottom, 24)
                }
            }
            .navigationTitle(playback.title ?? "Airlift")
            .fileImporter(isPresented: $playback.isChoosingFile, allowedContentTypes: [.movie]) {
                result in
                switch result {
                case .success(let fileURL): playback.open(fileURL)
                case .failure(let error): playback.reportOpenFailure(error)
                }
            }
            .dropDestination(for: URL.self) { fileURLs, _ in
                guard let fileURL = fileURLs.first else { return false }
                playback.open(fileURL)
                return true
            }
    }

    @ViewBuilder
    private var content: some View {
        if playback.title == nil {
            ContentUnavailableView {
                Label("Open a Video", systemImage: "airplay.video")
            } description: {
                Text(
                    "Drop a video here or choose File > Open. Airlift serves it over your network, so AirPlay TVs that won't take a file from your Mac can play it."
                )
            } actions: {
                Button("Open Video…") { playback.isChoosingFile = true }
            }
        } else {
            PlayerView(player: playback.player)
        }
    }
}
