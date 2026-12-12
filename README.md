<p align="center">
  <img src="docs/banner.png" alt="Poyraz Player" width="100%">
</p>

<p align="center">
  <a href="https://apps.apple.com/app/id6846407249"><img src="https://img.shields.io/badge/App%20Store-3.0.1-FFC98F?logo=appstore&logoColor=white&labelColor=1C1C21" alt="App Store"></a>
  <img src="https://img.shields.io/badge/iOS-15%2B-F5F5F7?labelColor=1C1C21" alt="iOS 15+">
  <img src="https://img.shields.io/badge/iPhone%20%C2%B7%20iPad-destekli-F5F5F7?labelColor=1C1C21" alt="iPhone ve iPad">
  <img src="https://img.shields.io/badge/Flutter-3-54C5F8?labelColor=1C1C21" alt="Flutter">
  <a href="LICENSE"><img src="https://img.shields.io/badge/lisans-AGPL--3.0-9C9CA6?labelColor=1C1C21" alt="AGPL-3.0"></a>
</p>

**Poyraz Player**, kendi [Jellyfin](https://jellyfin.org) sunucundaki film ve dizileri iPhone ve iPad'de izlemek için yazılmış bir uygulama. Sade, iOS'a özgü bir arayüzü, mpv tabanlı güçlü bir oynatıcısı ve çevrimdışı izleme desteği var. [Seerr](https://github.com/seerr-team/seerr) bağlıysa sunucunda olmayanı uygulamanın içinden isteyebilirsin.

> Jellyfin'in resmi uygulaması değildir; Jellyfin ekibiyle bağlantısı yoktur.

<p align="center">
  <img src="docs/features.png" alt="Özellikler" width="100%">
</p>

## Özellikler

### 🎬 Oynatıcı
- **mpv tabanlı** ([media_kit](https://github.com/media-kit/media-kit)): neredeyse her biçimi doğrudan oynatır, sunucuda dönüştürme gerektirmez
- **Cam kontroller**: üstte Görüntü · Ses ve altyazı · Bölümler kapsülü, ortada büyük oynat, 10 sn ileri/geri
- **Ses ve altyazı menüsü**: iki sütun; ses dili, hız, **gece modu** · altyazı, zamanlama (± 0,25 sn), altyazı arama ve indirme
- **Görüntü paneli**: ekran parlaklığı, parlaklık/kontrast/doygunluk/gama ayarı; karanlık sahneler için
- Sol tarafta yukarı/aşağı kaydırarak **parlaklık**
- **Bölümler şeridi**: dizilerde oynatıcıdan çıkmadan sezon ve bölüm seç
- **Giriş/jenerik atlama**, sonraki bölüme geri sayımla geçiş, kaldığın yerden devam
- Altyazı görünümü: boyut, renk, arka plan, konum

### 🏠 Ana sayfa ve keşif
- Büyük **vitrin**, İzlemeye devam et, Listem, kütüphanelere göre yeni eklenenler
- **Bugün Top 10**: dünyada bugün popüler olanlardan arşivinde olanlar (Seerr ile)
- **Yakında**: takip ettiğin dizilerin yeni bölümleri; dizi sayfasında "Yeni bölüm · Cuma, 27 Kasım" kartı. Tarihler [TVmaze](https://www.tvmaze.com)'den, yayın platformuna göre doğru gün
- **Koleksiyonlar**: Harry Potter gibi seriler çıkış sırasıyla, "Sırayla izle" düğmesi ve film sayfasında Koleksiyon sekmesi
- Oyuncu sayfaları: biyografi, doğum/ölüm tarihi, filmografi

### ⬇️ İndirme ve çevrimdışı
- **Arka planda indirme**: telefon kilitliyken ve uygulama kapalıyken de sürer, kaldığı yerden devam eder
- Kalite seçimi: orijinal ya da küçük (720p)
- Bölüm bölüm ya da **sezonun tamamını** indir
- İnternet kesilince **İndirilenler'e otomatik geçiş**; çevrimdışı izlediğin ilerleme sunucuya sonra yazılır
- İzleyince otomatik silme

### 🙋 Seerr ile istek
- Aramada sunucunda olmayan yapımlar da çıkar, **tek dokunuşla iste**
- Profil → İsteklerim: isteklerin ve indirme durumları

### 📱 iPhone'a özgü arayüz
- Havada duran cam sekme çubuğu, büyük iOS başlıkları, iOS anahtarları ve menüleri
- Dokunuşlarda hafif titreşim, iOS yenileme göstergesi, sayfa geçiş animasyonları
- Tasarım: "Cam" (koyu zemin, buğulu cam yüzeyler, beyaz kapsül düğmeler)

### 🖥️ iPad
- Üstte ortalanmış **cam sekme kapsülü**
- **Tam ekran detay sayfası**: boydan boya görsel, altında iki sütun bilgi
- Ekran genişliğine göre kendiliğinden geçer; tek uygulama, ayrı sürüm yok

### 🔔 Bildirimler (4.0 beta)
- **Bildirim merkezi**: sunucuna eklenen yeni film ve bölümler; okundu bilgisi cihazlar arasında ortak
- **Kilit ekranı bildirimleri**: yeni film ya da takip ettiğin dizinin yeni bölümü eklenince anında bildirim (sunucuda [Poyraz Push](https://github.com/poyrazsenn/poyrazplayer/tree/v2/server-push) servisi gerekir)

### 🔄 Güncellemeler
- Güncellemeler **App Store**'dan gelir
- Her güncellemeden sonra "Bu sürümde yeni" sayfası

## Kurulum

<p align="center">
  <a href="https://apps.apple.com/app/id6846407249"><b>App Store'dan indir →</b></a>
</p>

Poyraz Player App Store'da ücretsiz. Uygulamayı kur, Jellyfin sunucunun adresini ve hesabını gir, hepsi bu.

### SideStore (desteği bitti)
SideStore ile dağıtım **3.0.2** ile sona erdi; 4.0 ve sonrası sadece App Store'dan gelir. SideStore'dan kurulmuş 3.0.x sürümleri bir süre daha çalışır. Desteği bittiğinde uygulama seni App Store sayfasına yönlendirir. App Store sürümü ayrı bir uygulama olarak kurulur. Giriş yapınca ayarların Jellyfin hesabından geri gelir; indirdiğin bölümleri yeniden indirmen gerekir.

### Gereksinimler
- iOS / iPadOS 15 veya üstü
- Bir Jellyfin sunucusu
- İsteğe bağlı: Seerr (istekler, Top 10, Keşfet)

## Sürümler ve yol haritası

| Sürüm | Durum |
|---|---|
| **3.0.1** | Kararlı sürüm, [App Store](https://apps.apple.com/app/id6846407249)'da |
| **3.0.2** | SideStore'daki son sürüm |
| **4.0 · Birlikte** | Beta (TestFlight). Bildirim merkezi, kilit ekranı bildirimleri, yeni kütüphane düzeni ve filtreler, açılış animasyonu, profil fotoğrafı. Sırada: uzaktan kumanda, birlikte izle ve misafir hesabı. Hedef: 3 Mart 2027 |
| **4.1** | AirPlay ve resim içinde resim |
| **4.2** | Android ve Android TV |

## Ekran görüntüleri

<p align="center">
  <img src="docs/screens.png" alt="Ana sayfa, Keşfet, dizi sayfası ve Profil" width="100%">
</p>

| Ana sayfa | Keşfet | Dizi sayfası | Profil |
| --- | --- | --- | --- |
| <img src="docs/screen_home.png" width="200"> | <img src="docs/screen_kesfet.png" width="200"> | <img src="docs/screen_detay.png" width="200"> | <img src="docs/screen_profil.png" width="200"> |

## Kaynaktan derleme

Uygulama Flutter ile yazıldı. Her gönderimde GitHub Actions kodu bir macOS makinesinde derleyip kontrol eder ([ios.yml](.github/workflows/ios.yml)). Sürüm numarası değişince App Store sürümü imzalanıp TestFlight'a yüklenir ([testflight.yml](.github/workflows/testflight.yml)). `main` kararlı sürüm, `v2` 4.0 betalarıdır.

Kendin derlemek için (macOS + Xcode gerekir):
```bash
flutter create --platforms=ios --org com.jellyplus --project-name jellyplus .
flutter pub get
python3 tool/gen_whats_new.py
flutter build ios --release --no-codesign
```

- Sürüm numarası: `lib/version.dart` ve `pubspec.yaml`
- Sürüm notları: `RELEASE_NOTES.md` (uygulamadaki "Bu sürümde yeni" sayfası buradan üretilir)

## Teşekkürler

[Jellyfin](https://jellyfin.org) · [Seerr](https://github.com/seerr-team/seerr) · [media_kit / mpv](https://github.com/media-kit/media-kit) · [TVmaze](https://www.tvmaze.com) · [TMDB](https://www.themoviedb.org) · [SideStore](https://sidestore.io) · [background_downloader](https://pub.dev/packages/background_downloader)

## Gizlilik

Poyraz Player hiçbir veri toplamaz; sadece senin Jellyfin (ve varsa Seerr) sunucunla konuşur. Ayrıntılar: [Gizlilik politikası](docs/gizlilik.md)

## Lisans

[GNU AGPL-3.0](LICENSE)
