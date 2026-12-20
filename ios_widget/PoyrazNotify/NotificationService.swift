import UserNotifications

/// Bildirimdeki afiş: geçit yalnızca image.tmdb.org adresine izin verir; burada da yeniden denetlenir.
/// İndirilemezse bildirim afişsiz gösterilir.
final class NotificationService: UNNotificationServiceExtension {
  private var handler: ((UNNotificationContent) -> Void)?
  private var content: UNMutableNotificationContent?

  override func didReceive(_ request: UNNotificationRequest, withContentHandler h: @escaping (UNNotificationContent) -> Void) {
    handler = h
    content = request.content.mutableCopy() as? UNMutableNotificationContent
    guard let c = content,
          let s = request.content.userInfo["image"] as? String,
          let u = URL(string: s), u.scheme == "https", u.host == "image.tmdb.org" else {
      finish()
      return
    }
    let task = URLSession.shared.downloadTask(with: u) { [weak self] loc, resp, _ in
      defer { self?.finish() }
      guard let loc = loc, (resp as? HTTPURLResponse)?.statusCode == 200 else { return }
      let ext = u.pathExtension.isEmpty ? "jpg" : u.pathExtension
      let dst = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
      do {
        try FileManager.default.moveItem(at: loc, to: dst)
        c.attachments = [try UNNotificationAttachment(identifier: "poster", url: dst)]
      } catch {}
    }
    task.resume()
  }

  override func serviceExtensionTimeWillExpire() {
    finish()
  }

  private func finish() {
    guard let h = handler else { return }
    handler = nil
    h(content ?? UNMutableNotificationContent())
  }
}
