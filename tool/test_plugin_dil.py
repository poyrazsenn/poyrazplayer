#!/usr/bin/env python3
"""Poyraz Tema'nın ayar sayfasındaki İngilizce sözlük eksiksiz mi? (plugin.yml çalıştırır; ağ gerektirmez)
Sayfada görünen her yazının ve sunucunun sayfaya yazdığı her nedenin EN tablosunda karşılığı olmalı."""
import glob, os, re, sys

KOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'server-plugin', 'Jellyfin.Plugin.PoyrazTema')
sayfa = open(os.path.join(KOK, 'Configuration', 'configPage.html'), encoding='utf-8').read()
LIT = r"'((?:\\.|[^'\\\n])*)'"
coz = lambda x: x.replace("\\'", "'").replace('\\\\', '\\')
hata = []

i = sayfa.index('var EN = {'); j = sayfa.index('\n            };', i)
EN = {coz(a): coz(b) for a, b in re.findall(rf"^\s*{LIT}: {LIT},?$", sayfa[i:j], re.M)}
satir = sum(1 for l in sayfa[i:j].split('\n')[1:] if l.strip() and not l.strip().startswith('//'))
if satir != len(EN):
    hata.append(f'tabloda okunamayan ya da iki kez yazılmış satır var: {satir} satır, {len(EN)} karşılık')
html, js = sayfa[:sayfa.index('<script')], sayfa[sayfa.index('<script'):i] + sayfa[j:]
js = re.sub(r'^\s*(//.*|/\*.*\*/)$', '', js, flags=re.M)


def var(t, yer):
    if t not in EN:
        hata.append(f'{yer}: İngilizcesi yok: {t[:110]}')


# ---- sayfanın gövdesi ----
duz = lambda x: re.sub(r'\s+', ' ', x).strip()
isaretli = re.compile(r'<(\w+)(?=[^>]*\sdata-t[\s>])[^>]*>(.*?)</\1>', re.S)
for m in isaretli.finditer(html):
    var(duz(m[2]), 'sayfa')
for t in re.findall(r'placeholder="([^"]*)"', html):
    if not t.startswith('http'):
        var(t, 'ipucu')
kalan = [duz(x) for x in re.sub(r'<[^>]+>', '\n', isaretli.sub('', html[html.index('<body'):])).split('\n') if duz(x)]
hata += [f'sayfa: data-t işareti yok: {t[:110]}' for t in kalan if t not in ('Poyraz Tema', '1080p')]

# ---- betik ----
for t in re.findall(rf"\bT\({LIT}", js):
    var(coz(t), 'betik')
for t in re.findall(LIT, js):
    if re.search('[çğıöşüÇĞİÖŞÜ]', t):
        var(coz(t), 'betik')
for m in re.finditer(r'\bT\(([^()]*\?[^()]*)\)', js):
    for t in re.findall(rf"[?:]\s*{LIT}", m[1]):
        var(coz(t), 'betik')

# ---- sunucunun sayfaya yazdığı nedenler ----
cs = {os.path.relpath(p, KOK): re.sub(r'^\s*//.*$', '', open(p, encoding='utf-8').read(), flags=re.M) for p in glob.glob(KOK + '/**/*.cs', recursive=True) if '/obj/' not in p and '/bin/' not in p}
neden = re.compile(r'(?:BadRequest\((?:why \?\? )?|\berror = |\bwhy = |Rec\([^;\n]*?null, null, |InvalidOperationException\((?:string\.IsNullOrEmpty\(last\) \? )?|\?\? |return (?=")|, )\$?"((?:\\.|[^"\\])*)"')
for p, s in cs.items():
    if p.endswith(('GuestController.cs', 'PushService.cs', 'Dil.cs', 'Scoring.cs', 'Program.cs')):
        continue  # misafir nedenlerini uygulama gösterir; bildirim metinleri ve günlük kendi dilinde
    for t in neden.findall(s):
        if not re.search(r'[çğıöşüÇĞİÖŞÜ]|gerekli|fragman', t) or 'Dil.T("' + t in s:
            continue
        t = re.sub(r'\{[^}]*\}', '{n}', t)
        if t not in EN and t.rstrip(': ') not in EN:
            hata.append(f'{p}: İngilizcesi yok: {t[:110]}')

# ---- tablo ----
butun = js + html + '\n'.join(cs.values())
for tr, en in EN.items():
    if {*re.findall(r'\{\w\}', tr)} != {*re.findall(r'\{\w\}', en)}:
        hata.append(f'yer tutucular farklı: {tr[:80]}')
    if re.search('[çğışÇĞİŞ]', en) or not en.strip():
        hata.append(f'İngilizcesi Türkçe kalmış: {en[:80]}')
    ara = tr.replace("'", "\\'")
    if ara not in js and tr not in butun and tr not in duz(html) and tr.replace('{n}', '{timeout.TotalMinutes:0}') not in butun and tr not in ('Film', 'Dizi'):
        hata.append(f'artık kullanılmıyor: {tr[:110]}')

for h in hata:
    print('✗', h)
print(f'{len(EN)} yazı, {len(hata)} sorun')
sys.exit(1 if hata else 0)
