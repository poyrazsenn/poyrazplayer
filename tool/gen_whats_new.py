#!/usr/bin/env python3
"""RELEASE_NOTES.md'den lib/whats_new.g.dart üretir. İki şey çıkar:

1. kWhatsNew: yüklü sürümün kendi bölümündeki "Yenilikler" (küçük güncellemelerde alttan açılan pencere).
   Bölüm lib/version.dart'taki sürümle bulunur: 4.0.0-beta.16 → "## Poyraz Player 4.0 — beta 16".
   O bölümde "Yenilikler" yoksa (yalnızca düzeltme) liste boş kalır ve pencere açılmaz.
2. kHighlights ve kAllNews: büyük sürümün tanıtımı, "## Poyraz Player 4.0 · Birlikte" bölümünden.
   "Öne çıkanlar" ilk açılıştaki sayfaya, sonraki başlıklar "Tüm yenilikler" sayfasına gider;
   listenin altındaki *eğik satır* o grubun dipnotudur.

Madde biçimi:  - **Başlık:** açıklama <!--simge-->
Simge adı lib/welcome.dart'taki newsIcons anahtarıdır; yazılmamışsa başlıktan tahmin edilir.
Derlemede (GitHub Actions) otomatik çalışır; elle: python3 tool/gen_whats_new.py
"""
import re
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
notes = (root / 'RELEASE_NOTES.md').read_text(encoding='utf-8')
version = re.search(r"kVersion = '([^']+)'", (root / 'lib' / 'version.dart').read_text(encoding='utf-8')).group(1)

# simgesi yazılmamış madde için: anahtar kelime → simge (ilk eşleşen kazanır)
ICONS = [
    (r'bugün yayında', 'calendar'),
    (r'önizleme', 'trailer'),
    (r'kim izliyor|ilk sırada', 'preview'),
    (r'top 10', 'star'),
    (r'açılış animasyon', 'preview'),
    (r'yılbaşı', 'star'),
    (r'yakında sunucunda', 'calendar'),
    (r'afiş', 'bell'),
    (r'fragman', 'trailer'),
    (r'destekçi', 'heart'),
    (r'kumanda', 'tv'),
    (r'birlikte izle', 'people'),
    (r'misafir', 'guest'),
    (r'ertelendi', 'calendar'),
    (r'başka cihaza', 'devices'),
    (r'ana ekran', 'grid'),
    (r'duyuru sayfası', 'calendar'),
    (r'widget', 'grid'),
    (r'yaklaşan bölüm', 'calendar'),
    (r'kaldığın yer', 'sync'),
    (r'altyazı zamanlama', 'subtitles'),
    (r'dil desteği|dil seç', 'language'),
    (r'dosya bilgi', 'info'),
    (r'yeniden dene', 'retry'),
    (r'düzeltme', 'fix'),
    (r'bildirim ayar', 'settings'),
    (r'bildirim', 'bell'),
    (r'kütüphane düzen', 'grid'),
    (r'filtre', 'filter'),
    (r'açılış animasyon', 'intro'),
    (r'profil fotoğraf', 'photo'),
    (r'fragman', 'trailer'),
    (r'benzer', 'similar'),
    (r'pil', 'battery'),
    (r'web', 'web'),
    (r'tarih', 'calendar'),
    (r'keşfet', 'explore'),
    (r'önizleme', 'preview'),
    (r'ortak ayarlar', 'sync'),
    (r'kararlılık', 'speed'),
    (r'sidestore', 'update'),
    (r'güncelleme bildirimi', 'update'),
    (r'koleksiyon', 'library'),
    (r'top 10|popüler', 'top'),
    (r'yakında|takvim', 'calendar'),
    (r'seri sırası', 'order'),
    (r'gece modu', 'night'),
    (r'indir|çevrimdışı|offline', 'download'),
    (r'seerr|iste[kğ]', 'request'),
    (r'önizleme|trickplay|fragman', 'preview'),
    (r'sonraki|bölüm', 'next'),
    (r'altyazı', 'subtitles'),
    (r'ipad|tablet|ekran|arayüz|tasarım', 'layout'),
    (r'oyuncu|kişi', 'person'),
    (r'tara|kütüphane', 'library'),
    (r'sürüm|güncelle', 'update'),
    (r'ses|müzik', 'audio'),
    (r'hız|performans', 'speed'),
]


def icon_for(text: str) -> str:
    t = text.lower()
    for pat, key in ICONS:
        if re.search(pat, t):
            return key
    return 'star'


def clean(s: str) -> str:
    s = re.sub(r'<!--.*?-->', '', s)
    s = re.sub(r'\*\*(.+?)\*\*', r'\1', s)
    s = s.replace('`', '')
    s = re.sub(r'\[(.+?)\]\(.+?\)', r'\1', s)
    return s.strip()


def dart(s: str) -> str:
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$').replace('\n', ' ') + "'"


def pretty(v: str) -> str:
    """4.0.0-beta.9.1 → "4.0 beta 9.1" (uygulamadaki prettyVersion ile aynı)"""
    core, _, pre = v.partition('-')
    p = core.split('.')
    short = '.'.join(p[:2]) if len(p) > 2 and p[2] == '0' else core
    return f"{short} {pre.replace('.', ' ', 1)}".strip()


def norm(s: str) -> str:
    return re.sub(r'[\s—–-]+', ' ', s).strip().lower()


def item(line: str):
    """- **Başlık:** açıklama <!--simge-->  → (simge, başlık, açıklama)"""
    body = line[2:].strip()
    mark = re.search(r'<!--\s*([\w-]+)\s*-->', body)
    m = re.match(r'\*\*(.+?)\*\*\s*:?\s*(.*)', body)
    title, desc = (clean(m.group(1)).rstrip(':').strip(), clean(m.group(2)).lstrip(':').strip()) if m else (clean(body), '')
    if mark:
        return mark.group(1), title, desc
    ic = icon_for(title)
    return (ic if ic != 'star' else icon_for(desc)), title, desc


def groups(text: str):
    """Bölümdeki kalın başlıklar: [(ad, maddeler, dipnot)]"""
    out = []
    for line in text.splitlines():
        st = line.strip()
        if h := re.fullmatch(r'\*\*(.+?)\*\*:?', st):
            out.append([h.group(1).strip(), [], ''])
        elif out and st.startswith(('- ', '* ')):
            out[-1][1].append(item(st))
        elif out and (n := re.fullmatch(r'\*([^*].*?)\*', st)):
            out[-1][2] = clean(n.group(1))
    return out


# "## Poyraz Player 4.0 · Birlikte" → ('4.0', 'Birlikte', metin)
sections = []
for part in re.split(r'^## ', notes, flags=re.M)[1:]:
    title, _, text = part.partition('\n')
    ver, _, name = title.partition('·')
    sections.append((norm(re.sub(r'^Poyraz Player', '', ver.strip())), name.strip(), text))

cur = pretty(version)
mine = next((t for v, _, t in sections if v == norm(cur)), None)
if mine is None:
    print(f'UYARI: RELEASE_NOTES.md\'de {cur} bölümü yok, yenilikler penceresi boş kalır', file=sys.stderr)
small = next((g[1] for g in groups(mine or '') if g[0].lower() == 'yenilikler'), [])

# büyük sürüm: adı "·" ile yazılmış en yeni bölüm
big = next(((v, n, groups(t)) for v, n, t in sections if n), ('', '', []))
high = next((g[1] for g in big[2] if g[0] == 'Öne çıkanlar'), [])
full = [g for g in big[2] if g[0] != 'Öne çıkanlar' and g[1]]


def row(x) -> str:
    return '[' + ', '.join(dart(v) for v in x) + ']'


out = ['// OTOMATİK ÜRETİLDİ: tool/gen_whats_new.py, RELEASE_NOTES.md\'den. Elle düzenleme;',
       '// sürüm notlarını RELEASE_NOTES.md\'de yaz, derleme bu dosyayı yeniden üretir.',
       '',
       '/// Bu sürümün yenilikleri: [simge anahtarı, başlık, açıklama]',
       'const kWhatsNew = <List<String>>[',
       *(f'  {row(x)},' for x in small),
       '];',
       '',
       '/// Son büyük sürüm ve adı',
       f'const kBigVersion = {dart(big[0])};',
       f'const kBigName = {dart(big[1])};',
       '',
       '/// İlk açılıştaki sayfa: öne çıkanlar',
       'const kHighlights = <List<String>>[',
       *(f'  {row(x)},' for x in high),
       '];',
       '',
       '/// "Tüm yenilikler": (grup, maddeler, dipnot)',
       'const kAllNews = <(String, List<List<String>>, String)>[']
for name, items, note in full:
    out += [f'  ({dart(name)}, [', *(f'    {row(x)},' for x in items), f'  ], {dart(note)}),']
out.append('];')
(root / 'lib' / 'whats_new.g.dart').write_text('\n'.join(out) + '\n', encoding='utf-8')
print(f'{cur}: {len(small)} yenilik; {big[0]} {big[1]}: {len(high)} öne çıkan, toplam {sum(len(g[1]) for g in full)}', file=sys.stderr)
