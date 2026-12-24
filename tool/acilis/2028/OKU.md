# 2028 yılbaşı açılışı: gece yarısı

Bulutların üstünde karlı bir P, arkasında ay saati. Yelkovan 12'ye gelince çan vurur, P'nin üçgeninde ışık yanar,
havai fişekler patlar; "MUTLU YILLAR 2028" ve "POYRAZ PLAYER" belirir. Sonunda üçgen ışıkla dolar ve pencereye dönüşür,
kamera içine dalarken pencereden uygulama görünür (öteki açılışlarla aynı geçiş, `shaders/acilis_ortak.glsl`).
Süre 5,2 sn; gece yarısı 1,50, üçgenin dolması 3,84, dalış 3,98–5,09, son vuruş 5,01. sn.

Önceden çizilmiş bir filmdir: 1080×2338, 60 kare/sn. Uygulamada oynatan kod `lib/splash.dart` ve `lib/splash_film.dart`.

## Çizim

| Dosya | İş |
| --- | --- |
| `bulut.c`, `hacim16.c` | Hacimsel bulut, ışık, metal harf, gökyüzü ve renk (`hacim16.c`: 16 ışını birlikte yürütür, AVX-512) |
| `sahne.py` | Ölçüler, kamera, zamanlama, havai fişek, kar, dillere göre metin (`DIL`) |
| `hacim.py` | 1. geçiş: bulutlar, 720×1558, ham olarak `ham/` klasörüne |
| `son.py`, `film.py` | 2. geçiş: komşu karelerle titreme giderme, 1080×2338 P ve harfler, hareket bulanıklığı, renk → `kare/<dil>/` |
| `birles.py` | `demo`: örnek ana sayfa ve sesle izlenecek mp4 (H.264); `uygulama`: uygulamanın oynattığı sessiz film (HEVC) |
| `acik.py` | Pencerenin şekli: P'nin açıklığı, kar dahil (`acik.npy`) |
| `bilgi.py` | Uygulamanın okuduğu `film.json`: süreler, pencerenin şekli ve her karedeki yeri |
| `aysaat.py`, `sdf.py` | Ay saati ve harflerin uzaklık alanları |
| `jingle.py`, `ses.py` | Yılbaşı ezgisi (A: özgün, seçilen) |

1. `gcc -O3 -march=native -ffast-math -fopenmp -shared -fPIC bulut.c -o bulut.so -lm`
2. `font/limelight.ttf` ve `font/cinzel.ttf` (Google Fonts, OFL), `python3 sdf.py`, `python3 jingle.py`
3. `python3 acik.py`, `python3 hacim.py ham "range(0,307)"` (2 çekirdekte yaklaşık 20 dk)
4. `python3 film.py tr "range(0,305)"` (yaklaşık 25 dk); öteki diller yalnız yazının göründüğü kareler: `python3 film.py en "range(123,256)"`
5. `ev/<dil>.png`: örnek ana sayfa (store_shots.yml çıktısı `iphone-home.png`); `python3 birles.py tr demo`, `python3 birles.py tr uygulama`, `python3 bilgi.py`

Gürültü giderme `pip install bpy` içindeki OpenImageDenoise ile yapılır. Başka bir yıl için: `python3 film.py tr "range(0,305)" 2029`.

## Uygulamaya verme

Klasör: `film.json`, `ses.m4a`, her dil için `<dil>.mp4` ve `<dil>.jpg` (Ayarlar'daki kapak). `sidestore` dalında `acilis/2028/` içine konur,
`config.json`'a `splash_film.dart` içindeki örnekteki gibi "acilis" satırı eklenir. "indir" gününden sonra telefonlar filmi Wi-Fi'de indirir;
film 24 Aralık – 3 Ocak arasında kendiliğinden oynar. Uygulama güncellemesi gerekmez. Hazır dosyalar `film-2028` dalında.
