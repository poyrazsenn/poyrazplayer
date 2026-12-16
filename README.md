<p align="center">
  <img src="docs/banner.png" alt="Poyraz Player" width="100%">
</p>

<h1 align="center">Poyraz Player</h1>

<p align="center">
  <b>Kendi Jellyfin sunucundaki film ve diziler için iPhone ve iPad uygulaması.</b><br>
  Sade bir iOS arayüzü, mpv tabanlı oynatıcı, çevrimdışı izleme ve Seerr ile istek.
</p>

<p align="center">
  <a href="https://apps.apple.com/app/id6846407249"><img src="https://img.shields.io/badge/App%20Store-indir-FFC98F?logo=appstore&logoColor=white&labelColor=1C1C21" alt="App Store"></a>
  <img src="https://img.shields.io/badge/iOS%20%2F%20iPadOS-15%2B-F5F5F7?labelColor=1C1C21" alt="iOS 15+">
  <img src="https://img.shields.io/badge/Flutter-3-54C5F8?logo=flutter&logoColor=white&labelColor=1C1C21" alt="Flutter">
  <img src="https://img.shields.io/badge/oynat%C4%B1c%C4%B1-mpv-9C9CA6?labelColor=1C1C21" alt="mpv">
  <a href="LICENSE"><img src="https://img.shields.io/badge/lisans-AGPL--3.0-9C9CA6?labelColor=1C1C21" alt="AGPL-3.0"></a>
</p>

<p align="center">
  <a href="https://apps.apple.com/app/id6846407249"><b>App Store'dan indir</b></a> ·
  <a href="#özellikler">Özellikler</a> ·
  <a href="#sunucu-tarafı">Sunucu tarafı</a> ·
  <a href="#sürümler-ve-yol-haritası">Yol haritası</a> ·
  <a href="#geliştirme">Geliştirme</a>
</p>

---

Poyraz Player bir içerik hizmeti değildir. Uygulamada film ya da dizi bulunmaz; kendi kurduğun ya da erişimin olan bir [Jellyfin](https://jellyfin.org) sunucusundaki arşivini oynatır. Hesabın, izleme geçmişin ve ayarların yalnızca o sunucuda durur.

> Poyraz Player bağımsız bir projedir; Jellyfin ekibiyle bağlantısı yoktur. Jellyfin, Jellyfin Projesi'nin ticari markasıdır.

## İçindekiler

- [Neden Poyraz Player?](#neden-poyraz-player)
- [Özellikler](#özellikler)
- [Ekran görüntüleri](#ekran-görüntüleri)
- [Kurulum](#kurulum)
- [Sunucu tarafı](#sunucu-tarafı)
- [Sürümler ve yol haritası](#sürümler-ve-yol-haritası)
- [Geliştirme](#geliştirme)
- [Gizlilik](#gizlilik)
- [Hata bildirimi ve öneriler](#hata-bildirimi-ve-öneriler)
- [Teşekkürler](#teşekkürler)
- [Lisans](#lisans)

## Neden Poyraz Player?

| | |
|---|---|
| **Dönüştürmeden oynatır** | mpv sayesinde MKV, HEVC, 4K, HDR ve çok kanallı ses çoğu zaman sunucuda dönüştürülmeden, doğrudan oynar. Sunucunun işlemcisi yorulmaz. |
| **iPhone'a göre yazıldı** | Havada duran cam sekme çubuğu, büyük iOS başlıkları, iOS sayfaları ve dokunuşlarda hafif titreşim. iPad'de ayrı, geniş bir düzen. |
| **İnternetsiz de çalışır** | Film, bölüm ya da sezonun tamamını indir. Bağlantı kesilince İndirilenler'e kendiliğinden geçer, izlediğin yer sonra sunucuya yazılır. |
| **Netflix kadar akıcı** | Tema müziğiyle açılan detay sayfası, ardından fragman; Top 10, Yakında takvimi, seri sırasıyla koleksiyonlar. |
| **Sunucunda yoksa iste** | Seerr bağlıysa aramada çıkan, arşivinde olmayan yapımı tek dokunuşla istersin. |

## Özellikler

<p align="center">
  <img src="docs/features.png" alt="Özellikler" width="100%">
</p>

### Oynatıcı

- **mpv tabanlı** ([media_kit](https://github.com/media-kit/media-kit)); donanım çözücüyle düşük pil tüketimi
- Cam kontroller: üstte **Görüntü · Ses ve altyazı · Bölümler** kapsülü, ortada büyük oynat düğmesi, 10 saniye ileri ve geri
- **Ses ve altyazı menüsü**: ses dili, oynatma hızı, gece modu (yüksek sesleri bastırır, diyaloğu öne çıkarır); altyazı dili, zamanlama (± 0,25 sn), internetten altyazı arama ve indirme
- **Altyazı görünümü**: boyut, renk, arka plan ve konum
- **Görüntü paneli**: ekran parlaklığı; karanlık sahneler için parlaklık, kontrast, doygunluk ve gama
- Ekranın sol tarafında yukarı-aşağı kaydırarak parlaklık
- **Bölümler şeridi**: dizilerde oynatıcıdan çıkmadan sezon ve bölüm değiştir
- **Giriş ve jenerik atlama**, sonraki bölüme geri sayımla geçiş, kaldığın yerden devam
- Zaman çubuğunda sürüklerken **önizleme resimleri** (sunucuda trickplay açıksa)

### Ana sayfa ve keşif

- Büyük vitrin, **İzlemeye devam et**, **Listem** ve kütüphanelere göre yeni eklenenler
- **Bugün Top 10**: dünyada bugün popüler olanlardan arşivinde bulunanlar (Seerr ile)
- **Yakında**: takip ettiğin dizilerin yeni bölüm takvimi; tarihler [TVmaze](https://www.tvmaze.com)'den, yayın platformunun gününe göre
- **Koleksiyonlar**: seriler çıkış sırasıyla, "Sırayla izle" düğmesi
- **Detay sayfası**: önce tema müziği, birkaç saniye sonra yumuşak geçişle fragman; isabetli Benzerleri ve "Sunucunda olmayan benzerleri"
- Karta **basılı tutunca önizleme menüsü**
- Oyuncu sayfaları: biyografi ve filmografi

### İndirme ve çevrimdışı izleme

- **Arka planda indirme**: telefon kilitliyken de sürer, kesilirse kaldığı yerden devam eder
- Kalite seçimi: orijinal ya da küçük (720p)
- Tek bölüm ya da **sezonun tamamı**
- İnternet kesilince İndirilenler'e otomatik geçiş; çevrimdışı izleme ilerlemesi bağlantı gelince sunucuya yazılır
- İzlenince otomatik silme

### Seerr ile istek

- Aramada sunucunda olmayan film ve diziler de çıkar; tek dokunuşla iste
- **Keşfet** sekmesi: trendler, popüler yapımlar, yakında çıkacaklar
- Profil → **İsteklerim**: isteklerin ve indirilme durumları

### iPhone ve iPad

- iOS'a özgü arayüz: cam sekme çubuğu, iOS ayar ekranları, menüler ve anahtarlar
- **iPad**: üstte ortalanmış sekme kapsülü, boydan boya görselli iki sütunlu detay sayfası; ekran genişliğine göre kendiliğinden geçer, ayrı uygulama yoktur
- Birden fazla **sunucu ve kullanıcı** arasında hızlı geçiş
- Ortak ayarlar: altyazı dili gibi tercihler Jellyfin hesabında saklanır, her cihaza gelir

### 4.0 betasında (TestFlight)

- **Tamamen iOS tasarımı**: sayfalar, simgeler, alttan açılan sayfalar, kaydırıcılar ve yeni zaman çubuğu
- **Dil desteği**: Türkçe, İngilizce ve Almanca
- **Bildirim merkezi** ve **kilit ekranı bildirimleri**: yeni film ya da takip ettiğin dizinin yeni bölümü eklenince
- **Yeni kütüphane düzeni**, filtreler ve sıralama
- **Ses kanalları** (orijinal, 5.1'e kadar ya da stereo), oynatıcıda **dosya bilgisi**, altyazıyı **siyah bantta** gösterme
- İndirilenlerde **koleksiyonlar** ve başarısız indirmeleri **toplu yeniden deneme**
- Açılış animasyonu ve profil fotoğrafı

Ayrıntılı sürüm notları: [RELEASE_NOTES.md](RELEASE_NOTES.md)

## Ekran görüntüleri

<p align="center">
  <img src="docs/screens.png" alt="Ana sayfa, Keşfet, dizi sayfası ve Profil" width="100%">
</p>

| Ana sayfa | Keşfet | Dizi sayfası | Profil |
| :---: | :---: | :---: | :---: |
| <img src="docs/screen_home.png" width="200" alt="Ana sayfa"> | <img src="docs/screen_kesfet.png" width="200" alt="Keşfet"> | <img src="docs/screen_detay.png" width="200" alt="Dizi sayfası"> | <img src="docs/screen_profil.png" width="200" alt="Profil"> |

## Kurulum

<p align="center">
  <a href="https://apps.apple.com/app/id6846407249"><img src="https://img.shields.io/badge/App%20Store'dan%20indir-1C1C21?style=for-the-badge&logo=apple&logoColor=white" alt="App Store'dan indir"></a>
</p>

Poyraz Player App Store'da ücretsizdir; reklam ve uygulama içi satın alma yoktur.

1. Uygulamayı App Store'dan kur.
2. Jellyfin sunucunun adresini gir (ör. `https://jellyfin.ornek.com` ya da ev ağında `http://192.168.1.10:8096`).
3. Kullanıcı adın ve şifrenle giriş yap. Birden fazla kullanıcı varsa profil seçme ekranı açılır.
4. İsteğe bağlı: Profil → Ayarlar'dan Seerr sunucunu bağla.

### Gereksinimler

| | |
|---|---|
| Cihaz | iOS / iPadOS 15 veya üstü çalışan iPhone, iPad ya da iPod touch |
| Sunucu | Erişimin olan bir Jellyfin sunucusu |
| İsteğe bağlı | [Seerr](https://github.com/seerr-team/seerr) (istekler, Keşfet, Top 10) |

### SideStore kullanıcıları

SideStore ile dağıtım **3.0.2** ile sona erdi; 4.0 ve sonrası yalnızca App Store'dan gelir. SideStore'dan kurulmuş 3.0.x sürümleri bir süre daha çalışır; desteği bitince uygulama seni App Store sayfasına yönlendirir. App Store sürümü ayrı bir uygulama olarak kurulur: giriş yaptığında ayarların Jellyfin hesabından geri gelir, yalnızca indirdiklerini yeniden indirmen gerekir.

## Sunucu tarafı

Uygulama yalın bir Jellyfin sunucusuyla eksiksiz çalışır. Aşağıdakiler deneyimi tamamlayan isteğe bağlı parçalardır.

### Poyraz Tema (Jellyfin eklentisi)

Detay sayfasındaki tema müziği ve fragman için. Kaynağı: [`server-plugin/`](server-plugin/Jellyfin.Plugin.PoyrazTema)

| Zamanlanmış görev | Ne yapar |
|---|---|
| Eksik tema müziklerini bul | Tema müziği olmayan film ve dizilere YouTube'dan müzik bulur, `theme.mp3` olarak kaydeder |
| Eksik fragmanları indir | Fragmanı olmayan yapımların fragmanını `trailers/` klasörüne indirir |
| Sahipsiz fragmanları temizle | Filmi ya da dizisi silinmiş klasörlerde kalan tema müziği ve fragmanları siler |

**Kurulum:** Jellyfin Pano → Eklentiler → Depolar → **+**, şu adresi ekle:

```
https://raw.githubusercontent.com/poyrazsenn/poyrazplayer/plugin-repo/manifest.json
```

Sonra Katalog'dan **Poyraz Tema**'yı kur ve Jellyfin'i yeniden başlat. Görevler Pano → Zamanlanmış Görevler altında görünür.

### Poyraz Push (kilit ekranı bildirimleri)

Sunucuna yeni film ya da takip ettiğin dizinin yeni bölümü eklenince App Store ve TestFlight sürümüne kilit ekranı bildirimi gönderen küçük bir Docker servisi. Her kullanıcı yalnızca erişebildiği kütüphanelerin bildirimini alır; bildirim metinleri cihazın diline göre gelir. Kurulum: [`server-push/README.md`](https://github.com/poyrazsenn/poyrazplayer/tree/v2/server-push)

> Bildirimler için kendi Apple Developer hesabından bir APNs anahtarı gerekir. Anahtar dosyası yalnızca sunucuda durur; depoya koyma.

### Önerilen sunucu ayarları

- **Giriş ve jenerik atlama** için sunucuda medya segmentleri gerekir (ör. Intro Skipper eklentisi).
- Zaman çubuğundaki **önizleme resimleri** için kütüphane ayarlarında trickplay görüntülerini aç.
- Sunucu dışarıdan erişiliyorsa HTTPS ve bir ters vekil (reverse proxy) kullan.

## Sürümler ve yol haritası

| Sürüm | Durum | İçerik |
|---|---|---|
| **3.0.x** | Kararlı, [App Store](https://apps.apple.com/app/id6846407249) | Yeni ad ve tasarım, Keşfet, Top 10, Yakında, koleksiyonlar, yeni oynatıcı, iPad düzeni |
| **4.0 · Birlikte** | Beta, TestFlight | Tamamen iOS tasarımı, dil desteği, bildirimler, yeni kütüphane, ses kanalları. Sırada: yaklaşan bölüm bildirimleri, ana ekran widget'ı, uzaktan kumanda, seçtiğin cihazlara indirme, birlikte izle ve misafir hesabı. Hedef: Mart 2027 |
| **4.1** | Planlandı | AirPlay ve resim içinde resim |
| **Sonrası** | Planlandı | Android ve Android TV |

Tarihler hedeftir, söz değildir.

## Geliştirme

Uygulama [Flutter](https://flutter.dev) ile yazılmıştır ve yalnızca iOS/iPadOS hedefler. Arayüz tamamen Cupertino (iOS) bileşenleriyle kurulur.

### Dallar

| Dal | Amaç |
|---|---|
| `main` | Kararlı sürüm; App Store'a giden kod |
| `v2` | 4.0 betaları; TestFlight'a giden kod |
| `plugin-repo` | Jellyfin eklenti deposunun `manifest.json` dosyası |
| `sidestore` | Eski SideStore kaynağı ve uzaktan yapılandırma (`config.json`) |

### Proje yapısı

```
lib/
├── main.dart              Uygulama kökü, giriş, profil seçimi, sekme kabuğu
├── api.dart               Jellyfin API istemcisi ve ortak tercihler
├── home.dart              Ana sayfa: vitrin, devam et, yeni eklenenler
├── library.dart           Kütüphane, filtreler ve sıralama
├── detail.dart            Film ve dizi sayfası
├── player.dart            mpv oynatıcı ve kontrolleri
├── search.dart            Arama
├── explore.dart           Keşfet (Seerr)
├── seerr.dart             Seerr istemcisi ve istekler
├── discover.dart          Top 10, Yakında, koleksiyonlar
├── downloads*.dart        İndirme yöneticisi ve İndirilenler ekranı
├── notifications.dart     Bildirim merkezi
├── push.dart              Kilit ekranı bildirimleri
├── settings.dart          Ayarlar
├── l10n*.dart             Çeviri altyapısı ve sözlükler
├── welcome.dart           "Bu sürümde yeni" ekranı
└── widgets.dart           Ortak iOS bileşenleri
server-plugin/             Poyraz Tema Jellyfin eklentisi (C#)
server-push/               Poyraz Push bildirim servisi (Python, Docker)   [v2]
appstore/                  App Store sayfa metinleri ve ekran görüntüleri
tool/                      Derleme, App Store ve çeviri araçları
```

### Derleme ve dağıtım (GitHub Actions)

Projede Xcode dosyaları tutulmaz; iOS projesi her derlemede `flutter create` ile üretilir. Mac olmadan geliştirme bu sayede mümkün.

| İş akışı | Ne zaman | Ne yapar |
|---|---|---|
| [`ios.yml`](.github/workflows/ios.yml) | Her gönderimde | Kodu analiz eder ve macOS'ta derler |
| [`testflight.yml`](.github/workflows/testflight.yml) | `lib/version.dart` değişince | App Store sürümünü imzalar ve TestFlight'a yükler |
| [`appstore.yml`](.github/workflows/appstore.yml) | `appstore/` değişince | App Store sayfasını (metinler, ekran görüntüleri, inceleme notu) günceller |
| [`appstore-submit.yml`](.github/workflows/appstore-submit.yml) | `appstore/GONDER` değişince | Sürümü App Review'a gönderir |
| [`plugin.yml`](.github/workflows/plugin.yml) | Eklenti kaynağı değişince | Eklentiyi derler, sürümünü yayınlar, depo manifestini günceller |

İmzalama App Store Connect API anahtarıyla yapılır; anahtarlar yalnızca GitHub Secrets'ta durur (`ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`).

### Yerelde derleme

macOS ve Xcode gerekir.

```bash
git clone https://github.com/poyrazsenn/poyrazplayer.git
cd poyrazplayer
flutter create --platforms=ios --org com.jellyplus --project-name jellyplus .
flutter pub get
python3 tool/gen_whats_new.py          # RELEASE_NOTES.md → "Bu sürümde yeni" ekranı
flutter run                            # bağlı cihazda ya da simülatörde
```

App Store derlemesi için `--dart-define=STORE=true` eklenir; bu derlemede GitHub'a bakan güncelleme uyarıları kapanır.

### Sürüm çıkarma

1. `RELEASE_NOTES.md`'nin en üstüne yeni sürümün notlarını yaz (`- **Başlık:** açıklama` biçiminde).
2. `lib/version.dart` (`kVersion`) ve `pubspec.yaml` (`version`) numarasını artır.
3. Gönder: TestFlight derlemesi kendiliğinden başlar.

### Çeviriler

Arayüz Türkçe yazılır; İngilizce ve Almanca karşılıklar `tool/l10n/tr_en_de.py` dosyasındadır. Yeni bir metin ekleyince oraya karşılığını yaz ve sözlükleri yeniden üret:

```bash
python3 tool/l10n/gen.py
```

## Gizlilik

Poyraz Player geliştiriciye hiçbir veri göndermez; analiz, reklam ya da izleme kodu yoktur. Uygulama yalnızca senin Jellyfin sunucunla, bağladıysan Seerr sunucunla ve herkese açık TVmaze ile TMDB görsel hizmetiyle konuşur. Ayrıntılar: [Gizlilik politikası](docs/gizlilik.md)

## Hata bildirimi ve öneriler

Bir hata bulduysan ya da bir fikrin varsa [Issues](https://github.com/poyrazsenn/poyrazplayer/issues) sayfasından yaz. Hata bildirirken şunları eklemen çözmeyi hızlandırır:

- Uygulama sürümü (Profil → Ayarlar'ın en altında) ve iOS sürümü
- Jellyfin sunucu sürümü
- Ne yaptın, ne bekledin, ne oldu; mümkünse ekran görüntüsü

Sunucu adresi, kullanıcı adı, şifre ya da API anahtarı paylaşma.

## Teşekkürler

[Jellyfin](https://jellyfin.org) · [Seerr](https://github.com/seerr-team/seerr) · [mpv](https://mpv.io) ve [media_kit](https://github.com/media-kit/media-kit) · [background_downloader](https://pub.dev/packages/background_downloader) · [TVmaze](https://www.tvmaze.com) · [TMDB](https://www.themoviedb.org) · [SideStore](https://sidestore.io)

Bu ürün TMDB API'sini kullanır ancak TMDB tarafından onaylanmamış ya da sertifikalandırılmamıştır.

## Lisans

[GNU Affero General Public License v3.0](LICENSE). Kodu değiştirip dağıtırsan ya da bir hizmet olarak sunarsan, değiştirdiğin kaynağı da aynı lisansla paylaşman gerekir.
