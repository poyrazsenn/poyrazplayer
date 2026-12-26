"""App Store görselleri: gerçek ekran (test/store_shots_test.dart çıktısı) + başlık.
Kullanım: python3 tool/store/frame.py <ekranlar> <görseller> <yazı tipleri> <çıktı>"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

SHOTS, ART, FONTS, OUT = sys.argv[1:5]
# ekran, arka plan, {dil: (başlık, alt satır)}
PAGES = [
    ('explore', 'fener', {
        'en': ("Watch what you have.\nRequest what you don't.", 'The Jellyfin player with Seerr built in'),
        'tr': ('Arşivindekini izle.\nOlmayanı iste.', 'Seerr desteği içinde gelen Jellyfin oynatıcısı'),
        'de': ('Schau, was du hast.\nFrag an, was fehlt.', 'Der Jellyfin-Player mit Seerr an Bord')}),
    ('request', 'orman', {
        'en': ('One tap sends\nthe request', 'Straight to your own Seerr server'),
        'tr': ('Tek dokunuşla\nisteğin yolda', 'İstek doğrudan kendi Seerr sunucuna gider'),
        'de': ('Ein Tipp, und die\nAnfrage ist raus', 'Direkt an deinen eigenen Seerr-Server')}),
    ('home', 'tuz', {
        'en': ('Your Jellyfin library,\nbeautifully simple', 'Movies, shows and where you left off'),
        'tr': ('Jellyfin arşivin,\nen sade hâliyle', 'Filmler, diziler ve kaldığın yer'),
        'de': ('Deine Mediathek,\nschön einfach', 'Filme, Serien und wo du aufgehört hast')}),
    ('search', 'vagon', {
        'en': ("Search finds it,\neven if you don't have it", 'Your server and Seerr, side by side'),
        'tr': ('Aradığın sende\nyoksa da bulur', 'Sunucun ve Seerr aynı aramada'),
        'de': ('Die Suche findet\nauch, was dir fehlt', 'Dein Server und Seerr nebeneinander')}),
    ('status', 'kuzey', {
        'en': ("Follow it until\nit's ready", 'Pending, downloading, ready to play'),
        'tr': ('Hazır olana kadar\ntakip et', 'Onay bekliyor, indiriliyor, hazır'),
        'de': ('Verfolge sie,\nbis sie bereit ist', 'Wartet, lädt, bereit')}),
    ('top10', 'liman', {
        'en': ("See what's trending\nand what you have", 'Daily Top 10 for movies and shows'),
        'tr': ('Bugün ne konuşuluyor,\nsende hangisi var', 'Filmler ve diziler için günün Top 10 listesi'),
        'de': ('Was heute läuft und\nwas du schon hast', 'Tägliche Top 10 für Filme und Serien')}),
    ('who', 'mavi', {
        'en': ('Your movies, even on\nthe profile screen', "What's new today comes first"),
        'tr': ('Profil seçerken bile\nkendi filmlerin', 'Bugün eklenen film en başta durur'),
        'de': ('Deine Filme, schon\nbei der Profilwahl', 'Was heute neu ist, steht vorn')}),
    ('splash', 'kor', {  # Apple 2.3.3: açılış görseli olabilir ama görsellerin çoğu uygulamayı kullanırken göstermeli
        'en': ('A big entrance,\nevery time', 'Turn the sound off or pick the classic one'),
        'tr': ('Her açılışta\nküçük bir gösteri', "Sesini kapat ya da Klasik'i seç"),
        'de': ('Ein großer Auftritt\nbei jedem Start', 'Ton abschaltbar, klassische Version wählbar')}),
]
DEV = {  # tuval, ekran genişliği, ekranın üstü, köşe, çerçeve, başlık/alt satır boyu, pt başına piksel
    'iphone': ((1290, 2796), 968, 640, 128, 16, 104, 44, 968 / 390),
    'ipad': ((2064, 2752), 1620, 560, 52, 26, 124, 54, 1620 / 1032),
}


def font(size, w):
    f = ImageFont.truetype(f'{FONTS}/Inter.ttf', size)
    f.set_variation_by_axes([32, w])
    return f


def mask(size, r):
    m = Image.new('L', (size[0] * 2, size[1] * 2), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, size[0] * 2 - 1, size[1] * 2 - 1), r * 2, fill=255)
    return m.resize(size, Image.LANCZOS)


def back(k, size):
    """Yapımın görselinden bulanık, koyu zemin"""
    a = Image.open(f'{ART}/{k}-l.jpg').convert('RGB')
    s = max(size[0] / a.width, size[1] / a.height)
    a = a.resize((int(a.width * s / 8), int(a.height * s / 8)))
    x, y = (a.width - size[0] // 8) // 2, (a.height - size[1] // 8) // 2
    a = a.crop((x, y, x + size[0] // 8, y + size[1] // 8)).filter(ImageFilter.GaussianBlur(26)).resize(size, Image.BICUBIC)
    v = np.linspace(.62, .30, size[1], dtype=np.float32)[:, None, None]
    n = np.random.default_rng(1).normal(0, 1.1, (size[1], size[0], 1)).astype(np.float32)  # bantlaşmayı önler
    return Image.fromarray(np.clip(np.asarray(a, np.float32) * v + np.array([8, 8, 11], np.float32) + n, 0, 255).astype(np.uint8))


for dev, (size, sw, top, r, bez, fs, ss, pt) in DEV.items():
    for i, (shot, art, texts) in enumerate(PAGES, 1):
        if dev == 'ipad' and shot == 'top10':
            continue  # iPad'de ana sayfa görselinde zaten görünüyor
        bg = back(art, size)
        for lang, (title, sub) in texts.items():
            im = bg.copy()
            scr = Image.open(f'{SHOTS}/{lang}/{dev}-{shot}.png').convert('RGB')
            scr = scr.resize((sw, round(scr.height * sw / scr.width)), Image.LANCZOS)
            d = ImageDraw.Draw(scr)
            # durum çubuğu
            f, y = font(round(16.5 * pt), 600), round((23.5 if dev == 'iphone' else 13) * pt)
            left = 48 if dev == 'iphone' else 24
            d.text((left * pt, y), '9:41', font=f, fill='white', anchor='lm' if dev == 'ipad' else 'mm')
            bx, bw, bh = sw - (62 if dev == 'iphone' else 50) * pt, 25 * pt, 12 * pt
            d.rounded_rectangle((bx, y - bh / 2, bx + bw, y + bh / 2), 3.6 * pt, outline=(200, 200, 205), width=max(2, round(pt)))
            d.rounded_rectangle((bx + 2 * pt, y - bh / 2 + 2 * pt, bx + bw - 2 * pt, y + bh / 2 - 2 * pt), 2 * pt, fill='white')
            if dev == 'iphone':
                d.rounded_rectangle((sw / 2 - 60 * pt, 10 * pt, sw / 2 + 60 * pt, 44 * pt), 17 * pt, fill='black')
            # cihaz
            x = (size[0] - sw) // 2
            outer = (sw + 2 * bez, scr.height + 2 * bez)
            sh = Image.new('L', size, 0)
            sh.paste(150, (x - bez, top - bez + 26), mask(outer, r + bez))
            im.paste((0, 0, 0), (0, 0), sh.resize((size[0] // 8, size[1] // 8)).filter(ImageFilter.GaussianBlur(9)).resize(size))
            im.paste((74, 74, 80), (x - bez - 3, top - bez - 3), mask((outer[0] + 6, outer[1] + 6), r + bez + 3))
            im.paste((10, 10, 12), (x - bez, top - bez), mask(outer, r + bez))
            im.paste(scr, (x, top), mask(scr.size, r))
            # yazılar
            d = ImageDraw.Draw(im)
            t, room = fs, size[0] - 2 * (76 if dev == 'iphone' else 140)
            lines = title.split('\n')
            while max(font(t, 760).getlength(l) for l in lines) > room:
                t -= 2
            s = ss
            while font(s, 500).getlength(sub) > room:
                s -= 1
            lh, block = t * 1.12, len(lines) * t * 1.12 + ss * 1.5
            y = (top - bez - block) / 2 + 14
            for l in lines:
                d.text((size[0] / 2, y), l, font=font(t, 760), fill='white', anchor='ma')
                y += lh
            d.text((size[0] / 2, y + ss * .42), sub, font=font(s, 500), fill=(222, 222, 228), anchor='ma')
            os.makedirs(f'{OUT}/{lang}', exist_ok=True)
            im.save(f'{OUT}/{lang}/{dev}_{i}_{shot}.jpg', quality=92, subsampling=0)
