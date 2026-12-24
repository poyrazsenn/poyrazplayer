# 2028 yılbaşı açılışı: gece yarısı (demo, uygulamada değil)

Bulutların üstünde karlı bir P, arkasında ay saati. Yelkovan 12'ye gelince çan vurur, P'nin üçgeninde ışık yanar,
havai fişekler patlar; "MUTLU YILLAR 2028" ve "POYRAZ PLAYER" belirir, kamera ışığın içinden uygulamaya girer.
Süre 5,2 sn; gece yarısı 1,50, dalış 3,55, uygulamanın açılışı 4,40–5,12, son vuruş 5,01. sn. Hedef sürüm: 5.2.

Önceden çizilmiş filmdir. Bulut, ışık ve metal harfleri `bulut.c` çizer (kendi hacimsel çizicimiz), sahneyi `kare.py`,
kamerayı ve zamanlamayı `film.py`, ay saatini `aysaat.py`, harfleri `sdf.py`, sesi `ses.py`, filmi `birles.py` kurar.

1. `gcc -O3 -march=native -ffast-math -fopenmp -shared -fPIC bulut.c -o bulut.so -lm`
2. Yazı tipleri (Google Fonts, OFL): `font/limelight.ttf` (başlıklar), `font/cinzel.ttf` (saat rakamları)
3. `python3 sdf.py`, sonra `python3 film.py 720 1558 82 son "range(150)"`, `python3 jingle.py` (A: özgün ezgi, B: Jingle Bells, 1857, kamu malı; yardımcılar `ses.py` içinde), `python3 birles.py`

Gürültü temizleme için `pip install bpy` içindeki OpenImageDenoise kullanılır. Yollar üretim makinesine göredir.
Uygulamaya alınırken: 60 kare/sn yeniden çiz, sondaki ana sayfa yerine sis dağılırken filmi saydamlaştır (`kare` içindeki `a`), "MUTLU YILLAR" yazısını
İngilizce ve Almanca için de çiz (`dilek`).
