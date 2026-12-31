<h1>
  <img src="docs/logo.png" alt="Poyraz Player logosu" height="28" style="vertical-align: middle;" />
  Poyraz Player
</h1>

Türkçe · [English](README.en.md)

Kendi Jellyfin sunucundaki film ve dizileri iPhone ve iPad'de izlemenin en rahat yolu. Sade bir iOS arayüzü, neredeyse her dosyayı açan güçlü bir oynatıcı ve internetsiz izleme için indirme.

<p>
  <a href="https://apps.apple.com/app/id6846407249">App Store</a> ·
  <a href="#başlarken">Başlarken</a> ·
  <a href="#özellikler">Özellikler</a> ·
  <a href="#sunucuna-poyraz-tema-ekle">Sunucuna Poyraz Tema ekle</a> ·
  <a href="#sık-sorulanlar">Sık sorulanlar</a>
</p>

<p align="center">
  <img src="docs/screens-tr.png" alt="Poyraz Player: ana sayfa, Keşfet, Bugün Top 10 ve profil seçimi" width="900" />
</p>

## Başlarken

<a href="https://apps.apple.com/app/id6846407249"><img height="60" alt="Download on the App Store" src="docs/app-store-badge.png"/></a>

1. Poyraz Player'ı App Store'dan indir.
2. Sunucunun adresini gir: dışarıdan `https://jellyfin.ornek.com` gibi, ev ağında `http://192.168.1.10:8096` gibi.
3. Jellyfin kullanıcı adın ve şifrenle giriş yap. Hepsi bu.

| Gerekenler | |
| --- | --- |
| Cihaz | iOS / iPadOS 15 ya da üstü, iPhone veya iPad |
| Sunucu | Hesabının olduğu bir [Jellyfin](https://jellyfin.org) sunucusu |
| İsteğe bağlı | [Seerr](https://github.com/seerr-team/seerr): film ve dizi isteme, Keşfet, Bugün Top 10 |
| Fiyat | Ücretsiz, reklamsız |

Sunucu senin değilse adresi ve hesabını sunucuyu kuran kişiden alırsın. Seerr kullanılıyorsa Profil → Seerr'den bağlayabilirsin.

> Poyraz Player bir içerik hizmeti değildir; içinde film ya da dizi bulunmaz, yalnızca senin sunucundakileri oynatır. Bağımsız bir projedir, Jellyfin ekibiyle bağlantısı yoktur.

## Özellikler

### <img src="docs/readme_icons/home.svg" height="20" alt="" align="center" /> Ana sayfa ve keşif
- Büyük vitrin, İzlemeye devam et, Listem ve kütüphane kütüphane yeni eklenenler
- Bugün Top 10: dünyada en çok konuşulan 10 film ve 10 dizi, sende olmayanlarla birlikte[^seerr]
- Yakında: takip ettiğin dizilerin yeni bölüm takvimi
- Yakında sunucunda: sunucuya gelecek film ve diziler, çıkış tarihi ve fragmanıyla[^tema]
- Koleksiyonlar çıkış sırasıyla, "Sırayla izle" düğmesi
- Film ve dizi sayfasında tema müziği ve arka planda fragman; fragman uygulamadan çıkmadan izlenir[^tema]
- Benzer yapımlar, oyuncu sayfaları ve filmografi; karta basılı tutunca önizleme
- Kütüphanede filtreler ve sıralama

### <img src="docs/readme_icons/requests.svg" height="20" alt="" align="center" /> Arama ve istekler
- Film, dizi ve oyuncu araması
- Aramada sunucunda olmayan yapımlar da çıkar; tek dokunuşla iste[^seerr]
- Keşfet: trendler, popüler filmler ve diziler, yakında çıkacaklar[^seerr]
- İsteklerim: isteklerinin durumu[^seerr]

### <img src="docs/readme_icons/playback.svg" height="20" alt="" align="center" /> Oynatıcı
- MKV, HEVC, 4K, HDR ve çok kanallı ses çoğu zaman sunucuyu yormadan, olduğu gibi oynar
- Ekranı HDR olan iPhone ve iPad'lerde HDR parlaklığı; Ayarlar → Oynatma'dan açılır, iOS 16 ve üstü
- Ses dili, oynatma hızı ve gece modu: yüksek sesleri bastırır, diyaloğu öne çıkarır
- Ses kanalları: kulaklıkta diyaloglar kısık geliyorsa stereo
- Altyazı dili, zamanlama ayarı, internetten altyazı arama
- Altyazı görünümü: boyut, renk, arka plan, konum; geniş ekran filmlerde siyah bantta
- Görüntü ayarları: parlaklık, kontrast, doygunluk
- Oynatıcıdan çıkmadan sezon ve bölüm değiştir
- Giriş ve jenerik atlama[^segment], sonraki bölüme geçiş, kaldığın yerden devam
- Zaman çubuğunda önizleme resimleri[^trickplay]

### <img src="docs/readme_icons/downloads.svg" height="20" alt="" align="center" /> İndirme ve internetsiz izleme
- Tek bölüm, film ya da bütün sezon; orijinal ya da 720p kalite
- Telefon kilitliyken de iner, kesilirse kaldığı yerden sürer
- İnternet gidince indirdiklerine geçer; izlediğin yer bağlantı gelince sunucuya yazılır
- Bir filmi iPad'ine ya da diğer iPhone'una da gönder
- İzleyince otomatik silme, başarısız indirmeleri tek dokunuşla yeniden deneme

### <img src="docs/readme_icons/notifications.svg" height="20" alt="" align="center" /> Bildirimler
- Sunucuya yeni film ya da takip ettiğin dizinin yeni bölümü eklenince bildirim[^push]
- Takip ettiğin dizinin yeni bölümü 24 saat içinde çıkacaksa hatırlatma[^push]
- Yakında sunucunda duyuruları: "25 Aralık'ta yayında", ertelenirse "15 Ocak'a ertelendi" ve o gün "Bugün yayında"[^push]
- Uygulama içinde bildirim merkezi; hangi bildirimleri istediğini Profil → Bildirimler'den seçersin

### <img src="docs/readme_icons/together.svg" height="20" alt="" align="center" /> Birlikte
- Birlikte izle: bir oda aç, arkadaşın kendi cihazından katılsın. Oynatma, duraklatma ve sarma ikinizde aynı anda olur
- Misafir hesabı: sunucu seninse arkadaşına geçici, yalnızca izleyebilen bir hesap aç[^push]
- Uzaktan kumanda: televizyonda ya da bilgisayarda açık Jellyfin'i telefonundan yönet

### <img src="docs/readme_icons/devices.svg" height="20" alt="" align="center" /> iPhone ve iPad
- iOS'a özgü arayüz; iPad'de iki sütunlu, geniş düzen
- Ana ekran widget'ı: İzlemeye devam et
- Birden fazla sunucu ve kullanıcı arasında hızlı geçiş, profil fotoğrafı
- Tercihlerin Jellyfin hesabında saklanır; yeni cihaza giriş yapınca geri gelir
- Türkçe, İngilizce ve Almanca

### Destekçi paketi
Poyraz Player ücretsiz ve öyle kalacak. İsteyen, Profil → Geliştiriciyi destekle'den tek seferlik küçük bir ödemeyle projeye destek olabilir; karşılığında alternatif uygulama simgeleri, renk temaları, ana ekran temaları (Vitrin, Bugün, Akış) ve açılış animasyonları açılır. Uygulamadaki hiçbir özellik ücretli değildir.

[^seerr]: Sunucuda Seerr varsa.
[^tema]: Sunucuda [Poyraz Tema](#sunucuna-poyraz-tema-ekle) eklentisi varsa daha eksiksiz çalışır.
[^push]: Sunucuda [Poyraz Tema](#sunucuna-poyraz-tema-ekle) eklentisi gerekir.
[^segment]: Sunucuda Intro Skipper gibi bir eklenti gerekir.
[^trickplay]: Sunucunun kütüphane ayarlarında önizleme resimleri (trickplay) açıksa.

## Sunucuna Poyraz Tema ekle

Poyraz Player yalın bir Jellyfin sunucusuyla eksiksiz çalışır. Sunucunun yöneticisiysen, ücretsiz **Poyraz Tema** eklentisiyle (Jellyfin 12) şunlar da gelir:

- **Tema müziği ve fragmanlar:** Eksik olanları bulup sunucuya ekler. Film ve dizi sayfaları canlanır.
- **Kilit ekranı bildirimleri:** Yeni eklenenler, takip edilen dizilerin yeni bölümleri ve yarın çıkacak bölümler. Apple hesabı, anahtar ya da ek kurulum gerekmez.
- **Yakında sunucunda:** Yönetim Paneli'nden bir film ya da dizi seçip "25 Aralık'ta sunucuda" diye duyurursun. Herkesin ana sayfasında görünür, fragmanı izlenebilir, o gün bildirim gider. Tarihi değiştirirsen herkese "ertelendi" haberi gider.
- **Gün gelene kadar kilit:** Duyurduğun filmi önceden sunucuya koyabilirsin. Yöneticiler dışında kimse göremez ve oynatamaz, duyuru günü kendiliğinden açılır.

**Kurulum:** Jellyfin'de Yönetim Paneli → Eklentiler → Depoları Yönet'e şu adresi ekle, eklenti listesinden **Poyraz Tema**'yı kur ve Jellyfin'i yeniden başlat:

```
https://raw.githubusercontent.com/poyrazsenn/poyrazplayer/plugin-repo/manifest.json
```

Ayarlar Yönetim Paneli → Eklentiler → Poyraz Tema'da: bildirimleri aç ya da kapat, kendine deneme bildirimi gönder, Seerr'i bağla, Yakında duyurularını yönet.

<details>
<summary>Bildirimler nasıl gidiyor, güvenli mi?</summary>

Bildirimler, Poyraz Player'ın Apple anahtarını tutan Poyraz Push geçidi üzerinden telefona gider:

```
Jellyfin + Poyraz Tema ──▶ Poyraz Push geçidi ──▶ Apple ──▶ iPhone
```

- Telefonun Apple bildirim kimliği Jellyfin'e yazılmaz; sunucu yalnızca o cihaza özel bir anahtar tutar.
- Geçit bildirim metinlerini saklamaz ve kaydetmez; cihaz başına saatlik ve günlük sınırı vardır.
- Uygulamada bildirimleri kapatınca cihazın kaydı geçitten silinir.

Her kullanıcı yalnızca erişebildiği kütüphanelerden bildirim alır.

</details>

## Sık sorulanlar

<details>
<summary>Uygulamada film yok, nereden izleyeceğim?</summary>

Poyraz Player kendi başına içerik sunmaz; Jellyfin sunucundaki filmleri ve dizileri oynatır. Jellyfin'i kendi bilgisayarına ya da sunucuna ücretsiz kurabilirsin: [jellyfin.org](https://jellyfin.org).

</details>

<details>
<summary>Video açılmıyor ya da takılıyor</summary>

Önce uygulamada oynatıcının menüsündeki **Dosya bilgisi**'ne bak: dosyanın doğrudan mı oynadığını, sunucuda mı dönüştürüldüğünü gösterir. Dışarıdan bağlanıyorsan sunucunun yükleme hızı yetmeyebilir; filmi indirip izlemek ya da kaliteyi 720p'ye düşürmek çoğu zaman çözer. Sorun sürerse aşağıdan bildir.

</details>

<details>
<summary>Plex ya da Emby'de çalışıyor mu?</summary>

Hayır, yalnızca Jellyfin. Emby desteği ileride gelebilir; Plex planlanmıyor.

</details>

<details>
<summary>SideStore'dan kurmuştum</summary>

SideStore ile dağıtım 3.0.2 ile sona erdi; yeni sürümler yalnızca App Store'dan geliyor. App Store sürümünü kurup giriş yapınca ayarların Jellyfin hesabından geri gelir; yalnızca indirdiklerini yeniden indirmen gerekir.

</details>

## Sırada ne var

| Sürüm | Planlanan |
| --- | --- |
| 4.1 · Seerr ve AirPlay | Seerr'e kendi hesabınla giriş, sezon seçerek isteme, AirPlay ve resim içinde resim |
| 5.0 · Akıllı keşif | Zevkine göre öneriler, arşivinde unutulanlar, izleme geçmişinden keşif |
| 5.1 · İzleme deneyimi | Altyazı çevirisi, çift altyazı, uyku zamanlayıcısı ve daha fazlası |
| 5.2 · Sunucunun kontrol paneli | Sunucuyu uygulamadan yönetme: kullanıcılar, kütüphane taraması, sunucu sağlığı |

Her sürümde nelerin değiştiği: [Sürüm notları](RELEASE_NOTES.md)

## Hata bildirimi ve öneriler

[Issues](https://github.com/poyrazsenn/poyrazplayer/issues) sayfasından yaz. Uygulama sürümünü (Profil sayfasının en altında), iPhone/iPad modelini ve iOS sürümünü ekle. **Sunucu adresini, şifreni ya da API anahtarını paylaşma**; ekran görüntülerinde de bunları kapat.

## Gizlilik

Analiz, reklam ya da izleme kodu yoktur; hesabın ve izleme geçmişin yalnızca kendi sunucunda durur. Uygulama senin Jellyfin ve Seerr sunucunla, bölüm takvimi için TVmaze, afişler için TMDB, fragman açınca YouTube ve ayar dosyası için GitHub ile konuşur. Bildirimleri açarsan telefonunun Apple bildirim kimliği bildirim geçidinde saklanır; bildirimlerin içeriği saklanmaz. Ayrıntılar: [Gizlilik politikası](docs/gizlilik.md)

## Geliştiriciler için

Poyraz Player açık kaynaktır. Kaynaktan derleme, dallar ve otomatik derlemeler: [docs/GELISTIRME.md](docs/GELISTIRME.md)

## Lisans

[GNU AGPL-3.0](LICENSE)

## Teşekkürler

[Jellyfin](https://jellyfin.org) · [Seerr](https://github.com/seerr-team/seerr) · [mpv](https://mpv.io) · [media_kit](https://github.com/media-kit/media-kit) · [background_downloader](https://pub.dev/packages/background_downloader) · [TVmaze](https://www.tvmaze.com) · [TMDB](https://www.themoviedb.org)

Bu ürün TMDB API'sini kullanır ancak TMDB tarafından onaylanmamıştır.
