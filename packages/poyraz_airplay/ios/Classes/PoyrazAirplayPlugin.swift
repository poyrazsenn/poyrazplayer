import AVFoundation
import AVKit
import Flutter
import UIKit

/// AirPlay: mpv görüntüyü televizyona gönderemez. Televizyon seçilince sunucunun HLS akışını AVPlayer oynatır;
/// Apple TV akışı sunucudan kendisi çeker, telefon kumanda olur.
public class PoyrazAirplayPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var sink: FlutterEventSink?
  private var player: AVPlayer?
  private var watch: [NSKeyValueObservation] = []
  private var ticker: Any?
  private var ends: [NSObjectProtocol] = []
  private var wantSub = false
  private var startAt = CMTime.zero
  private var opened = false

  public static func register(with r: FlutterPluginRegistrar) {
    let p = PoyrazAirplayPlugin()
    r.addMethodCallDelegate(p, channel: FlutterMethodChannel(name: "poyraz_airplay", binaryMessenger: r.messenger()))
    FlutterEventChannel(name: "poyraz_airplay/events", binaryMessenger: r.messenger()).setStreamHandler(p)
    r.register(PickerFactory(), withId: "poyraz_airplay/button")
    NotificationCenter.default.addObserver(p, selector: #selector(routeChanged), name: AVAudioSession.routeChangeNotification, object: nil)
  }

  // MARK: olaylar
  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    sendRoute()
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  private func send(_ m: [String: Any]) {
    DispatchQueue.main.async { self.sink?(m) }
  }

  @objc private func routeChanged(_ n: Notification) { sendRoute() }

  private func sendRoute() {
    let o = AVAudioSession.sharedInstance().currentRoute.outputs.first { $0.portType == .airPlay }
    send(["type": "route", "on": o != nil, "name": o?.portName ?? ""])
  }

  private func sendState() {
    guard let p = player, let i = p.currentItem else { return }
    let d = i.duration.seconds, t = p.currentTime().seconds
    // açıldı: kare geldi, oynuyor ve istenen yerde
    if !opened, i.status == .readyToPlay, p.timeControlStatus == .playing, t > startAt.seconds - 2 { opened = true }
    send([
      "type": "state", "pos": t.isFinite ? Int(t * 1000) : 0, "dur": d.isFinite ? Int(d * 1000) : 0,
      "playing": p.timeControlStatus != .paused, "buffering": p.timeControlStatus == .waitingToPlayAtSpecifiedRate,
      "external": p.isExternalPlaybackActive, "ready": opened, "w": Int(i.presentationSize.width), "h": Int(i.presentationSize.height),
    ])
  }

  // MARK: komutlar
  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let a = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "start":
      guard let s = a["url"] as? String, let u = URL(string: s) else { return result(false) }
      start(u, at: a["pos"] as? Int ?? 0, sub: a["sub"] as? Bool ?? false)
      result(true)
    case "play":
      player?.play()
      result(nil)
    case "pause":
      player?.pause()
      result(nil)
    case "seek":
      let t = CMTime(value: CMTimeValue(a["pos"] as? Int ?? 0), timescale: 1000)
      guard let p = player else { return result(false) }
      p.seek(to: t, toleranceBefore: CMTime(value: 1, timescale: 2), toleranceAfter: CMTime(value: 1, timescale: 2)) { [weak self] ok in
        self?.sendState()
        result(ok)
      }
    case "stop":
      let t = player?.currentTime().seconds ?? 0
      stop()
      result(t.isFinite ? Int(t * 1000) : 0)
    case "why": // açılmadıysa nerede takıldı
      let i = player?.currentItem
      let r = i?.loadedTimeRanges.map { "\(Int($0.timeRangeValue.start.seconds))-\(Int($0.timeRangeValue.end.seconds))" }.joined(separator: ",") ?? ""
      let l = i?.accessLog()?.events.last
      let e = i?.errorLog()?.events.map { "\($0.errorStatusCode) \($0.errorComment ?? "")" }.joined(separator: "; ") ?? ""
      result("durum \(i?.status.rawValue ?? -1) hız \(player?.timeControlStatus.rawValue ?? -1) \(player?.reasonForWaitingToPlay?.rawValue ?? "") konum \(Int(player?.currentTime().seconds ?? -1)) yüklü [\(r)] istek \(l?.numberOfMediaRequests ?? 0) \(l?.numberOfBytesTransferred ?? 0) B, \(e)")
    case "info": // deneme: akışta ne var
      guard let i = player?.currentItem else { return result([:]) }
      let leg = i.asset.mediaSelectionGroup(forMediaCharacteristic: .legible)
      var codecs: [String] = []
      for t in i.tracks { for d in t.assetTrack?.formatDescriptions ?? [] { codecs.append(fourCC(CMFormatDescriptionGetMediaSubType(d as! CMFormatDescription))) } }
      result([
        "subs": leg?.options.map { $0.displayName } ?? [],
        "sub": leg.flatMap { i.currentMediaSelection.selectedMediaOption(in: $0)?.displayName } ?? "",
        "codecs": codecs,
      ])
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func fourCC(_ c: FourCharCode) -> String {
    String((0..<4).map { Character(UnicodeScalar(UInt8((c >> (24 - 8 * UInt32($0))) & 255))) })
  }

  private func start(_ url: URL, at ms: Int, sub: Bool) {
    let item = AVPlayerItem(url: url)
    opened = false
    wantSub = sub
    startAt = CMTime(value: CMTimeValue(ms), timescale: 1000)
    clearItem()
    // Apple: gönderirken oynatıcıyı yenileme, içindekini değiştir; yoksa televizyon bağlantıyı bırakabiliyor
    let p = player ?? AVPlayer()
    if player == nil {
      p.allowsExternalPlayback = true
      p.usesExternalPlaybackWhileExternalScreenIsActive = true
      p.appliesMediaSelectionCriteriaAutomatically = false
      player = p
      ticker = p.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 2), queue: .main) { [weak self] _ in self?.sendState() }
    }
    let s = AVAudioSession.sharedInstance()
    if s.category != .playback { try? s.setCategory(.playback, mode: .moviePlayback) }
    try? s.setActive(true)
    watch = [
      item.observe(\.status) { [weak self] i, _ in DispatchQueue.main.async { self?.statusChanged(i) } },
      p.observe(\.isExternalPlaybackActive) { [weak self] _, _ in DispatchQueue.main.async { self?.sendState() } },
      p.observe(\.timeControlStatus) { [weak self] _, _ in DispatchQueue.main.async { self?.sendState() } },
    ]
    let c = NotificationCenter.default
    ends = [
      c.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in self?.send(["type": "ended"]) },
      c.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] n in
        self?.failed(n.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error, item)
      },
    ]
    // kaldığın yer baştan söylenir: yoksa sunucudan önce filmin başı, sonra orası istenir ve paketleme yeniden başlar
    if ms > 0 { item.seek(to: startAt, toleranceBefore: .zero, toleranceAfter: .zero, completionHandler: nil) }
    p.replaceCurrentItem(with: item)
    p.play()
  }

  private func statusChanged(_ i: AVPlayerItem) {
    guard let p = player, p.currentItem === i, !opened else { return }
    if i.status == .failed { return failed(i.error, i) }
    guard i.status == .readyToPlay else { return }
    if let g = i.asset.mediaSelectionGroup(forMediaCharacteristic: .legible) {
      i.select(wantSub ? g.options.first { !$0.hasMediaCharacteristic(.containsOnlyForcedSubtitles) } ?? g.options.first : nil, in: g)
    }
    p.play()
    sendState()
  }

  private func failed(_ e: Error?, _ i: AVPlayerItem) {
    let n = e as NSError?
    let log = i.errorLog()?.events.last
    send(["type": "error", "msg": "\(n?.domain ?? "") \(n?.code ?? 0) \(n?.localizedDescription ?? "") · \(log?.errorStatusCode ?? 0) \(log?.errorComment ?? "")"])
  }

  private func clearItem() {
    watch.forEach { $0.invalidate() }
    watch = []
    ends.forEach { NotificationCenter.default.removeObserver($0) }
    ends = []
  }

  private func stop() {
    clearItem()
    if let t = ticker { player?.removeTimeObserver(t) }
    ticker = nil
    player?.pause()
    player?.replaceCurrentItem(with: nil)
    player = nil
    opened = false
  }
}

// MARK: sistemin cihaz seçicisi
private class PickerFactory: NSObject, FlutterPlatformViewFactory {
  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView { PickerView(frame) }
}

private class PickerView: NSObject, FlutterPlatformView, AVRoutePickerViewDelegate {
  private let v: AVRoutePickerView
  init(_ f: CGRect) {
    v = AVRoutePickerView(frame: f)
    super.init()
    v.prioritizesVideoDevices = true
    v.tintColor = .white
    v.activeTintColor = UIColor(red: 1, green: 0.79, blue: 0.56, alpha: 1)
    v.backgroundColor = .clear
    v.delegate = self
  }

  func view() -> UIView { v }

  // liste film için hazırlansın: televizyonlar öne gelir, seçim telefonun öbür seslerine karışmaz
  func routePickerViewWillBeginPresentingRoutes(_ routePickerView: AVRoutePickerView) {
    try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, policy: .longFormVideo)
  }
}
