#if os(iOS)
import RemoteDomain
import RemoteFeature
import UIKit

/// What the remote tells the person, in its panel, when it can't show playback controls: what is
/// happening, or what stands in the way and what to do about it.
@MainActor
enum SituationMessage {
    /// The message for `situation`, or nil when the remote shows controls or the list of Macs.
    static func configuration(
        for situation: RemoteSituation,
        openSettings: @escaping @MainActor () -> Void
    ) -> UIContentUnavailableConfiguration? {
        switch situation {
        case .searching:
            return loading("Looking for Your Mac")
        case .localNetworkDenied:
            var configuration = message(
                symbol: "network.slash",
                "Allow Local Network Access",
                "Airlift needs local network access to find your Mac. Turn on Local Network for Airlift in Settings."
            )
            configuration.button = .glass()
            configuration.button.baseForegroundColor = .label
            configuration.button.title = "Open Settings"
            configuration.buttonProperties.primaryAction = UIAction { _ in openSettings() }
            return configuration
        case .noKey:
            return message(
                symbol: "key.slash",
                "Waiting for Airlift’s Key",
                "Open Airlift on a Mac signed in to the same Apple Account, with iCloud Keychain turned on for both devices. The key reaches this iPhone through iCloud Keychain."
            )
        case .unverifiedOnly:
            return message(
                symbol: "lock.trianglebadge.exclamationmark",
                "Can’t Verify Airlift",
                "Airlift is running on this network on a Mac that uses another Apple Account, or iCloud Keychain hasn’t synced the key to this iPhone yet."
            )
        case .noAirlift:
            return message(
                symbol: "laptopcomputer.slash",
                "No Mac Found",
                "Open Airlift on your Mac, and check that this iPhone is on the same Wi-Fi network."
            )
        case .incompatible(.updateThisApp):
            return message(
                symbol: "arrow.down.app",
                "Update Airlift on This iPhone",
                "Airlift on your Mac is newer than this app, and they can’t work together until this app is updated."
            )
        case .incompatible:
            return message(
                symbol: "arrow.down.app",
                "Update Airlift on Your Mac",
                "This app is newer than Airlift on your Mac, and they can’t work together until the Mac is updated."
            )
        case .choosing:
            return nil
        case .connecting(let mac, afterDrop: false):
            return loading("Connecting to \(mac.name)")
        case .connecting(let mac, afterDrop: true):
            var configuration = loading("Reconnecting to \(mac.name)")
            configuration.secondaryText = "The connection to \(mac.name) dropped."
            configuration.secondaryTextProperties.font = .preferredFont(forTextStyle: .footnote)
            configuration.secondaryTextProperties.color = .tertiaryLabel
            return configuration
        case .connected(let mac, let playback):
            return message(for: playback, on: mac)
        }
    }

    private static func message(for playback: RemotePlayback, on mac: MacIdentity)
        -> UIContentUnavailableConfiguration?
    {
        switch playback {
        case .ready:
            return nil
        case .nothingOpen:
            return message(
                symbol: "play.rectangle",
                "Nothing Playing",
                "Open a video in Airlift on \(mac.name)."
            )
        case .preparing(let title):
            return loading("Getting \(title) Ready")
        case .failed(let title, let explanation):
            return message(
                symbol: "exclamationmark.triangle",
                title.map { "Airlift Couldn’t Play \($0)" } ?? "Airlift Couldn’t Play the Video",
                explanation
            )
        }
    }

    /// Work in progress: a spinner over a short, quiet, uppercase line.
    private static func loading(_ text: String) -> UIContentUnavailableConfiguration {
        var configuration = UIContentUnavailableConfiguration.loading()
        configuration.text = text.localizedUppercase
        configuration.textProperties.font = .preferredFont(forTextStyle: .subheadline)
            .withWeight(.semibold)
        configuration.textProperties.color = .secondaryLabel
        configuration.background = .clear()
        return configuration
    }

    /// Something in the way: a quiet symbol, what it is, and what to do about it.
    private static func message(symbol: String, _ text: String, _ secondaryText: String)
        -> UIContentUnavailableConfiguration
    {
        var configuration = UIContentUnavailableConfiguration.empty()
        configuration.image = UIImage(systemName: symbol)
        configuration.imageProperties.tintColor = .secondaryLabel
        configuration.imageProperties.preferredSymbolConfiguration = .init(
            pointSize: 36,
            weight: .light
        )
        configuration.text = text
        configuration.textProperties.font = .preferredFont(forTextStyle: .headline)
        configuration.secondaryText = secondaryText
        configuration.secondaryTextProperties.font = .preferredFont(forTextStyle: .footnote)
        configuration.secondaryTextProperties.color = .secondaryLabel
        configuration.background = .clear()
        return configuration
    }
}
#endif
