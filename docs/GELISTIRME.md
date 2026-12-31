# Poyraz Player — geliştirme

Kaynaktan derlemek ya da projeye katkı vermek isteyenler için. Uygulamayı kullanmak için bunlara gerek yok: [App Store](https://apps.apple.com/app/id6846407249)'dan indirmen yeter.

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
| [`ios.yml`](../.github/workflows/ios.yml) | Her gönderim | Kodu analiz eder, macOS'ta derler |
| [`testflight.yml`](../.github/workflows/testflight.yml) | `lib/version.dart` değişince | Uygulamayı imzalar, TestFlight'a yükler |
| [`appstore.yml`](../.github/workflows/appstore.yml) | `appstore/` değişince | App Store sayfasını günceller |
| [`appstore-submit.yml`](../.github/workflows/appstore-submit.yml) | `appstore/GONDER` değişince | Sürümü App Review'a gönderir |
| [`plugin.yml`](../.github/workflows/plugin.yml) | Eklenti kaynağı değişince | Eklentiyi derler, yayınlar, manifesti günceller |

İmzalama App Store Connect API anahtarıyla yapılır; anahtarlar yalnızca GitHub Secrets'ta durur.

<details>
<summary>Sürüm çıkarma ve çeviriler</summary>

**Sürüm çıkarma**
1. `RELEASE_NOTES.md`'nin en üstüne yeni sürümün notlarını yaz (`- **Başlık:** açıklama`). Kararlı sürümlerde İngilizcesini `RELEASE_NOTES.en.md`'ye de ekle.
2. `lib/version.dart` (`kVersion`) ve `pubspec.yaml` (`version`) numarasını artır.
3. Gönder; TestFlight derlemesi kendiliğinden başlar.

**Çeviriler**

Arayüz Türkçe yazılır; İngilizce ve Almanca karşılıklar `tool/l10n/tr_en_de.py` dosyasındadır. Yeni bir metin ekleyince karşılığını oraya yaz ve sözlükleri üret:

```bash
python3 tool/l10n/gen.py
```

</details>
