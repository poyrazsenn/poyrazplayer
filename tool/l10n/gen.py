import sys
sys.path.insert(0, 'tool/l10n')
from tr_en_de import D
def lit(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$').replace('\n', '\\n') + "'"
for i, (code, name) in enumerate([('en', 'kEn'), ('de', 'kDe')]):
    out = ['// Bu dosya tool/l10n/gen.py ile üretilir. Türkçe metin → çeviri. "tekil|çoğul" biçimi {n} için.', '',
           f'const Map<String, String> {name} = {{']
    for tr, v in D.items():
        # aynısıysa gerek yok; ama Almancada boş kalırsa İngilizcesine düşer ("Film" → "Movie"), o yüzden yazılır
        if v[i] == tr and (code == 'en' or v[0] == tr): continue
        out.append(f'  {lit(tr)}: {lit(v[i])},')
    out.append('};\n')
    open(f'lib/l10n_{code}.dart', 'w').write('\n'.join(out))
    print(code, len(out) - 4)
