import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  // #65: a Universal Link (staseis.gr) comes to the scene: with its connection options when it starts the app,
  // as a user activity when the app runs or is suspended. Flutter's own deep linking is off (Info.plist).
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions
  ) {
    for activity in connectionOptions.userActivities {
      LinksBridge.shared.received(activity)
    }
    for context in connectionOptions.urlContexts {
      LinksBridge.shared.received(context.url)
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  // A geo: link (a place from a map app, lib/core/shared_place.dart) while the app runs or is suspended.
  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    let geo = URLContexts.filter { LinksBridge.shared.received($0.url) }
    if geo.count < URLContexts.count { super.scene(scene, openURLContexts: URLContexts.subtracting(geo)) }
  }

  override func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    LinksBridge.shared.received(userActivity)
    super.scene(scene, continue: userActivity)
  }
}
