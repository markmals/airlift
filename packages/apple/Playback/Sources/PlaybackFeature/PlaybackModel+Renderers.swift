import AVFoundation
import PlaybackDomain

/// Finding DLNA renderers and moving the open video between this Mac and one of them.
extension PlaybackModel {
    /// Searches the local network for renderers. A newer search supersedes one still running.
    public func findRenderers() {
        isSearchingForRenderers = true
        latestSearch.run { [mediaRenderers] in
            try await mediaRenderers.search()
        } completion: { [weak self] result in
            self?.finishSearch(result)
        }
    }

    /// Plays the open video at `destination`, from where it is now, playing or paused as it is.
    ///
    /// A renderer is handed the published URL and told to seek, and this Mac's player pauses;
    /// from then on the transport operations drive the renderer. Coming back to this Mac stops
    /// the renderer and resumes here at its time. Moving to a renderer does nothing unless the
    /// video is ready.
    public func play(on destination: PlaybackDestination) {
        guard destination != self.destination else { return }
        switch destination {
        case .mac:
            returnToMac(stoppingRenderer: true, resuming: session?.isPlaying ?? false)
        case .renderer(let renderer):
            guard status == .ready else { return }
            handOver(to: renderer)
        }
    }

    /// Stops the renderer playing the video, for quitting, which otherwise leaves it playing what
    /// it buffered. Brings playback back to this Mac, paused, and returns once the renderer has
    /// been told to stop, or after `limit`, so a TV that doesn't answer can't hold up quitting.
    public func stopRenderer(within limit: Duration) async {
        if case .renderer = destination {
            returnToMac(stoppingRenderer: true, resuming: false)
        }
        guard let stop = pendingStop?.task else { return }
        let deadline = Task {
            try await Task.sleep(for: limit)
            stop.cancel()
        }
        await stop.value
        deadline.cancel()
    }

    func startSession(on renderer: MediaRenderer, at position: TimeInterval, playing: Bool) {
        guard let publishedURL, let title else { return }
        session = RendererSession(
            renderer: renderer,
            media: publishedURL,
            title: title,
            at: position,
            playing: playing,
            after: pendingStop?.renderer == renderer ? pendingStop?.task : nil,
            renderers: mediaRenderers,
            pollInterval: rendererPollInterval
        ) { [weak self] change in
            self?.sessionChanged(change)
        }
    }

    private func finishSearch(_ result: Result<[MediaRenderer], any Error>) {
        isSearchingForRenderers = false
        switch result {
        case .success(var found):
            if case .renderer(let current) = destination, !found.contains(current) {
                found.append(current)
            }
            renderers = found
            rendererSearchFailure = nil
        case .failure(let error):
            rendererSearchFailure = error.localizedDescription
        }
    }

    /// Ends the session, keeping its stop for the next session on the same renderer to wait for.
    func endSession(stoppingRenderer: Bool) {
        guard let session else { return }
        session.end(stoppingRenderer: stoppingRenderer)
        if let stopping = session.stopping { pendingStop = (session.renderer, stopping) }
        self.session = nil
    }

    private func handOver(to renderer: MediaRenderer) {
        let position = currentTime
        let playing = session?.isPlaying ?? (player.rate != 0)
        endSession(stoppingRenderer: true)
        player.pause()
        rendererFailure = nil
        destination = .renderer(renderer)
        transport = nil
        startSession(on: renderer, at: position, playing: playing)
    }

    /// Moves playback back to this Mac's player, at the renderer's time when the video is ready.
    private func returnToMac(stoppingRenderer: Bool, resuming: Bool) {
        let position = currentTime
        endSession(stoppingRenderer: stoppingRenderer)
        rendererFailure = nil
        destination = .mac
        guard status == .ready else { return }
        // The Mac's player kept its failures to itself while the renderer played; an item that
        // failed meanwhile, or that the player dropped for failing, can't take over.
        guard let item = player.currentItem, item.status != .failed else {
            let message = player.currentItem?.error?.localizedDescription
            status = .failed(message ?? "The video couldn’t be played.")
            transport = nil
            return
        }
        seeker.seek(to: position)
        if resuming { player.play() }
        transport = player.currentTransport
    }

    private func sessionChanged(_ change: RendererSession.Change) {
        switch change {
        case .transport(let transport):
            self.transport = transport
        case .refused(let message):
            rendererFailure = message
        case .ended:
            returnToMac(stoppingRenderer: false, resuming: false)
        case .failed(let message):
            returnToMac(stoppingRenderer: false, resuming: false)
            rendererFailure = message
        }
    }
}
