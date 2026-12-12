import Flutter
import UIKit
import live_card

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
      if !LiveCardPlugin.received(context.url) { LinksBridge.shared.received(context.url) }
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  // A geo: link (a place from a map app, lib/core/shared_place.dart) while the app runs or is suspended.
  // A tapped Live Activity (staseis://live, live_card) opens what it follows.
  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    let ours = URLContexts.filter { LiveCardPlugin.received($0.url) || LinksBridge.shared.received($0.url) }
    if ours.count < URLContexts.count { super.scene(scene, openURLContexts: URLContexts.subtracting(ours)) }
  }

  override func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    LinksBridge.shared.received(userActivity)
    super.scene(scene, continue: userActivity)
  }
}
