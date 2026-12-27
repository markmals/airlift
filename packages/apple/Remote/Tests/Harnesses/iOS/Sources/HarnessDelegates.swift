import RemoteFeature
import RemoteUIKit
import UIKit

/// UIKit owns the harness's lifecycle; the one window is a scene.
@main
final class HarnessAppDelegate: UIResponder, UIApplicationDelegate {}

/// The harness's composition root. It chooses fixture Macs explicitly; nothing here falls back
/// to, or ships with, the app's network and keychain services. A Fixture menu switches the
/// scenario, which starts a fresh remote; launching with `-Scenario <name>` starts with that one.
final class HarnessSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var model: RemoteModel?
    private var scenario =
        UserDefaults.standard.string(forKey: "Scenario").flatMap(Scenario.init(rawValue:))
        ?? .oneMac

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let scene = scene as? UIWindowScene else { return }
        window = UIWindow(windowScene: scene)
        show(scenario)
        window?.makeKeyAndVisible()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        model?.start()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        model?.stop()
    }

    private func show(_ scenario: Scenario) {
        model?.stop()
        self.scenario = scenario
        let macs = FixtureMacs(scenario: scenario)
        let model = RemoteModel(
            keyStore: macs,
            browser: macs,
            connector: macs,
            defaults: UserDefaults(suiteName: "RemoteHarness") ?? .standard
        )
        let remote = RemoteViewController(model: model) { output in
            print("The remote asked the shell to resolve \(output)")
        }
        remote.navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "Fixture",
            menu: UIMenu(
                children: Scenario.allCases.map { choice in
                    UIAction(title: choice.rawValue, state: choice == scenario ? .on : .off) {
                        [weak self] _ in self?.show(choice)
                    }
                }
            )
        )
        window?.rootViewController = UINavigationController(rootViewController: remote)
        self.model = model
        model.start()
    }
}
