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
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  override func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    LinksBridge.shared.received(userActivity)
    super.scene(scene, continue: userActivity)
  }
}
