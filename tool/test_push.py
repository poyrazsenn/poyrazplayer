"""Eklentinin uçtan uca denemesi: bildirimler, misafir hesabı, tema/fragman ve temizlik.

Gerçek bir Jellyfin (docker, localhost:8096) + eklentinin deneme derlemesi kullanılır. Bildirimler gerçek geçide değil
buradaki sahte geçide gelir; yt-dlp yerine de küçük bir sahte betik çalışır. Yalnızca CI'da, geçici sunucuda çalışır.
İlk hatada durmaz: bütün denetimleri yapar, sonda özetler. BOLUM=tema gibi bir değerle yalnızca o bölüm çalışır."""
import collections
import datetime as dt
import json
import os
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

U = "http://localhost:8096"
M = "/tmp/jfmedya"
CRED = {"izleyen": "i" * 22 + "." + "b" * 43, "kisitli": "k" * 22 + "." + "b" * 43, "eski": "e" * 22 + "." + "b" * 43}
WHO = {v: k for k, v in CRED.items()}
got = []  # (kim, bildirim) — geçidin kabul ettikleri
tried = []  # geçit kapalıyken gelen denemeler
down = threading.Event()
fails = []
PARTS = [x for x in os.environ.get("BOLUM", "").split(",") if x]
want = lambda p: not PARTS or p in PARTS


class Gate(BaseHTTPRequestHandler):
    def do_POST(s):
        b = json.loads(s.rfile.read(int(s.headers["Content-Length"])))
        who = WHO.get(s.headers.get("Authorization", "")[7:], "?")
        code = 503 if down.is_set() else 410 if who == "eski" else 200
        (got if code == 200 else tried).append((who, b))
        print(f"   [{code}] {who}: {b['title']} | {b['body']}", flush=True)
        s.send_response(code)
        s.send_header("Content-Length", "0")
        s.end_headers()

    def log_message(s, *a):
        pass


threading.Thread(target=ThreadingHTTPServer(("0.0.0.0", 9099), Gate).serve_forever, daemon=True).start()


def req(m, p, tok="", dev="kurulum", body=None):
    a = f'MediaBrowser Client="Poyraz Player", Device="iPhone", DeviceId="{dev}", Version="4"' + (f', Token="{tok}"' if tok else "")
    r = urllib.request.Request(U + p.replace(" ", "%20"), method=m, data=None if body is None else json.dumps(body).encode(),
                               headers={"Authorization": a, "Content-Type": "application/json"})
    with urllib.request.urlopen(r, timeout=60) as x:
        raw = x.read()
        try:
            return json.loads(raw) if raw else None
        except ValueError:
            return raw.decode(errors="replace")


def code(f):
    try:
        f()
        return 200
    except urllib.error.HTTPError as e:
        return e.code


def wait(what, f, sec=150, must=True):
    v, end = None, time.time() + sec
    while time.time() < end:
        try:
            v = f()
            if v:
                print("✓", what, flush=True)
                return v
        except Exception as e:
            v = repr(e)
        time.sleep(2)
    if must:
        sys.exit(f"DURDU: {what} — {v}")
    return None


def check(name, ok, info=""):
    print(("✓ " if ok else "✗ HATA: ") + name + ("" if ok else f" — {str(info)[:600]}"), flush=True)
    if not ok:
        fails.append(name)


def sh(c):
    return subprocess.run(c, shell=True, capture_output=True, text=True)


def logs():
    return sh("docker logs jf 2>&1").stdout


def video(path, age=None):
    """Küçük video; age: dosya kaç saat önce yazılmış görünsün"""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    if age is not None:
        sh(f"cp /tmp/ornek.mp4 '{tmp}' && touch -d '{age} hours ago' '{tmp}' && mv '{tmp}' '{path}'")
    else:
        sh(f"cp /tmp/ornek.mp4 '{tmp}' && touch '{tmp}' && mv '{tmp}' '{path}'")


def film(root, name, age=None):
    video(f"{M}/{root}/{name}/{name}.mp4", age)


def titles(who, since=0):
    """Bu kişiye giden bildirimler: 'başlık | metin'"""
    return [f"{b['title']} | {b['body']}" for w, b in got[since:] if w == who]


def ls(p):
    return sorted(os.listdir(p)) if os.path.isdir(p) else ["(klasör yok)"]


def one(l, s):
    """Bildirimlerin tam birinde geçiyor"""
    return sum(s in t for t in l) == 1


# ---------------- kurulum ----------------
sh("ffmpeg -loglevel error -y -f lavfi -i testsrc=s=320x180:r=10 -t 60 -pix_fmt yuv420p /tmp/ornek.mp4")
film("filmler", "Ilk Film (2019) [tmdbid-910000]")
film("kapali", "Kapali Ilk (2018) [tmdbid-910010]")
DIZI = f"{M}/diziler/Takip Dizi (2020) [tmdbid-920001]/Season 01"
video(f"{DIZI}/Takip Dizi S01E01.mp4")
sh(f"docker run -d --name jf -p 8096:8096 -v /tmp/jfcfg:/config -v {M}:/medya jellyfin/jellyfin:latest")

wait("sunucu açıldı", lambda: (req("GET", "/System/Info/Public") or {}).get("Version"))
print("Jellyfin", req("GET", "/System/Info/Public")["Version"])
wait("ilk kullanıcı", lambda: req("GET", "/Startup/User"))
req("POST", "/Startup/Configuration", body={"UICulture": "en-US", "MetadataCountryCode": "US", "PreferredMetadataLanguage": "en"})
req("POST", "/Startup/User", body={"Name": "ev", "Password": "deneme123"})
req("POST", "/Startup/RemoteAccess", body={"EnableRemoteAccess": True, "EnableAutomaticPortMapping": False})
req("POST", "/Startup/Complete")


def login(n, pw="deneme123"):
    r = req("POST", "/Users/AuthenticateByName", dev=n, body={"Username": n, "Pw": pw})
    return r["AccessToken"], r["User"]["Id"]


tok, uid = login("ev")
A = lambda m, p, b=None: req(m, p, tok, "ev", b)
print("eklenti:", [p["Version"] for p in A("GET", "/Plugins") if "Poyraz" in p["Name"]] or sys.exit("DURDU: eklenti yüklenmedi"))

for n, t in (("Filmler", "movies"), ("Kapali", "movies"), ("Diziler", "tvshows")):
    A("POST", f"/Library/VirtualFolders?name={n}&collectionType={t}&refreshLibrary=false",
      {"LibraryOptions": {"PathInfos": [{"Path": "/medya/" + n.lower()}], "EnableInternetProviders": False, "EnableRealtimeMonitor": False}})
A("POST", "/Library/Refresh")

kids = {}
for n in ("izleyen", "kisitli"):
    A("POST", "/Users/New", {"Name": n, "Password": "deneme123"})
    kids[n] = login(n)
K = lambda n, m, p, b=None: req(m, p, kids[n][0], n, b)


def items(kind="Movie", n=None):
    q = f"/Items?Recursive=true&IncludeItemTypes={kind}&Fields=DateCreated,ProviderIds,Tags,Path"
    return (K(n, "GET", q + f"&userId={kids[n][1]}") if n else A("GET", q + f"&userId={uid}"))["Items"]


def idle():
    return all(t["State"] == "Idle" for t in A("GET", "/ScheduledTasks") if t["Key"] == "RefreshLibrary")


def scan():
    A("POST", "/Library/Refresh")
    time.sleep(3)
    wait("tarama bitti", idle)


wait("ilk içerik kütüphanede", lambda: len(items()) == 2 and len(items("Episode")) == 1)
wait("ilk tarama bitti", idle)

# "kisitli" Kapali kütüphanesini göremez
libs = {f["Name"]: f["ItemId"] for f in A("GET", "/Library/VirtualFolders")}
pol = A("GET", f"/Users/{kids['kisitli'][1]}")["Policy"]
pol.update(EnableAllFolders=False, EnabledFolders=[libs["Filmler"], libs["Diziler"]])
A("POST", f"/Users/{kids['kisitli'][1]}/Policy", pol)
assert len(items(n="kisitli")) == 1 and len(items(n="izleyen")) == 2

# "izleyen" diziyi takip ediyor
e1 = items("Episode")[0]
K("izleyen", "POST", f"/UserPlayedItems/{e1['Id']}?userId={kids['izleyen'][1]}")

# bildirim cihazları: yerel saati öğle olan bir saat dilimi ("Sunucuna eklendi" 09:00'dan önce gitmez)
tz = (12 - dt.datetime.now(dt.timezone.utc).hour) * 60


def prefs(n):
    p = f"/DisplayPreferences/poyraz?client=poyraz&userId={kids[n][1]}"
    return p, K(n, "GET", p)


def device(n, **keys):
    p, d = prefs(n)
    d["CustomPrefs"] = {**(d.get("CustomPrefs") or {}), **keys}
    d["Client"] = "poyraz"
    K(n, "POST", p, d)


for n in kids:
    device(n, g_deneme=f"{CRED[n]}|1|tr|{tz}")

wait("bildirim servisi hazır", lambda: "Poyraz Push is on" in logs(), 200)
DATA = os.path.dirname(wait("eklentinin veri klasörü", lambda: sh("sudo find /tmp/jfcfg -name push-state.json").stdout.strip(), 90))
today = sh("docker exec jf date +%F").stdout.strip()
tomorrow = str(dt.date.fromisoformat(today) + dt.timedelta(days=1))

# ---------------- misafir ----------------
def misafir():
    print("\n— misafir hesabı —")
    g = A("POST", "/PoyrazTema/Guest", {"Hours": 1})
    check("misafir verilen şifreyle girebiliyor", code(lambda: login(g["Name"], g["Password"])) == 200)
    check("misafir hesabına şifresiz girilemiyor", code(lambda: login(g["Name"], "")) in (401, 403))
    u = A("GET", f"/Users/{g['UserId']}")
    check("misafir gizli, yönetici değil, indiremez",
          u["Policy"]["IsHidden"] and not u["Policy"]["IsAdministrator"] and not u["Policy"]["EnableContentDownloading"], u["Policy"])
    check("misafir duyurulan filmi göremez (engellenen etiket)", "PoyrazYakinda" in u["Policy"].get("BlockedTags", []), u["Policy"].get("BlockedTags"))
    A("DELETE", f"/PoyrazTema/Guest/{g['UserId']}")
    check("silinen misafir sunucudan da gitti", not any(x["Id"] == g["UserId"] for x in A("GET", "/Users")))


# ---------------- yeni eklenenler ----------------
def yeniler():
    print("\n— yeni eklenenler —")
    device("izleyen", g_eski=f"{CRED['eski']}|1|tr|{tz}")
    film("filmler", "Taze (2024) [tmdbid-910001]")
    film("filmler", "Gecikmis (2023) [tmdbid-910002]", age=5)
    film("filmler", "Eski Dosya (2010) [tmdbid-910003]", age=24 * 700)
    film("kapali", "Kapali Film (2022) [tmdbid-910004]")
    for e in (2, 3, 4, 5):
        video(f"{DIZI}/Takip Dizi S01E0{e}.mp4")
        scan()
        time.sleep(8)
    wait("yeni içerik kütüphanede", lambda: len(items()) == 6 and len(items("Episode")) == 5)
    wait("ilk bildirim geldi", lambda: any("Taze" in t for t in titles("izleyen")), 300, must=False)
    time.sleep(100)  # geç kalan ya da yinelenen olmasın
    iz, ki = titles("izleyen"), titles("kisitli")
    check("yeni film iki kullanıcıya da bir kez", one(iz, "Taze") and one(ki, "Taze"), (iz, ki))
    check("dosyası 5 saat önce yazılmış film de bildiriliyor", one(iz, "Gecikmis") and one(ki, "Gecikmis"), (iz, ki))
    check("iki yıllık dosya 'yeni' sayılmıyor", not any("Eski Dosya" in t for t in iz + ki), iz)
    check("görülemeyen kütüphanedeki film yalnızca görebilene", one(iz, "Kapali Film") and not any("Kapali" in t for t in ki), (iz, ki))
    eps = [t for t in iz if "bölüm" in t]
    check("art arda gelen bölümler tek bildirimde", len(eps) == 1 and "4 yeni bölüm" in eps[0], eps)
    check("takip etmeyene bölüm bildirimi yok", not any("bölüm" in t for t in ki), ki)
    check("eklenti kurulurken var olan filmler bildirilmiyor", not any("Ilk" in t for t in iz + ki), iz)
    check("geçersiz cihaz kaydı (410) silindi", "g_eski" not in prefs("izleyen")[1]["CustomPrefs"] and "g_deneme" in prefs("izleyen")[1]["CustomPrefs"],
          list(prefs("izleyen")[1]["CustomPrefs"]))


# ---------------- yeniden adlandırma + geçit kesintisi ----------------
def kesinti():
    print("\n— yeniden adlandırma, geçit kesintisi —")
    mark = len(got)
    os.rename(f"{M}/filmler/Taze (2024) [tmdbid-910001]", f"{M}/filmler/Taze Yeni Ad (2024) [tmdbid-910001]")
    sh(f"mv '{M}/filmler/Taze Yeni Ad (2024) [tmdbid-910001]/Taze (2024) [tmdbid-910001].mp4' '{M}/filmler/Taze Yeni Ad (2024) [tmdbid-910001]/Taze Yeni Ad (2024) [tmdbid-910001].mp4'")
    down.set()
    film("filmler", "Kesinti (2021) [tmdbid-910005]")
    # TMDB'de film ve dizi numaraları ayrı sayılır: aynı numaralı dizi duyurusu filmi susturmamalı
    A("POST", "/PoyrazTema/Announce", {"TmdbId": 910006, "Kind": "tv", "Title": "Bambaska Dizi", "Year": 2026, "Date": tomorrow})
    film("filmler", "Ayni Numara (2020) [tmdbid-910006]")
    scan()
    wait("geçit kapalıyken denendi", lambda: any("Kesinti" in b["title"] for _, b in tried), 300, must=False)
    time.sleep(30)
    check("geçit kapalıyken hiçbir bildirim gitti sayılmadı", len(got) == mark, got[mark:])
    down.clear()
    wait("geçit açılınca geldi", lambda: one(titles("izleyen", mark), "Kesinti") and one(titles("kisitli", mark), "Kesinti"), 420, must=False)
    time.sleep(75)
    iz, ki = titles("izleyen", mark), titles("kisitli", mark)
    check("kesintide biriken film bildirimi kaybolmadı, bir kez geldi", one(iz, "Kesinti") and one(ki, "Kesinti"), (iz, ki))
    check("aynı numaralı dizi duyurusu filmi susturmadı", one(iz, "Ayni Numara"), iz)
    check("adı değişen film yeniden 'yeni' sayılmadı", not any("Taze" in t for t in iz + ki), iz)
    check("kesintide duyuru bildirimi de kaybolmadı", one(iz, "Bambaska Dizi"), iz)


# ---------------- duyuru ----------------
def duyuru():
    print("\n— duyuru —")
    mark = len(got)
    check("aynı yapım ikinci kez duyurulamıyor",
          code(lambda: A("POST", "/PoyrazTema/Announce", {"TmdbId": 910006, "Kind": "tv", "Title": "Bambaska Dizi", "Year": 2026, "Date": tomorrow})) == 400)
    A("POST", "/PoyrazTema/Announce", {"TmdbId": 910010, "Kind": "movie", "Title": "Kapali Ilk", "Year": 2018, "Date": today})
    A("POST", "/PoyrazTema/Announce", {"TmdbId": 910000, "Kind": "movie", "Title": "Ilk Film", "Year": 2019, "Date": tomorrow})
    wait("duyurulan film gizlendi", lambda: not any(x["Name"].startswith("Ilk Film") for x in items(n="izleyen")), 90, must=False)
    wait("duyuru günü bildirimi", lambda: any(t.startswith("Sunucuna eklendi") for t in titles("izleyen", mark)), 200, must=False)
    time.sleep(70)
    iz, ki = titles("izleyen", mark), titles("kisitli", mark)
    check("günü gelen film görebilene bildirildi", one(iz, "Sunucuna eklendi | Kapali Ilk"), iz)
    check("kütüphanesini göremeyene bildirilmedi", not any("Sunucuna eklendi" in t for t in ki), ki)
    check("'Bugün yayında' da kütüphane iznine uyuyor",
          len(K("izleyen", "GET", "/PoyrazTema/Announce/Today")) == 1 and K("kisitli", "GET", "/PoyrazTema/Announce/Today") == [],
          K("kisitli", "GET", "/PoyrazTema/Announce/Today"))

    store = f"{DATA}/announcements.json"
    before = len(A("GET", "/PoyrazTema/Announce"))
    sh(f"echo -n '[{{\"Id\":' | sudo tee '{store}'")  # yarım yazılmış dosya
    A("POST", "/Library/Refresh")
    time.sleep(75)
    check("duyuru dosyası bozulsa da film kilitli kalıyor", not any(x["Name"].startswith("Ilk Film") for x in items(n="izleyen")), [x["Name"] for x in items(n="izleyen")])
    code(lambda: A("POST", "/PoyrazTema/Announce", {"TmdbId": 910020, "Kind": "movie", "Title": "Sonradan", "Year": 2026, "Date": tomorrow}))
    check("bozuk dosya öteki duyuruları götürmedi", len(A("GET", "/PoyrazTema/Announce")) == before + 1, (before, [a["Title"] for a in A("GET", "/PoyrazTema/Announce")]))


# ---------------- yönetici mesajı ----------------
def mesaj():
    print("\n— mesaj —")
    mark = len(got)
    P = "/PoyrazTema/Message"
    iso = lambda s: (dt.datetime.now(dt.timezone.utc) + dt.timedelta(seconds=s)).isoformat()
    check("kullanıcı mesaj gönderemiyor", code(lambda: K("izleyen", "POST", P, {"Title": "x"})) == 403)
    check("kullanıcı bütün mesajları göremiyor", code(lambda: K("izleyen", "GET", P)) == 403)
    check("başlıksız mesaj olmaz", code(lambda: A("POST", P, {"Title": " ", "Body": "a"})) == 400)
    check("geçmişe mesaj olmaz", code(lambda: A("POST", P, {"Title": "a", "At": iso(-3600)})) == 400)
    check("tanınmayan kullanıcı 'herkes' sayılmıyor", code(lambda: A("POST", P, {"Title": "a", "Users": ["yok"]})) == 400)
    r = A("POST", P, {"Title": "Mutlu yıllar! 🎉", "Body": "Yeni yılın güzel geçsin."})
    check("kaç cihaza gideceği söyleniyor", r["Devices"] >= 2, r)
    A("POST", P, {"Title": "Yalnız sana", "Body": "", "Users": [kids["kisitli"][1]]})
    A("POST", P, {"Title": "Sonra gider", "Body": "b", "At": iso(170)})
    iptal = A("POST", P, {"Title": "İptal edilen", "Body": "b", "At": iso(120)})["Id"]
    A("DELETE", f"{P}/{iptal}")
    hepsi = "Mutlu yıllar! 🎉 | Yeni yılın güzel geçsin."
    wait("mesaj gitti", lambda: hepsi in titles("izleyen", mark) and hepsi in titles("kisitli", mark), 130, must=False)
    time.sleep(3)
    iz, ki = titles("izleyen", mark), titles("kisitli", mark)
    check("herkese giden mesaj herkese ulaştı", hepsi in iz and hepsi in ki, (iz, ki))
    check("tek kişiye giden yalnızca ona ulaştı", any("Yalnız sana" in t for t in ki) and not any("Yalnız sana" in t for t in iz), (iz, ki))
    check("ileri saatli mesaj erken gitmedi", not any("Sonra gider" in t for t in iz), iz)
    m = K("izleyen", "GET", P + "/Mine")
    check("uygulama yalnızca kendine gelenleri görüyor", [x["Title"] for x in m] == ["Mutlu yıllar! 🎉"], m)
    wait("ileri saatli mesaj zamanında gitti", lambda: any("Sonra gider" in t for t in titles("izleyen", mark)), 260, must=False)
    time.sleep(70)
    iz = titles("izleyen", mark)
    check("her mesaj bir kez gitti", iz.count(hepsi) == 1 and sum("Sonra gider" in t for t in iz) == 1, iz)
    check("silinen mesaj gitmedi", not any("İptal" in t for t in iz), iz)


# ---------------- sunucuda olan dizinin yeni sezonu ----------------
def sezon():
    print("\n— yeni sezon duyurusu —")
    mark = len(got)
    dizi = lambda ad, tmdb, s, e, age=None: video(f"{M}/diziler/{ad} [tmdbid-{tmdb}]/Season {s:02}/{ad.split(' (')[0]} S{s:02}E{e:02}.mp4", age)
    for e in (1, 2):
        dizi("Eski Dizi (2015)", 920002, 1, e, age=24 * 40)
        dizi("Bekleyen Dizi (2016)", 920003, 1, e, age=24 * 40)
    dizi("Yepyeni Dizi (2024)", 920004, 1, 1)
    scan()

    def series(n=None):
        """Klasöre göre: Jellyfin adı internetten değiştirebilir"""
        return {x["Path"].split("tmdbid-")[-1].rstrip("]"): x["Id"] for x in items("Series", n)}

    ids = wait("diziler kütüphanede", lambda: {"920002", "920003", "920004"} <= set(series()) and series())
    eps = lambda key, n=None: sorted((e["ParentIndexNumber"], e["IndexNumber"]) for e in items("Episode", n) if e.get("SeriesId") == ids[key] and e.get("IndexNumber"))
    wait("bölümler numaralı", lambda: eps("920002") == [(1, 1), (1, 2)] == eps("920003") and eps("920004") == [(1, 1)])
    seasons = lambda n: sorted(x["IndexNumber"] for x in K(n, "GET", f"/Shows/{ids['920002']}/Seasons?userId={kids[n][1]}")["Items"])
    for e in items("Episode"):  # "izleyen" ilk sezonu bitirmiş
        if e.get("SeriesId") == ids["920002"]:
            K("izleyen", "POST", f"/UserPlayedItems/{e['Id']}?userId={kids['izleyen'][1]}")

    form = lambda key: A("GET", f"/PoyrazTema/Announce/Seasons?tmdbId={key}&title=x")
    check("formda eski sezon işaretsiz", form("920002") == [{"Number": 1, "Episodes": 2, "Fresh": False}], form("920002"))
    dizi("Eski Dizi (2015)", 920002, 2, 1)  # yeni sezonun ilk bölümü duyurudan önce yüklendi
    scan()
    wait("ikinci sezon kütüphanede", lambda: eps("920002")[-1:] == [(2, 1)])
    f = form("920002")
    check("önceden yüklenen yeni sezon işaretli gelir", [(x["Number"], x["Fresh"]) for x in f] == [(1, False), (2, True)], f)
    check("sunucuda olmayan dizide sezon sorulmaz", form("1") == [])

    r = A("POST", "/PoyrazTema/Announce", {"TmdbId": 920002, "Kind": "tv", "Title": "Eski Dizi", "Year": 2015, "Date": tomorrow, "Note": "2. sezon"})
    check("eski bölümler açık, yeni sezon gizli kaydedildi", r["Open"] == 2 and r["HiddenSeasons"] == [2] and r["InLibrary"], r)
    r2 = A("POST", "/PoyrazTema/Announce", {"TmdbId": 920004, "Kind": "tv", "Title": "Yepyeni Dizi", "Year": 2024, "Date": tomorrow})
    check("yeni yüklenmiş dizi bütünüyle gizlenir", r2["Open"] == 0 and r2["HiddenSeasons"] == [1], r2)
    wait("yeni sezon gizlendi", lambda: eps("920002", "izleyen") == [(1, 1), (1, 2)] and "920004" not in series("izleyen"), 60, must=False)
    dizi("Eski Dizi (2015)", 920002, 2, 2)
    dizi("Eski Dizi (2015)", 920002, 1, 3, age=24 * 40)  # sonradan tamamlanan eski sezon bölümü de duyurudan sonra geldi
    scan()
    wait("yeni bölümler kütüphanede", lambda: len(eps("920002")) == 5)
    time.sleep(12)
    check("dizi ve izlenen bölümler herkese açık", "920002" in series("izleyen") and "920002" in series("kisitli") and eps("920002", "izleyen") == [(1, 1), (1, 2)],
          (series("izleyen"), eps("920002", "izleyen")))
    check("yeni sezon sezonlar arasında da yok", seasons("izleyen") == [1], seasons("izleyen"))
    check("yönetici hepsini görür", len(eps("920002")) == 5)
    hid = next(e["Id"] for e in items("Episode") if e.get("SeriesId") == ids["920002"] and e["ParentIndexNumber"] == 2)
    check("gizli bölüm doğrudan da açılamaz", code(lambda: K("izleyen", "GET", f"/Users/{kids['izleyen'][1]}/Items/{hid}")) in (403, 404))
    nu = [x["Id"] for x in K("izleyen", "GET", f"/Shows/NextUp?userId={kids['izleyen'][1]}&Limit=50")["Items"]]
    check("Sıradaki gizli bölümü önermiyor", hid not in nu, nu)
    soon = {x["TmdbId"]: x.get("SeriesId") for x in K("izleyen", "GET", "/PoyrazTema/Announce/Upcoming")}
    check("uygulama eski bölümleri olan diziyi açabilir, kilitliyi açamaz", soon.get(920002) == ids["920002"] and 920004 in soon and not soon[920004], soon)
    check("yepyeni dizi hiç görünmüyor", "920004" not in series("izleyen") and "920004" in series())
    A("POST", "/PoyrazTema/Announce", {"TmdbId": 920003, "Kind": "tv", "Title": "Bekleyen Dizi", "Year": 2016, "Date": today, "Note": "2. sezon"})
    time.sleep(200)  # yeni bölüm bildiriminin gidebileceği süre
    iz = titles("izleyen", mark)
    check("gizli bölümler 'yeni bölüm' diye bildirilmedi", not any("bölüm" in t and "Eski" in t for t in iz), iz)
    check("duyuru bildirimi gitti", one(iz, "Eski Dizi — 2. sezon"), iz)
    check("günü gelse de yeni bölüm yoksa 'eklendi' denmez", not any("Sunucuna eklendi" in t for t in iz)
          and any(x["Title"] == "Bekleyen Dizi" for x in K("izleyen", "GET", "/PoyrazTema/Announce/Upcoming")), iz)

    before = {(e["ParentIndexNumber"], e["IndexNumber"]): e["DateCreated"] for e in items("Episode") if e.get("SeriesId") == ids["920002"]}
    A("POST", f"/PoyrazTema/Announce/{r['Id']}/Date", {"Date": today})
    dizi("Bekleyen Dizi (2016)", 920003, 2, 1, age=30)
    scan()
    wait("günü gelince hepsi açıldı", lambda: len(eps("920002", "izleyen")) == 5 and seasons("izleyen") == [1, 2], 90, must=False)
    wait("bekleyen dizi yayında", lambda: {"Eski Dizi", "Bekleyen Dizi"} <= {x["Title"] for x in K("izleyen", "GET", "/PoyrazTema/Announce/Today")}, 90, must=False)
    after = {(e["ParentIndexNumber"], e["IndexNumber"]): e["DateCreated"] for e in items("Episode") if e.get("SeriesId") == ids["920002"]}
    check("günü gelince yeni bölümler açıldı", len(eps("920002", "izleyen")) == 5, eps("920002", "izleyen"))
    utc = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d")
    check("yeni bölümler bugün eklenmiş sayılıyor", all(after[k][:10] == utc for k in ((2, 1), (2, 2), (1, 3))), after)
    check("eski bölümlerin tarihi değişmedi", all(after[k] == before[k] for k in ((1, 1), (1, 2))), (before, after))
    wait("Sunucuna eklendi", lambda: sum("Sunucuna eklendi" in t for t in titles("izleyen", mark)) >= 2, 150, must=False)
    time.sleep(130)
    iz, ki = titles("izleyen", mark), titles("kisitli", mark)
    check("iki dizi için birer 'Sunucuna eklendi'", one(iz, "Sunucuna eklendi | Eski Dizi — 2. sezon") and one(iz, "Sunucuna eklendi | Bekleyen Dizi — 2. sezon")
          and one(ki, "Sunucuna eklendi | Eski Dizi") and one(ki, "Sunucuna eklendi | Bekleyen Dizi"), (iz, ki))
    check("ayrıca 'yeni bölüm' bildirimi gitmedi", not any("yeni bölüm" in t.lower() for t in iz), iz)
    check("kilitli dizi hâlâ kapalı", "920004" not in series("izleyen"))


# ---------------- tema ve fragman ----------------
def tema():
    print("\n— tema, fragman, temizlik —")
    FAKE = r'''#!/bin/sh
echo "=== ÇAĞRI" >> /config/ytdlp.log
for a in "$@"; do printf '%s\n' "$a" >> /config/ytdlp.log; done
out=""; prev=""; search=""; ext=mp4
for a in "$@"; do
  [ "$prev" = "-o" ] && out="$a"
  [ "$a" = "-x" ] && ext=mp3
  case "$a" in ytsearch*) search="$a";; esac
  prev="$a"
done
if [ -n "$search" ]; then cat /config/ytdlp.sonuc; exit 0; fi
if [ -f /config/ytdlp.hata ]; then
  echo yarim > "$(printf '%s' "$out" | sed 's/%(ext)s/f137.mp4.part/')"
  echo "ERROR: deneme hatasi" >&2; exit 1
fi
echo tamam > "$(printf '%s' "$out" | sed "s/%(ext)s/$ext/")"
'''
    open("/tmp/sahte-ytdlp", "w").write(FAKE)
    rows = [
        {"id": "fanyapimi01", "title": "Belki Yarın - Concept Trailer (Fan Made)", "duration": 100, "view_count": 9000000, "channel": "x"},
        {"id": "devamfilmi1", "title": "Belki Yarın 2 | Official Trailer (2025)", "duration": 130, "view_count": 8000000, "channel": "x"},
        {"id": "dogruvideo1", "title": "BELKİ YARIN | OFFICIAL TRAILER (2023)", "duration": 120, "view_count": 500000, "channel": "x"},
    ]
    open("/tmp/ytdlp.sonuc", "w").write("\n".join(json.dumps(r) for r in rows) + "\n")
    # duyuru bölümü gerçek yt-dlp'yi indirip çalıştırmış olabilir: çalışan dosyanın üstüne yazılamaz, yerine konur
    sh(f"sudo mkdir -p '{DATA}/bin' && sudo cp /tmp/sahte-ytdlp '{DATA}/bin/sahte' && sudo chmod 755 '{DATA}/bin/sahte' && sudo mv -f '{DATA}/bin/sahte' '{DATA}/bin/yt-dlp'"
       " && sudo cp /tmp/ytdlp.sonuc /tmp/jfcfg/ytdlp.sonuc")
    assert open("/tmp/sahte-ytdlp").read() == sh(f"sudo cat '{DATA}/bin/yt-dlp'").stdout, "sahte yt-dlp yerleşmedi"
    calls = lambda: sh("sudo cat /tmp/jfcfg/ytdlp.log").stdout

    nfo = f"{M}/filmler/Tuzak (2019)"
    video(f"{nfo}/Tuzak (2019).mp4", age=24 * 700)
    open(f"{nfo}/movie.nfo", "w").write("<movie><title>Tuzak</title><year>2019</year></movie>")
    own = f"{M}/filmler/100% Kurt (2020)"
    video(f"{own}/100% Kurt (2020).mp4", age=24 * 700)
    os.makedirs(f"{own}/theme-music")
    open(f"{own}/theme-music/theme.mp3", "w").write("kullanıcının kendi dosyası")
    d = f"{M}/filmler/Belki Yarin (2023)"
    video(f"{d}/Belki Yarin (2023).mp4", age=24 * 700)
    open(f"{d}/movie.nfo", "w").write("<movie><title>Belki Yarın</title><year>2023</year></movie>")
    scan()
    by = {}

    def ready():
        by.clear()
        by.update({x["Path"].split("/")[-2]: x for x in items()})  # ad internetten değişebilir: klasöre göre
        return by.get("Belki Yarin (2023)", {}).get("Name") == "Belki Yarın" and {"Tuzak (2019)", "100% Kurt (2020)"} <= set(by)

    if not wait("deneme filmleri kütüphanede", ready, 120, must=False):
        sys.exit(f"DURDU: { {k: v['Name'] for k, v in by.items()} }")
    late, trap, kurt = (by[k]["Id"] for k in ("Belki Yarin (2023)", "Tuzak (2019)", "100% Kurt (2020)"))

    r = A("POST", f"/PoyrazTema/Trailers/Find?itemId={late}")
    check("fragman aramasında doğru video seçiliyor", r.get("Status") == "found" and "dogruvideo1" in (r.get("Url") or ""), r)
    check("fragman trailers/trailer.mp4 olarak kondu", os.path.exists(f"{d}/trailers/trailer.mp4"))
    check("adres olmayan bağlantı kabul edilmiyor", code(lambda: A("POST", f"/PoyrazTema/Trailers/Set?itemId={trap}&url=--exec=id")) == 400
          and "--exec=id" not in calls())
    code(lambda: A("POST", f"/PoyrazTema/Trailers/Set?itemId={kurt}&url=https://youtu.be/abcdefghijk"))
    check("adında % olan filme de fragman iniyor", os.path.exists(f"{own}/trailers/trailer.mp4") and "%(ext)" not in "".join(ls(own)), ls(own))

    os.makedirs(f"{d}/trailers", exist_ok=True)
    sh(f"sudo chmod -R a+rwX '{d}'")
    open(f"{d}/trailers/trailer.mp4", "w").write("eldeki fragman")
    sh("sudo touch /tmp/jfcfg/ytdlp.hata")
    c = code(lambda: A("POST", f"/PoyrazTema/Trailers/Set?itemId={late}&url=https://youtu.be/abcdefghijk"))
    check("yarım kalan indirme eski fragmanı silmiyor, artık bırakmıyor", c == 400 and ls(f"{d}/trailers") == ["trailer.mp4"], (c, ls(f"{d}/trailers")))
    code(lambda: A("POST", f"/PoyrazTema/Trailers/Set?itemId={trap}&url=https://youtu.be/abcdefghijk"))
    check("başarısız indirme film klasöründe iz bırakmıyor", not os.path.exists(f"{nfo}/trailers"), ls(nfo) + ls(f"{nfo}/trailers"))
    sh("sudo rm /tmp/jfcfg/ytdlp.hata")

    def ours(name, make):
        p = f"{M}/filmler/{name}"
        os.makedirs(f"{p}/trailers", exist_ok=True)
        make(p)
        open(f"{p}/theme.mp3", "w").write("tema")
        open(f"{p}/trailers/trailer.mp4", "w").write("fragman")
        return p

    os.makedirs(f"{M}/filmler/.depo", exist_ok=True)
    sh(f"cp /tmp/ornek.mp4 {M}/filmler/.depo/asil.mp4")
    link = ours("Bagli Film (2016)", lambda p: os.symlink("../.depo/asil.mp4", f"{p}/Bagli Film (2016).mp4"))
    strm = ours("Akis (2017)", lambda p: open(f"{p}/Akis (2017).strm", "w").write("http://localhost/x.mp4"))
    dvd = ours("Eski Dvd (2003)", lambda p: (os.makedirs(f"{p}/VIDEO_TS"), sh(f"cp /tmp/ornek.mp4 '{p}/VIDEO_TS/VTS_01_1.VOB'")))
    dead = ours("Silinmis (2015)", lambda p: None)
    sh(f"sudo chmod -R a+rwX {M}")
    task = next(t for t in A("GET", "/ScheduledTasks") if t["Key"] == "PoyrazTemaCleanup")
    A("POST", f"/ScheduledTasks/Running/{task['Id']}")
    wait("temizlik bitti", lambda: "cleanup finished" in logs(), 60, must=False)
    full = lambda p: os.path.exists(f"{p}/theme.mp3") and os.path.exists(f"{p}/trailers/trailer.mp4")
    check("bağlantı (symlink) olan filmin teması duruyor", full(link))
    check(".strm filmin teması duruyor", full(strm))
    check("DVD klasörünün teması duruyor", full(dvd))
    check("kullanıcının theme-music klasörüne dokunulmuyor", os.path.exists(f"{own}/theme-music/theme.mp3"))
    check("filmi silinmiş klasör temizlendi", not os.path.exists(dead), ls(dead))


for part in (misafir, yeniler, kesinti, duyuru, mesaj, sezon, tema):
    if want(part.__name__):
        part()

# ---------------- son ----------------
log = logs()
check("arka plan hizmetlerinden hata sızmadı", "BackgroundService failed" not in log and "Hosting failed" not in log)
big = [b for _, b in got if len(json.dumps(b, ensure_ascii=False).encode()) > 2048]
check("hiçbir bildirim geçidin 2 KB sınırını aşmıyor", not big)
print("\nKişi başına bildirim:", dict(collections.Counter(w for w, _ in got)))
print(f"\n{'TAMAM' if not fails else str(len(fails)) + ' HATA:'}", *fails, sep="\n  ")
sys.exit(1 if fails else 0)
