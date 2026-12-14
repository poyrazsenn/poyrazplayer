"""lib/*.dart içindeki çevrilecek metinleri çıkarır (yan yana yazılan metinleri birleştirir, kaçışları çözer)."""
import re, glob, json, sys

def literals(src):
    i, n = 0, len(src)
    out = []  # (start, end, value, has_interp)
    while i < n:
        c = src[i]
        if src.startswith('//', i):
            j = src.find('\n', i); i = n if j < 0 else j; continue
        if src.startswith('/*', i):
            j = src.find('*/', i); i = n if j < 0 else j + 2; continue
        raw = False
        if c == 'r' and i + 1 < n and src[i+1] in '\'"' and (i == 0 or not (src[i-1].isalnum() or src[i-1] == '_')):
            raw = True; i += 1; c = src[i]
        if c in '\'"':
            q = src[i:i+3] if src[i:i+3] in ("'''", '"""') else c
            j = i + len(q); val = []; interp = False; depth = 0
            while j < n:
                if not raw and src[j] == '\\':
                    e = src[j+1]
                    val.append({'n': '\n', 't': '\t', "'": "'", '"': '"', '\\': '\\', '$': '$'}.get(e, e)); j += 2; continue
                if not raw and src[j] == '$':
                    interp = True
                    if src[j+1] == '{':
                        # ${...} — iç içe metinleri atla
                        k = j + 2; d = 1
                        while k < n and d:
                            if src[k] == '{': d += 1
                            elif src[k] == '}': d -= 1
                            elif src[k] in '\'"':
                                qq = src[k]; k += 1
                                while k < n and src[k] != qq:
                                    k += 2 if src[k] == '\\' else 1
                            k += 1
                        val.append('\x00'); j = k; continue
                    val.append('$'); j += 1; continue
                if src.startswith(q, j): break
                val.append(src[j]); j += 1
            out.append((i, j + len(q), ''.join(val), interp)); i = j + len(q); continue
        i += 1
    # yan yana olanları birleştir
    merged = []
    for s in out:
        if merged and re.fullmatch(r'\s*', src[merged[-1][1]:s[0]]):
            a = merged[-1]; merged[-1] = (a[0], s[1], a[2] + s[2], a[3] or s[3])
        else:
            merged.append(s)
    return merged

def ui(v):
    if not v.strip() or '\x00' in v or '$' in v: return False
    if v.startswith(('http', '/', '&', '?', 'package:', 'dart:', '#', '%', 'MediaBrowser', 'Videos')): return False
    if re.fullmatch(r'[a-z0-9_\-\.:|,]+', v): return False
    if re.fullmatch(r'[\W\d_]+', v): return False
    if re.fullmatch(r'[A-Z][A-Za-z0-9]*(,[A-Z][A-Za-z0-9]*)*', v) and not re.search('[ğüşıöçĞÜŞİÖÇ]', v):
        return v in SINGLE
    if re.fullmatch(r'[A-Za-z0-9_]+(\|[A-Za-z]+)+', v): return False   # SortName|Ascending
    return bool(re.search(r'[A-Za-zğüşıöçĞÜŞİÖÇ]', v))

SINGLE = set('Oynat Profil Kaydet Tamam Sil Ara Filmler Diziler Listem Kapat Vazgeç Bitti Temizle Devam Bölüm Sezon Fragman Benzerleri Detaylar Koleksiyon Seri Kişiler Oyuncular Yakında Keşfet Kütüphane Filtreler Hepsi Yeni Sıralama Kapalı Orijinal Stereo Mono Hata Hazır Alt Yukarı Gama Kontrast Doygunluk Parlaklık Beyaz Sarı Gölge Geri Dil Otomatik Yönetici Seerr Bugün Dün Yarın Özel Özeller Bilinmiyor Tüm Diğer Film Dizi Bilgi Ayrıntılar Türler Stüdyo Süre Yayın Doğum Ölüm'.split())
SKIP_FILES = ('l10n', '.g.dart', 'version.dart')
keys = {}
for f in sorted(glob.glob('lib/*.dart')):
    if any(x in f for x in SKIP_FILES): continue
    src = open(f).read()
    for s, e, v, it in literals(src):
        if it: continue
        if ui(v): keys.setdefault(v, f)
json.dump(keys, open(sys.argv[1], 'w'), ensure_ascii=False, indent=0)
print(len(keys), 'anahtar')
