import SwiftUI
import WidgetKit

// Poyraz Player ana ekran widget'ı: İzlemeye devam et (küçük, orta, büyük).
// Uygulama, ortak klasöre (App Group) widget.json ve küçük görseller yazar; widget yalnızca okur.

// MARK: - Veri

struct PPItem: Codable, Identifiable {
  let id: String
  let title: String
  let sub: String?
  let p: Double?
  let poster: String?
  let backdrop: String?
  let url: String
}

struct PPData: Codable {
  let title: String
  let empty: String
  let items: [PPItem]
}

enum Store {
  static var dir: URL? {
    guard let g = Bundle.main.object(forInfoDictionaryKey: "PPAppGroup") as? String,
          let u = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: g) else { return nil }
    return u.appendingPathComponent("widget", isDirectory: true)
  }

  static func load() -> PPData? {
    guard let d = dir, let data = try? Data(contentsOf: d.appendingPathComponent("widget.json")) else { return nil }
    return try? JSONDecoder().decode(PPData.self, from: data)
  }

  static func image(_ name: String?) -> UIImage? {
    guard let n = name, !n.isEmpty, !n.contains("/"), let d = dir else { return nil }
    return UIImage(contentsOfFile: d.appendingPathComponent(n).path)
  }
}

// Galeride görünen ad (uygulama dili widget.json'dan gelir; galeri telefonun dilini kullanır)
func galleryText(_ tr: String, _ en: String, _ de: String) -> String {
  let l = Locale.preferredLanguages.first?.prefix(2) ?? "tr"
  switch l {
  case "tr": return tr
  case "de": return de
  default: return en
  }
}

// MARK: - Zaman çizelgesi

struct Entry: TimelineEntry {
  let date: Date
  let data: PPData?
}

struct Provider: TimelineProvider {
  func placeholder(in context: Context) -> Entry { Entry(date: Date(), data: nil) }

  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
    completion(Entry(date: Date(), data: Store.load()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    // uygulama her güncellemede yeniler; bu yalnızca yedek
    let e = Entry(date: Date(), data: Store.load())
    completion(Timeline(entries: [e], policy: .after(Date().addingTimeInterval(3600))))
  }
}

// MARK: - Görünüm yardımcıları

let ppBg = Color(red: 11 / 255, green: 11 / 255, blue: 13 / 255)
let ppAccent = Color(red: 1, green: 201 / 255, blue: 143 / 255)
let ppMuted = Color.white.opacity(0.62)

extension View {
  /// iOS 17+: widget arka planı; öncesi: sıradan arka plan
  @ViewBuilder func ppBackground<B: View>(@ViewBuilder _ b: () -> B) -> some View {
    if #available(iOSApplicationExtension 17.0, *) {
      self.containerBackground(for: .widget) { b() }
    } else {
      self.background(b())
    }
  }
}

struct Bar: View {
  let p: Double
  var body: some View {
    GeometryReader { g in
      ZStack(alignment: .leading) {
        Capsule().fill(Color.white.opacity(0.22))
        Capsule().fill(Color.white).frame(width: max(3, g.size.width * CGFloat(min(max(p, 0), 1))))
      }
    }
    .frame(height: 3)
  }
}

struct Art: View {
  let name: String?
  var body: some View {
    ZStack {
      Color.white.opacity(0.08)
      if let img = Store.image(name) {
        Image(uiImage: img).resizable().scaledToFill()
      } else {
        Image(systemName: "film").font(.system(size: 18)).foregroundColor(ppMuted)
      }
    }
    .clipped()
  }
}

struct Header: View {
  let text: String
  var body: some View {
    HStack(spacing: 5) {
      Image(systemName: "play.circle.fill").font(.system(size: 12, weight: .semibold)).foregroundColor(ppAccent)
      Text(text).font(.system(size: 13, weight: .semibold)).foregroundColor(.white).lineLimit(1)
      Spacer(minLength: 0)
    }
  }
}

struct Empty: View {
  let data: PPData?
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Header(text: data?.title ?? galleryText("İzlemeye devam et", "Continue watching", "Weiterschauen"))
      Spacer(minLength: 0)
      Text(data?.empty ?? galleryText("Poyraz Player'ı açıp giriş yap.", "Open Poyraz Player and sign in.", "Öffne Poyraz Player und melde dich an."))
        .font(.system(size: 13)).foregroundColor(ppMuted).lineLimit(3)
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .widgetURL(URL(string: "poyrazplayer://open/home"))
  }
}

// MARK: - Boyutlar

struct SmallView: View {
  let item: PPItem
  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      Spacer(minLength: 0)
      Text(item.title).font(.system(size: 14, weight: .semibold)).foregroundColor(.white).lineLimit(2)
      if let s = item.sub, !s.isEmpty {
        Text(s).font(.system(size: 11, weight: .medium)).foregroundColor(Color.white.opacity(0.75)).lineLimit(1)
      }
      Bar(p: item.p ?? 0).padding(.top, 4)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    .widgetURL(URL(string: item.url))
  }
}

struct SmallBackground: View {
  let item: PPItem
  var body: some View {
    ZStack {
      ppBg
      if let img = Store.image(item.backdrop ?? item.poster) {
        Image(uiImage: img).resizable().scaledToFill()
      }
      LinearGradient(colors: [Color.black.opacity(0.05), Color.black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
    }
  }
}

struct MediumView: View {
  let data: PPData
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Header(text: data.title)
      HStack(alignment: .top, spacing: 10) {
        ForEach(data.items.prefix(2)) { it in
          Link(destination: URL(string: it.url) ?? URL(string: "poyrazplayer://open/home")!) {
            VStack(alignment: .leading, spacing: 5) {
              Art(name: it.backdrop ?? it.poster)
                .frame(maxWidth: .infinity)
                .frame(height: 72)
                .overlay(alignment: .bottom) { Bar(p: it.p ?? 0).padding(.horizontal, 7).padding(.bottom, 6) }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
              Text(it.title).font(.system(size: 12, weight: .semibold)).foregroundColor(.white).lineLimit(1)
            }
          }
        }
        if data.items.count < 2 { Spacer(minLength: 0).frame(maxWidth: .infinity) }
      }
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

struct LargeView: View {
  let data: PPData
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Header(text: data.title)
      ForEach(data.items.prefix(4)) { it in
        Link(destination: URL(string: it.url) ?? URL(string: "poyrazplayer://open/home")!) {
          HStack(spacing: 10) {
            Art(name: it.backdrop ?? it.poster)
              .frame(width: 104, height: 58)
              .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
              Text(it.title).font(.system(size: 14, weight: .semibold)).foregroundColor(.white).lineLimit(1)
              if let s = it.sub, !s.isEmpty {
                Text(s).font(.system(size: 12)).foregroundColor(ppMuted).lineLimit(1)
              }
              Bar(p: it.p ?? 0).padding(.top, 3)
            }
          }
        }
      }
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

struct WidgetView: View {
  @Environment(\.widgetFamily) var family
  let entry: Entry

  var body: some View {
    content.ppBackground { background }
  }

  @ViewBuilder var content: some View {
    if let d = entry.data, let first = d.items.first {
      switch family {
      case .systemSmall: SmallView(item: first)
      case .systemLarge: LargeView(data: d)
      default: MediumView(data: d)
      }
    } else {
      Empty(data: entry.data)
    }
  }

  @ViewBuilder var background: some View {
    if family == .systemSmall, let first = entry.data?.items.first {
      SmallBackground(item: first)
    } else {
      ppBg
    }
  }
}

// MARK: - Widget

struct ContinueWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "PoyrazContinue", provider: Provider()) { e in
      WidgetView(entry: e)
    }
    .configurationDisplayName(galleryText("İzlemeye devam et", "Continue watching", "Weiterschauen"))
    .description(galleryText("Kaldığın yerden devam et.", "Pick up where you left off.", "Mach dort weiter, wo du aufgehört hast."))
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}

@main
struct PoyrazWidgetBundle: WidgetBundle {
  var body: some Widget {
    ContinueWidget()
  }
}
