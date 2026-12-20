"""Destekçi paketi: alternatif uygulama simgeleri (1024 px) → ios_icons/<Ad>.png.
Bugünkü simgeyle aynı ölçü: P, 100'lük çizimde ×7, 162 px kaydırılmış; zeminde hafif çapraz geçiş."""
from PIL import Image, ImageDraw

S = 4  # kenar yumuşatma için 4 kat büyük çiz
N = 1024 * S
ICONS = {
    # ad: (zemin sol üst, zemin sağ alt, P, üçgen)
    'Gece': ((30, 52, 82), (12, 22, 38), (245, 245, 247), (143, 211, 255)),
    'Acik': ((250, 250, 252), (226, 226, 232), (16, 16, 20), (232, 119, 46)),
    'Orman': ((30, 58, 42), (10, 26, 18), (245, 245, 247), (155, 231, 180)),
    'Lavanta': ((46, 34, 74), (20, 14, 34), (245, 245, 247), (201, 181, 255)),
    'Altin': ((36, 36, 40), (11, 11, 13), (231, 199, 122), (245, 245, 247)),
}


def pt(x, y):
    return ((162 + x * 7) * S, (162 + y * 7) * S)


def draw(top, bottom, p, tri):
    im = Image.new('RGB', (N, N))
    # çapraz geçiş: sol üst → sağ alt
    row = Image.new('RGB', (2 * N, 1))
    for i in range(2 * N):
        t = i / (2 * N - 1)
        row.putpixel((i, 0), tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    for y in range(N):
        im.paste(row.crop((y, 0, y + N, 1)), (0, y))
    d = ImageDraw.Draw(im)
    # P: gövde + üst dikdörtgen + yarım daire
    d.rectangle([pt(22, 14), pt(40, 86)], fill=p)
    d.rectangle([pt(22, 14), pt(56, 66)], fill=p)
    d.ellipse([pt(30, 14), pt(82, 66)], fill=p)
    # oynat boşluğu (zeminin o noktadaki rengi) ve içindeki üçgen
    hole = tuple(round(a + (b - a) * ((pt(52, 40)[0] + pt(52, 40)[1]) / (2 * N - 1))) for a, b in zip(top, bottom))
    d.polygon([pt(44, 27), pt(69, 40), pt(44, 53)], fill=hole)
    d.polygon([pt(47, 32.5), pt(61.5, 40), pt(47, 47.5)], fill=tri)
    return im.resize((1024, 1024), Image.LANCZOS)


for name, (a, b, p, tri) in ICONS.items():
    draw(a, b, p, tri).save(f'ios_icons/{name}.png')
    print('ios_icons/%s.png' % name)

# uygulama içi önizlemeler (Ayarlar → Geliştiriciyi destekle)
import os
os.makedirs('assets/alt_icons', exist_ok=True)
Image.open('assets/icon.png').convert('RGB').resize((180, 180), Image.LANCZOS).save('assets/alt_icons/Varsayilan.png')
for name in ICONS:
    Image.open(f'ios_icons/{name}.png').resize((180, 180), Image.LANCZOS).save(f'assets/alt_icons/{name}.png')
print('assets/alt_icons/*.png')
