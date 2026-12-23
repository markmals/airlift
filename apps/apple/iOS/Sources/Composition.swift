import RemoteFeature
import RemoteServices
import RemoteUIKit
import UIKit

/// The composition root: the remote's services and the factory the window uses.
@MainActor
final class Composition {
    private let keyStore: any RemoteKeyStore
    private let browser: any MacBrowser
    private let connector: any MacConnector

    init(
        keyStore: any RemoteKeyStore = KeychainRemoteKeyStore(bundle: .main),
        browser: any MacBrowser = BonjourMacBrowser(),
        connector: any MacConnector = NetworkMacConnector()
    ) {
        self.keyStore = keyStore
        self.browser = browser
        self.connector = connector
    }

    func makeModel() -> RemoteModel {
        RemoteModel(keyStore: keyStore, browser: browser, connector: connector)
    }

    func makeRootViewController(for model: RemoteModel) -> UIViewController {
        let remote = RemoteViewController(model: model) { output in Self.resolve(output) }
        return UINavigationController(rootViewController: remote)
    }

    /// Carries out what the remote asks of the shell.
    static func resolve(_ output: RemoteOutput) {
        switch output {
        case .openSettings:
            guard let settings = URL(string: UIApplication.openSettingsURLString) else { return }
            UIApplication.shared.open(settings)
        }
    }
}
