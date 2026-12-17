import Flutter
import UIKit
import WidgetKit

/// Ana ekran widget'ı köprüsü: App Group klasörünü verir, widget'ları yeniler.
/// App Group kimliği Info.plist'teki PPAppGroup anahtarından okunur (derlemede eklenir).
public class PoyrazWidgetPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "poyraz_widget", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(PoyrazWidgetPlugin(), channel: ch)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "dir":
      guard let g = Bundle.main.object(forInfoDictionaryKey: "PPAppGroup") as? String,
            let u = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: g) else {
        result(nil)
        return
      }
      let d = u.appendingPathComponent("widget", isDirectory: true)
      try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
      result(d.path)
    case "reload":
      if #available(iOS 14.0, *) {
        WidgetCenter.shared.reloadAllTimelines()
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
