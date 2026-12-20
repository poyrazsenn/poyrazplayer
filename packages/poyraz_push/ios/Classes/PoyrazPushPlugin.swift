import Flutter
import UIKit
import UserNotifications

/// APNs köprüsü: izin ister, cihaz jetonunu Flutter'a verir, bildirime dokunulunca içeriği açtırır.
public class PoyrazPushPlugin: NSObject, FlutterPlugin, UNUserNotificationCenterDelegate {
  private var channel: FlutterMethodChannel?
  private var pending: FlutterResult?
  private var launchItem: [String: Any]?
  private var listening = false

  public static func register(with registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "poyraz_push", binaryMessenger: registrar.messenger())
    let inst = PoyrazPushPlugin()
    inst.channel = ch
    registrar.addMethodCallDelegate(inst, channel: ch)
    registrar.addApplicationDelegate(inst)
    UNUserNotificationCenter.current().delegate = inst
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "status":
      UNUserNotificationCenter.current().getNotificationSettings { s in
        let v: String
        switch s.authorizationStatus {
        case .authorized, .provisional, .ephemeral: v = "granted"
        case .denied: v = "denied"
        default: v = "unknown"
        }
        DispatchQueue.main.async { result(v) }
      }
    case "register":
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
        DispatchQueue.main.async {
          if !ok { result(nil); return }
          self.pending?(nil)
          self.pending = result
          UIApplication.shared.registerForRemoteNotifications()
        }
      }
    case "unregister":
      UIApplication.shared.unregisterForRemoteNotifications()
      result(nil)
    case "listen":
      // Dart hazır: uygulama bildirime dokunularak açıldıysa o içeriği ver
      listening = true
      let it = launchItem
      launchItem = nil
      result(it)
    case "icon":
      result(UIApplication.shared.alternateIconName)
    case "setIcon":
      // Destekçi paketi: alternatif uygulama simgesi (nil = varsayılan)
      guard UIApplication.shared.supportsAlternateIcons else { result(false); return }
      UIApplication.shared.setAlternateIconName(call.arguments as? String) { err in
        DispatchQueue.main.async { result(err == nil) }
      }
    case "kcGet":
      result(Self.kcRead())
    case "kcSet":
      Self.kcWrite(call.arguments as? String)
      result(nil)
    case "clearBadge":
      UIApplication.shared.applicationIconBadgeNumber = 0
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - APNs
  public func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
    pending?(hex)
    pending = nil
    channel?.invokeMethod("token", arguments: hex)
  }

  public func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
    pending?(FlutterError(code: "apns", message: error.localizedDescription, details: nil))
    pending = nil
  }

  // MARK: - Anahtarlık
  // Geçit kaydı anahtarlıkta da tutulur: uygulama silinip yeniden kurulunca eski kayıt bulunup silinsin
  // (yoksa eski kayıt da bildirim alır ve bildirim iki kez gelir).
  private static let kcQuery: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "poyraz.push",
    kSecAttrAccount as String: "gateway",
  ]

  static func kcRead() -> String? {
    var q = kcQuery
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var out: AnyObject?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
    return String(data: d, encoding: .utf8)
  }

  static func kcWrite(_ v: String?) {
    SecItemDelete(kcQuery as CFDictionary)
    guard let v = v, let d = v.data(using: .utf8) else { return }
    var q = kcQuery
    q[kSecValueData as String] = d
    q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    SecItemAdd(q as CFDictionary, nil)
  }

  // MARK: - Bildirimler
  public func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                     withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    // Uygulama açıkken de üstte göster
    if #available(iOS 14.0, *) {
      completionHandler([.banner, .list, .sound])
    } else {
      completionHandler([.alert, .sound])
    }
    channel?.invokeMethod("received", arguments: nil)
  }

  public func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                     withCompletionHandler completionHandler: @escaping () -> Void) {
    var it: [String: Any] = [:]
    for (k, v) in response.notification.request.content.userInfo {
      if let k = k as? String, k != "aps" { it[k] = v }
    }
    if listening {
      channel?.invokeMethod("open", arguments: it)
    } else {
      launchItem = it
    }
    completionHandler()
  }
}
