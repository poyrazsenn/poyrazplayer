#!/usr/bin/env python3
"""Poyraz Tema eklenti deposunu (plugin-repo dalındaki manifest.json) günceller.
Kullanım (CI): python3 tool/update_plugin_manifest.py <repo> <sürüm> <zip yolu> <targetAbi>"""
import base64, datetime, hashlib, json, subprocess, sys

repo, ver, zp, abi = sys.argv[1:5]
GUID = '5eacc010-65b0-4df5-b3de-6958a110efcb'

def gh(*a, inp=None):
    return subprocess.run(['gh', 'api', *a], input=inp, capture_output=True, text=True, check=True).stdout

sha = None
try:
    cur = json.loads(gh(f'repos/{repo}/contents/manifest.json?ref=plugin-repo'))
    sha = cur['sha']
    man = json.loads(base64.b64decode(cur['content']).decode())
except subprocess.CalledProcessError:
    man = []

plug = next((p for p in man if p.get('guid') == GUID), None)
if plug is None:
    plug = {'guid': GUID, 'versions': []}
    man.append(plug)
plug.update({
    'name': 'Poyraz Tema',
    'description': 'The server side of Poyraz Player, a Jellyfin app for iPhone and iPad. Finds missing theme music and trailers, sends lock screen notifications, '
                   'and announces upcoming movies and shows. / Poyraz Player\'ın sunucu tarafı: eksik tema müziklerini ve fragmanları bulur, kilit ekranı '
                   'bildirimleri gönderir, gelecek film ve dizileri duyurur.',
    'overview': 'Theme music, trailers, lock screen notifications and announcements for Poyraz Player. / Poyraz Player için tema müziği, fragman, kilit ekranı bildirimi ve duyurular.',
    'owner': 'poyrazsenn',
    'category': 'General',
    'imageUrl': f'https://raw.githubusercontent.com/{repo}/plugin-repo/icon.png',
})
md5 = hashlib.md5(open(zp, 'rb').read()).hexdigest()
entry = {
    'version': ver,
    'changelog': f'Poyraz Tema {ver}' + {
        '1.5': ': sahipsiz fragman ve tema müziklerini temizleme görevi',
        '1.6': ': Poyraz Player için kilit ekranı bildirimleri (Apple anahtarı ya da ek kurulum gerekmez)',
        '1.7': ': yaklaşan bölüm bildirimleri (takip edilen dizinin yeni bölümü 24 saat içinde yayındaysa)',
        '1.8': ': Seerr\'den istenen dizilerin yaklaşan bölümleri de bildiriliyor (sunucuda olmasa da)',
        '1.9': ': duyurular (Yakında): yapımı önceden duyur, afişli bildirim ve o gün hatırlatma',
        '1.16': ': send your users a message of your own (e.g. a New Year greeting), now or at a time you choose. / '
                'Kullanıcılarına kendi mesajını yolla (ör. yeni yıl mesajı), hemen ya da seçtiğin saatte',
        '1.15': ': the settings page, scheduled tasks and this description are now in English too; the page follows your Jellyfin language. / '
                'Ayar sayfası, görevler ve bu açıklama artık İngilizce de var; sayfa Jellyfin\'in diline uyar',
        '1.14': ': sunucuda olan bir dizi duyurulunca yalnızca yeni bölümleri gizlenir, eskiler açık kalır; güvenlik düzeltmesi: misafir hesapları şifresiz kalabiliyordu (şifresiz kalanlar kendiliğinden silinir); geçide ulaşılamayınca bildirimler kaybolmaz, geç eklenen dosyalar da bildirilir; fragman ve tema müziğinde yanlış yapım seçilmesi düzeltildi',
        '1.13': ': duyuru günü gelen film yeni eklenmiş sayılır (dosya önceden yüklenmiş olsa da), Bugün yayında bölümüne geçer ve "Sunucuna eklendi" bildirimi gider',
        '1.12': ': misafir hesapları (süresi dolunca kendiliğinden silinir)',
        '1.11': ': başka cihaza gönderilen indirmeler için o cihaza bildirim',
        '1.10': ': duyurulan yapım önceden sunucuya eklenirse duyuru gününe kadar kilitli kalır (yalnızca yöneticiler görür), o gün açılır',
    }.get('.'.join(ver.split('.')[:2]), '') + ('; bildirimlerin gönderilememesi düzeltildi' if ver.startswith('1.6.1') else '') + ('; duyurulara Seerr\'den fragman eklenir' if ver.startswith('1.9.1') else '') + ('; duyuruların fragmanı sunucuya indirilir, Poyraz Player kendi oynatıcısında oynatır' if ver.startswith('1.9.2') else '') + ('; YouTube indirmeyi engellerse fragman uygulamada YouTube\'dan oynar, sebebi panoda yazar' if ver.startswith('1.9.3') else '') + ('; TMDB\'yle tanımlanmamış dosya da kilitlenir, bildirimlerde yıl yazmaz' if ver.startswith('1.10.1') else '') + ('; Cihaz kayıtlarımı sıfırla (bildirim iki kez geliyorsa), durumda kullanıcı başına cihaz sayısı' if ver.startswith('1.10.2') else '') + ('; duyurunun tarihi değiştirilebilir, kullanıcılara ertelendi / öne alındı bildirimi gider' if ver.startswith('1.10.3') else '') + ('; a show\'s new season can be announced right after an earlier announcement of it has gone live; the notification status is clearer while the server starts. / Günü gelmiş duyurusu olan diziye hemen yeni sezon duyurusu yapılabilir; sunucu açılırken bildirim durumu doğru yazar' if ver.startswith('1.15.1') else '') + ('; deneme bildirimi ve cihaz sıfırlama hesap başına, okunmayan düğmeler düzeltildi' if ver.startswith('1.12.1') else ''),
    'targetAbi': abi,
    'sourceUrl': f'https://github.com/{repo}/releases/download/tema-v{ver}/poyraz-tema_{ver}.zip',
    'checksum': md5,
    'timestamp': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
}
plug['versions'] = [entry] + [v for v in plug.get('versions', []) if v.get('version') != ver][:4]

body = {
    'message': f'Poyraz Tema {ver}',
    'content': base64.b64encode(json.dumps(man, ensure_ascii=False, indent=2).encode()).decode(),
    'branch': 'plugin-repo',
}
if sha:
    body['sha'] = sha
gh('-X', 'PUT', f'repos/{repo}/contents/manifest.json', '--input', '-', inp=json.dumps(body))
print('Eklenti deposu güncellendi:', ver)
