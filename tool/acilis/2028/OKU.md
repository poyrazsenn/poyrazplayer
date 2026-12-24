# 2028 yılbaşı açılışı: gece yarısı

Bulutların üstünde karlı bir P, arkasında ay saati. Yelkovan 12'ye gelince çan vurur, P'nin üçgeninde ışık yanar,
havai fişekler patlar; "MUTLU YILLAR 2028" ve "POYRAZ PLAYER" belirir, kamera ışığın içinden uygulamaya girer.
Süre 5,2 sn; gece yarısı 1,50, dalış 3,55, uygulamanın açılışı 4,40–5,12, son vuruş 5,01. sn.

Önceden çizilmiş bir filmdir: 1080×2338, 60 kare/sn. Uygulamada oynatan kod `lib/splash.dart` ve `lib/splash_film.dart`.

## Çizim

| Dosya | İş |
| --- | --- |
| `bulut.c`, `hacim16.c` | Hacimsel bulut, ışık, metal harf, gökyüzü ve renk (`hacim16.c`: 16 ışını birlikte yürütür, AVX-512) |
| `sahne.py` | Ölçüler, kamera, zamanlama, havai fişek, kar, dillere göre metin (`DIL`) |
| `hacim.py` | 1. geçiş: bulutlar, 720×1558, ham olarak `ham/` klasörüne |
| `son.py`, `film.py` | 2. geçiş: komşu karelerle titreme giderme, 1080×2338 P ve harfler, hareket bulanıklığı, renk → `kare/<dil>/` |
| `birles.py` | `demo`: örnek ana sayfa ve sesle izlenecek mp4 (H.264); `uygulama`: uygulamanın oynattığı sessiz film (HEVC) |
| `gecis.py` | Uygulamadaki sis geçişinin (`shaders/acilis_sis.frag`) aynısı, göz kontrolü için |
| `aysaat.py`, `sdf.py` | Ay saati ve harflerin uzaklık alanları |
| `jingle.py`, `ses.py` | Yılbaşı ezgisi (A: özgün, seçilen) |

1. `gcc -O3 -march=native -ffast-math -fopenmp -shared -fPIC bulut.c -o bulut.so -lm`
2. `font/limelight.ttf` ve `font/cinzel.ttf` (Google Fonts, OFL), `python3 sdf.py`, `python3 jingle.py`
3. `python3 hacim.py ham "range(0,308)"` (2 çekirdekte yaklaşık 20 dk)
4. `python3 film.py tr "range(0,308)"` (yaklaşık 25 dk); öteki diller yalnız yazının göründüğü kareler: `python3 film.py en "range(123,247)"`
5. `ev/<dil>.png`: örnek ana sayfa (store_shots.yml çıktısı `iphone-home.png`); `python3 birles.py tr demo`, `python3 birles.py tr uygulama`

Gürültü giderme `pip install bpy` içindeki OpenImageDenoise ile yapılır. Başka bir yıl için: `python3 film.py tr "range(0,308)" 2029`.

## Uygulamaya verme

`cikti/` klasöründeki filmler (`tr.mp4`…), kapaklar (`tr.jpg`…) ve `ses.m4a` sidestore dalında `acilis/2028/` klasörüne konur, `config.json`'a
`splash_film.dart` başındaki örnekteki gibi "acilis" satırı eklenir. "indir" gününden sonra telefonlar filmi Wi-Fi'de indirir;
film 24 Aralık – 3 Ocak arasında kendiliğinden oynar. Uygulama güncellemesi gerekmez.
