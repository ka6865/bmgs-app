import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var pushChannel: FlutterMethodChannel?
  private var pendingTokenResults: [FlutterResult] = []
  // 콜드 스타트에서는 Dart가 준비되기 전에 탭이 도착하므로 꺼낼 때까지 보관한다.
  private var tappedPostId: Int?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BgmsPush") else { return }
    let channel = FlutterMethodChannel(name: "kr.bgms.app/push", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      switch call.method {
      case "register":
        self.pendingTokenResults.append(result)
        UIApplication.shared.registerForRemoteNotifications()
      case "takeTappedPostId":
        result(self.tappedPostId)
        self.tappedPostId = nil
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    pushChannel = channel
  }

  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    finishTokenRequests(deviceToken.map { String(format: "%02x", $0) }.joined())
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    finishTokenRequests(
      FlutterError(code: "register_failed", message: error.localizedDescription, details: nil))
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
  }

  private func finishTokenRequests(_ value: Any) {
    let results = pendingTokenResults
    pendingTokenResults = []
    results.forEach { $0(value) }
  }

  /// 서버 푸시에만 post_id가 있다. 로컬 알림은 기존 플러그인이 처리하도록 넘긴다.
  private static func postId(_ notification: UNNotification) -> Int? {
    let value = notification.request.content.userInfo["post_id"]
    return (value as? NSNumber)?.intValue ?? (value as? String).flatMap { Int($0) }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if Self.postId(notification) != nil {
      if #available(iOS 14.0, *) {
        completionHandler([.banner, .list, .sound])
      } else {
        completionHandler([.alert, .sound])
      }
      return
    }
    super.userNotificationCenter(
      center, willPresent: notification, withCompletionHandler: completionHandler)
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if let postId = Self.postId(response.notification) {
      tappedPostId = postId
      pushChannel?.invokeMethod("tapped", arguments: nil)
      completionHandler()
      return
    }
    super.userNotificationCenter(
      center, didReceive: response, withCompletionHandler: completionHandler)
  }
}
