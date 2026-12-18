<h1>
  <img src="docs/logo.png" alt="Poyraz Player logosu" height="28" style="vertical-align: middle;" />
  Poyraz Player
</h1>

Kendi Jellyfin sunucundaki film ve diziler için iPhone ve iPad uygulaması. Flutter ile yazıldı; mpv tabanlı oynatıcı, iOS'a özgü sade bir arayüz ve çevrimdışı izleme.

<p>
  <a href="https://apps.apple.com/app/id6846407249">App Store</a> ·
  <a href="#uygulamayı-indir">İndir</a> ·
  <a href="#özellikler">Özellikler</a> ·
  <a href="#sunucu-tarafı">Sunucu tarafı</a> ·
  <a href="#kaynaktan-derleme">Kaynaktan derleme</a> ·
  <a href="LICENSE">Lisans</a>
</p>

<p align="center">
  <img src="docs/screens.png" alt="Poyraz Player: ana sayfa, Keşfet, dizi sayfası ve Profil" width="900" />
</p>

## Uygulamayı indir

<a href="https://apps.apple.com/app/id6846407249"><img height="60" alt="Download on the App Store" src="docs/app-store-badge.png"/></a>

| | |
| --- | --- |
| Cihaz | iOS / iPadOS 15 veya üstü, iPhone ve iPad |
| Sunucu | Erişimin olan bir [Jellyfin](https://jellyfin.org) sunucusu |
| İsteğe bağlı | [Seerr](https://github.com/seerr-team/seerr): istekler, Keşfet, Top 10 |
| Fiyat | Ücretsiz; reklam ve uygulama içi satın alma yok |

Kurduktan sonra sunucu adresini (ör. `https://jellyfin.ornek.com` ya da ev ağında `http://192.168.1.10:8096`), kullanıcı adını ve şifreni gir. Seerr'i Profil → Ayarlar → Seerr'den bağlarsın.

<details>
<summary>SideStore'dan kurmuş olanlar</summary>

SideStore ile dağıtım **3.0.2** ile sona erdi; 4.0 ve sonrası yalnızca App Store'dan gelir. SideStore'daki 3.0.x sürümleri bir süre daha çalışır, desteği bitince uygulama seni App Store sayfasına yönlendirir. App Store sürümü ayrı bir uygulama olarak kurulur: giriş yapınca ayarların Jellyfin hesabından geri gelir, yalnızca indirdiklerini yeniden indirmen gerekir.

</details>

> Poyraz Player bir içerik hizmeti değildir; uygulamada film ya da dizi bulunmaz. Bağımsız bir projedir, Jellyfin ekibiyle bağlantısı yoktur.

## Özellikler

### <img src="docs/readme_icons/home.svg" height="20" alt="" align="center" /> Ana sayfa ve keşif
- Büyük vitrin, İzlemeye devam et, Listem ve kütüphanelere göre yeni eklenenler
- Bugün Top 10: dünyada bugün popüler olanlardan arşivinde bulunanlar[^seerr]
- Yakında: takip ettiğin dizilerin yeni bölüm takvimi, yayın platformunun gününe göre ([TVmaze](https://www.tvmaze.com))
- Koleksiyonlar çıkış sırasıyla, "Sırayla izle" düğmesi
- Detay sayfası: önce tema müziği, birkaç saniye sonra yumuşak geçişle fragman[^tema]
- Benzerleri ve "Sunucunda olmayan benzerleri"
- Karta basılı tutunca önizleme menüsü; oyuncu sayfaları ve filmografi
- Yeni kütüphane düzeni, filtreler ve sıralama[^beta]

### <img src="docs/readme_icons/requests.svg" height="20" alt="" align="center" /> Arama ve istekler
- Film, dizi ve oyuncu araması
- Aramada sunucunda olmayan yapımlar da çıkar; tek dokunuşla iste[^seerr]
- Keşfet sekmesi: trendler, popüler filmler ve diziler, yakında çıkacaklar[^seerr]
- Profil → İsteklerim: isteklerin ve indirilme durumları[^seerr]

### <img src="docs/readme_icons/playback.svg" height="20" alt="" align="center" /> Oynatıcı
- mpv tabanlı ([media_kit](https://github.com/media-kit/media-kit)): MKV, HEVC, 4K, HDR ve çok kanallı ses çoğu zaman sunucuda dönüştürülmeden oynar
- Donanım çözücü ve pil tasarrufu
- Ses dili, oynatma hızı ve gece modu (yüksek sesleri bastırır, diyaloğu öne çıkarır)
- Ses kanalları: orijinal, 5.1'e kadar ya da stereo[^beta]
- Altyazı dili, zamanlama (± 0,25 sn), internetten altyazı arama ve indirme
- Altyazı görünümü: boyut, renk, arka plan, konum; geniş ekran filmlerde siyah bantta gösterme[^beta]
- Görüntü paneli: ekran parlaklığı, parlaklık, kontrast, doygunluk ve gama
- Bölümler şeridi: oynatıcıdan çıkmadan sezon ve bölüm değiştir
- Giriş ve jenerik atlama[^segment], sonraki bölüme geri sayımla geçiş, kaldığın yerden devam
- Zaman çubuğunda önizleme resimleri[^trickplay]
- Dosya bilgisi: kodek, çözünürlük, HDR, ses, doğrudan oynatma mı dönüştürme mi[^beta]

### <img src="docs/readme_icons/downloads.svg" height="20" alt="" align="center" /> İndirme ve çevrimdışı
- Tek bölüm, film ya da sezonun tamamı; kalite: orijinal ya da 720p
- Arka planda indirme: telefon kilitliyken sürer, kesilirse kaldığı yerden devam eder
- İnternet kesilince İndirilenler'e otomatik geçiş; izleme ilerlemesi bağlantı gelince sunucuya yazılır
- İzleyince otomatik silme
- Başarısız indirmeleri toplu ya da sezon sezon yeniden deneme[^beta]
- İndirilen filmler koleksiyonlarda, internetsiz de çıkış sırasıyla[^beta]

### <img src="docs/readme_icons/notifications.svg" height="20" alt="" align="center" /> Bildirimler
- Bildirim merkezi: sunucuna eklenen yeni film ve bölümler; okundu bilgisi cihazlar arasında ortak[^beta]
- Kilit ekranı bildirimleri: yeni film ya da takip ettiğin dizinin yeni bölümü eklenince[^beta] [^push]
- Ayarlar → Bildirimler'den türleri ayrı ayrı aç ya da kapat[^beta]

### <img src="docs/readme_icons/devices.svg" height="20" alt="" align="center" /> iPhone ve iPad
- iOS'a özgü arayüz: havada duran cam sekme çubuğu, büyük başlıklar, iOS ayar ekranları ve menüler
- iPad: üstte ortalanmış sekme kapsülü, boydan boya görselli iki sütunlu detay sayfası; tek uygulama
- Birden fazla sunucu ve kullanıcı arasında hızlı geçiş, profil fotoğrafı
- Ortak ayarlar: altyazı dili gibi tercihler Jellyfin hesabında saklanır, her cihaza gelir
- Her güncellemeden sonra "Bu sürümde yeni" ekranı

### <img src="docs/readme_icons/languages.svg" height="20" alt="" align="center" /> Dil
- Türkçe, İngilizce ve Almanca[^beta]
- Dil telefonun diline göre seçilir; Ayarlar → Dil'den değiştirilebilir
- Kilit ekranı bildirimleri de seçilen dilde gelir

[^beta]: 4.0 betasında (TestFlight); 4.0 kararlı sürümüyle App Store'a gelir.
[^seerr]: Seerr bağlıysa.
[^tema]: Tema müziği ve fragman sunucudaki dosyalardan gelir; eksikleri [Poyraz Tema](#poyraz-tema) eklentisi tamamlar.
[^segment]: Sunucuda medya segmentleri gerekir (ör. Intro Skipper eklentisi).
[^trickplay]: Kütüphane ayarlarında trickplay görüntüleri açıksa.
[^push]: Sunucuda [Poyraz Tema](#poyraz-tema) eklentisinin 1.6 ya da üstü sürümü yeter; Apple anahtarı ya da ek servis gerekmez.

## Sunucu tarafı

Uygulama yalın bir Jellyfin sunucusuyla eksiksiz çalışır. Aşağıdakiler isteğe bağlıdır.

### Poyraz Tema

Detay sayfasındaki tema müziği ve fragmanları tamamlayan, 1.6'dan beri de [kilit ekranı bildirimlerini](#poyraz-push) gönderen Jellyfin eklentisi ([kaynak](server-plugin/Jellyfin.Plugin.PoyrazTema)). Pano → Eklentiler → Depolar'a şu adresi ekle, Katalog'dan **Poyraz Tema**'yı kur ve Jellyfin'i yeniden başlat:

```
https://raw.githubusercontent.com/poyrazsenn/poyrazplayer/plugin-repo/manifest.json
```

| Zamanlanmış görev | Ne yapar |
| --- | --- |
| Eksik tema müziklerini bul | Tema müziği olmayan yapımlara YouTube'dan müzik bulur, `theme.mp3` olarak kaydeder |
| Eksik fragmanları indir | Fragmanı olmayan yapımların fragmanını `trailers/` klasörüne indirir |
| Sahipsiz fragmanları temizle | Filmi ya da dizisi silinmiş klasörlerde kalan tema müziği ve fragmanları siler |

### Poyraz Push

Kilit ekranı bildirimleri Poyraz Tema eklentisinin (1.6 ve üstü) içinde gelir; ayrıca bir şey kurman gerekmez. Eklenti her dakika yeni eklenenlere bakar ve her kullanıcıya yalnızca erişebildiği kütüphanelerden, yeni filmler ile takip ettiği dizilerin (favoride olan ya da en az bir bölümü izlenmiş) yeni bölümlerini bildirir. Bildirimler, Poyraz Player'ın Apple anahtarını tutan **Poyraz Push geçidinden** geçer:

```
Jellyfin + Poyraz Tema ──▶ Poyraz Push geçidi ──▶ Apple ──▶ iPhone
```

- Telefonun Apple bildirim kimliği Jellyfin'e yazılmaz; sunucu yalnızca o cihaza özel, tek işe yarayan bir anahtar tutar.
- Geçit bildirim metinlerini saklamaz ve günlüğe yazmaz; cihaz başına saatlik ve günlük sınırı vardır.
- Bildirimleri kapatınca cihazın kaydı geçitten silinir.

Pano → Eklentiler → Poyraz Tema ayarlarında bildirimleri açıp kapatabilir ve kendine deneme bildirimi gönderebilirsin. Geçidin kaynağı ve güvenlik ayrıntıları: [`server-gateway`](https://github.com/poyrazsenn/poyrazplayer/tree/v2/server-gateway)

## Yol haritası

| Sürüm | Durum | İçerik |
| --- | --- | --- |
| 3.0.x | App Store | Yeni ad ve tasarım, Keşfet, Top 10, Yakında, koleksiyonlar, yeni oynatıcı, iPad düzeni |
| 4.0 · Birlikte | TestFlight betası | Yukarıda işaretli özellikler. Sırada: yaklaşan bölüm bildirimleri, ana ekran widget'ı, uzaktan kumanda, seçtiğin cihazlara indirme, birlikte izle ve misafir hesabı |
| 4.1 | Planlandı | AirPlay ve resim içinde resim |
| Sonrası | Planlandı | Android ve Android TV |

Sürüm notları: [RELEASE_NOTES.md](RELEASE_NOTES.md)

## Kaynaktan derleme

### Gereksinimler
- macOS, Xcode ve [Flutter](https://flutter.dev) 3
- Python 3 (sürüm notu ve çeviri araçları için)

### Kurulum

Depoda Xcode projesi tutulmaz; iOS projesi `flutter create` ile üretilir.

```bash
git clone https://github.com/poyrazsenn/poyrazplayer.git
cd poyrazplayer
flutter create --platforms=ios --org com.jellyplus --project-name jellyplus .
flutter pub get
python3 tool/gen_whats_new.py   # RELEASE_NOTES.md → "Bu sürümde yeni" ekranı
flutter run
```

App Store derlemesi `--dart-define=STORE=true` ile yapılır; bu derlemede GitHub'a bakan güncelleme uyarıları kapanır.

### Dallar

| Dal | Amaç |
| --- | --- |
| `main` | Kararlı sürüm, App Store |
| `v2` | 4.0 betaları, TestFlight |
| `plugin-repo` | Jellyfin eklenti deposu (`manifest.json`) |
| `sidestore` | Eski SideStore kaynağı ve uzaktan yapılandırma |

### GitHub Actions

| İş akışı | Tetikleyen | Ne yapar |
| --- | --- | --- |
| [`ios.yml`](.github/workflows/ios.yml) | Her gönderim | Kodu analiz eder, macOS'ta derler |
| [`testflight.yml`](.github/workflows/testflight.yml) | `lib/version.dart` değişince | Uygulamayı imzalar, TestFlight'a yükler |
| [`appstore.yml`](.github/workflows/appstore.yml) | `appstore/` değişince | App Store sayfasını günceller |
| [`appstore-submit.yml`](.github/workflows/appstore-submit.yml) | `appstore/GONDER` değişince | Sürümü App Review'a gönderir |
| [`plugin.yml`](.github/workflows/plugin.yml) | Eklenti kaynağı değişince | Eklentiyi derler, yayınlar, manifesti günceller |

İmzalama App Store Connect API anahtarıyla yapılır; anahtarlar yalnızca GitHub Secrets'ta durur.

<details>
<summary>Sürüm çıkarma ve çeviriler</summary>

**Sürüm çıkarma**
1. `RELEASE_NOTES.md`'nin en üstüne yeni sürümün notlarını yaz (`- **Başlık:** açıklama`).
2. `lib/version.dart` (`kVersion`) ve `pubspec.yaml` (`version`) numarasını artır.
3. Gönder; TestFlight derlemesi kendiliğinden başlar.

**Çeviriler**

Arayüz Türkçe yazılır; İngilizce ve Almanca karşılıklar `tool/l10n/tr_en_de.py` dosyasındadır. Yeni bir metin ekleyince karşılığını oraya yaz ve sözlükleri üret:

```bash
python3 tool/l10n/gen.py
```

</details>

## Hata bildirimi

[Issues](https://github.com/poyrazsenn/poyrazplayer/issues) sayfasından yaz. Uygulama sürümünü (Profil → Ayarlar'ın en altında), iOS ve Jellyfin sürümünü ekle. Sunucu adresi, şifre ya da API anahtarı paylaşma.

## Gizlilik

Poyraz Player geliştiriciye hiçbir veri göndermez; analiz, reklam ya da izleme kodu yoktur. Yalnızca senin Jellyfin ve Seerr sunucunla, TVmaze ve TMDB görsel hizmetiyle konuşur. Ayrıntılar: [Gizlilik politikası](docs/gizlilik.md)

## Lisans

[GNU AGPL-3.0](LICENSE)

## Teşekkürler

[Jellyfin](https://jellyfin.org) · [Seerr](https://github.com/seerr-team/seerr) · [mpv](https://mpv.io) · [media_kit](https://github.com/media-kit/media-kit) · [background_downloader](https://pub.dev/packages/background_downloader) · [TVmaze](https://www.tvmaze.com) · [TMDB](https://www.themoviedb.org)

Bu ürün TMDB API'sini kullanır ancak TMDB tarafından onaylanmamıştır.
