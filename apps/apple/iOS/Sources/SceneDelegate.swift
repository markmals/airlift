import RemoteFeature
import UIKit

/// The app's one window. The remote looks for Macs and holds its connections only while the scene
/// is in the foreground: iOS suspends the app soon after it leaves.
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var model: RemoteModel?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let scene = scene as? UIWindowScene,
            let composition = (UIApplication.shared.delegate as? AppDelegate)?.composition
        else { return }
        let model = composition.makeModel()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = composition.makeRootViewController(for: model)
        window.makeKeyAndVisible()
        self.window = window
        self.model = model
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        model?.start()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        model?.stop()
    }
}
