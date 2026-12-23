# 2028 yılbaşı açılışı: folyo balonlar (demo, uygulamada değil)

Sabah güneşi vuran duvarın önünde 2027 balonları yükselir, 7 patlar, yerine altın 8 şişer; Poyraz Player balonları gelir,
P'nin üçgeni patlar ve kamera oradan uygulamaya girer. Süre 4,4 sn. Hedef sürüm: 5.2.

Önceden çizilmiş filmdir (Blender Cycles), gölgelendirici değildir. Üretim sırası, bir çalışma klasöründe:

1. `gcc -O3 -march=native -ffast-math -shared -fPIC sim.c -o sim.so -lm` (balon fiziği)
2. Yazı tipi: Google Fonts Fredoka, wght 700 → `font/fredoka-b.ttf`
3. `uret.py` harfleri şişirir, `patla.py` patlayan parçaları hesaplar
4. `ciz.py gok2 720 1558 5 son "range(0,NK)"` kareleri çizer (`pip install bpy`)
5. `ses.py` sesi, `birles.py` filmi üretir

Kareler saydamdır: P'nin deliğinde alfa 0 olur, uygulama oradan görünür. Dosyalardaki yollar üretim makinesine göredir.
Uygulamaya alınırken: 60 kare/sn ve tam çözünürlükte yeniden çiz, alfa kanallı HEVC olarak paketle, yıl sayısı filme gömülüdür.
