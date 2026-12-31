"""Duyuru günü uçtan uca denemesi: gerçek bir Jellyfin (docker, localhost:8096) + eklentinin deneme derlemesi.
Bildirimler gerçek geçide değil, buradaki sahte geçide gelir. Yalnızca CI'da, geçici sunucuda çalışır."""
import datetime as dt, json, subprocess, sys, threading, time, urllib.error, urllib.request
from http.server import BaseHTTPRequestHandler, HTTPServer

U = "http://localhost:8096"
sent = []


class Gate(BaseHTTPRequestHandler):
    def do_POST(s):
        b = json.loads(s.rfile.read(int(s.headers["Content-Length"])))
        sent.append(b)
        print("   bildirim:", b["title"], "|", b["body"], "|", b.get("item"), b.get("type"))
        s.send_response(200)
        s.send_header("Content-Length", "0")
        s.end_headers()

    def log_message(s, *a):
        pass


threading.Thread(target=HTTPServer(("0.0.0.0", 9099), Gate).serve_forever, daemon=True).start()


def req(m, p, tok="", dev="kurulum", body=None):
    a = f'MediaBrowser Client="Poyraz Player", Device="iPhone", DeviceId="{dev}", Version="4"' + (f', Token="{tok}"' if tok else "")
    r = urllib.request.Request(U + p, method=m, data=None if body is None else json.dumps(body).encode(),
                               headers={"Authorization": a, "Content-Type": "application/json"})
    with urllib.request.urlopen(r, timeout=30) as x:
        raw = x.read()
        return json.loads(raw) if raw else None


def wait(what, f, n=75):
    v = None
    for _ in range(n):
        try:
            v = f()
            if v:
                print("✓", what)
                return v
        except Exception as e:
            v = e
        time.sleep(2)
    sys.exit(f"HATA: {what} — {v}")


wait("sunucu açıldı", lambda: (req("GET", "/System/Info/Public") or {}).get("Version"))
wait("ilk kullanıcı", lambda: req("GET", "/Startup/User"))
req("POST", "/Startup/Configuration", body={"UICulture": "en-US", "MetadataCountryCode": "US", "PreferredMetadataLanguage": "en"})
req("POST", "/Startup/User", body={"Name": "ev", "Password": "deneme123"})
req("POST", "/Startup/RemoteAccess", body={"EnableRemoteAccess": True, "EnableAutomaticPortMapping": False})
req("POST", "/Startup/Complete")


def login(n):
    r = req("POST", "/Users/AuthenticateByName", dev=n, body={"Username": n, "Pw": "deneme123"})
    return r["AccessToken"], r["User"]["Id"]


tok, uid = login("ev")
A = lambda m, p, b=None: req(m, p, tok, "ev", b)
print("eklenti:", [p["Version"] for p in A("GET", "/Plugins") if "Poyraz" in p["Name"]] or sys.exit("HATA: eklenti yüklenmedi"))
kids = {}
for n in ("izleyen", "digeri"):
    A("POST", "/Users/New", {"Name": n, "Password": "deneme123"})
    kids[n] = login(n)
K = lambda n, m, p, b=None: req(m, p, kids[n][0], n, b)

# bildirim cihazı: yerel saati öğle olan bir saat dilimi (09:00 beklenmesin)
now = dt.datetime.utcnow()
tz = (12 - now.hour) * 60
for n in kids:
    p = f"/DisplayPreferences/poyraz?client=poyraz&userId={kids[n][1]}"
    d = K(n, "GET", p)
    d["CustomPrefs"] = {**(d.get("CustomPrefs") or {}), "g_deneme": "a" * 20 + "." + "b" * 43 + f"|1|{'tr' if n == 'izleyen' else 'en'}|{tz}"}
    d["Client"] = "poyraz"
    K(n, "POST", p, d)

A("POST", "/Library/VirtualFolders?name=Filmler&collectionType=movies&refreshLibrary=true",
  {"LibraryOptions": {"PathInfos": [{"Path": "/media"}], "EnableInternetProviders": False}})


def movies(n=None, extra=""):
    q = f"/Items?Recursive=true&IncludeItemTypes=Movie&Fields=DateCreated,ProviderIds,Tags&SortBy=DateCreated&SortOrder=Descending{extra}"
    return (K(n, "GET", q + f"&userId={kids[n][1]}") if n else A("GET", q + f"&userId={uid}"))["Items"]


wait("iki film kütüphanede", lambda: len(movies()) == 2)
film = next(x for x in movies() if x["ProviderIds"].get("Tmdb") == "900001")
old = "2026-01-05T10:00:00.0000000Z"


def idle():
    return all(t["State"] == "Idle" for t in A("GET", "/ScheduledTasks") if t["Key"] == "RefreshLibrary")


def set_date(i, d):
    full = A("GET", f"/Users/{uid}/Items/{i}")
    full["DateCreated"] = d
    A("POST", f"/Items/{i}", full)


wait("ilk tarama bitti", idle)
time.sleep(8)


def aged():
    for x in movies():
        if not x["DateCreated"].startswith("2026-01-05"):
            set_date(x["Id"], old)
    time.sleep(3)
    return all(x["DateCreated"].startswith("2026-01-05") for x in movies())


wait("eklenme tarihi eskiye alındı", aged)
# bildirim servisi ilk turunu (geçmişi bildirmeme) tamamlasın
wait("bildirim servisi hazır", lambda: "Poyraz Push is on" in subprocess.run(["docker", "logs", "jf"], capture_output=True, text=True).stdout, 100)

today = subprocess.run(["docker", "exec", "jf", "date", "+%F"], capture_output=True, text=True).stdout.strip()
tomorrow = str(dt.date.fromisoformat(today) + dt.timedelta(days=1))
a = A("POST", "/PoyrazTema/Announce", {"TmdbId": 900001, "Kind": "movie", "Title": "Deneme Bir", "Year": 2020, "Date": tomorrow, "Users": [kids["izleyen"][1]]})
wait("film duyuru gününe kadar gizli", lambda: len(movies("izleyen")) == 1)
up = lambda n="izleyen": K(n, "GET", "/PoyrazTema/Announce/Upcoming")
td = lambda n="izleyen": K(n, "GET", "/PoyrazTema/Announce/Today")
assert len(up()) == 1 and td() == [] and up("digeri") == [], (up(), td())
wait("duyuru bildirimi gitti", lambda: any("yayında" in s["title"] for s in sent), 60)
assert not any("eklendi" in s["title"].lower() or "eklendi" in s["body"].lower() for s in sent), sent

print("— gün geldi —")
A("POST", f"/PoyrazTema/Announce/{a['Id']}/Date", {"Date": today})
wait("film görünür oldu", lambda: len(movies("izleyen")) == 2)
wait("Yakında'dan çıktı, Bugün yayında'ya geçti", lambda: up() == [] and [x["ItemId"] for x in td()] == [film["Id"]])
top = movies("izleyen")[0]
assert top["Id"] == film["Id"] and top["DateCreated"][:10] == dt.datetime.utcnow().strftime("%Y-%m-%d"), top
assert "PoyrazYakinda" not in (top.get("Tags") or []), top["Tags"]
other = next(x for x in movies("izleyen") if x["Id"] != film["Id"])
assert other["DateCreated"].startswith("2026-01-05"), "başka filme dokunulmamalı"
print("✓ eklenme tarihi bugün, en yeni sırada; öbür filme dokunulmadı")
wait("Sunucuna eklendi bildirimi", lambda: any(s["title"] == "Sunucuna eklendi" and s.get("item") == film["Id"] for s in sent), 60)
wait("duyuru yapılmayan kullanıcıya da", lambda: any(s["title"] == "Added to your server" for s in sent), 60)
A("POST", "/Library/Refresh")
time.sleep(130)  # iki tur daha: ikinci bildirim ya da tarihin geri dönmesi olmamalı
n = [s for s in sent if s.get("item") == film["Id"]]
assert len(n) == 2, ("yinelenen bildirim", sent)
assert movies("izleyen")[0]["DateCreated"] == top["DateCreated"], "tarama tarihi geri aldı"
print("✓ yinelenen bildirim yok, tarama tarihi bozmadı")

set_date(film["Id"], old)  # tarama eski tarihi geri yazmış gibi
wait("geri yazılan eski tarih düzeltildi", lambda: movies("izleyen")[0]["Id"] == film["Id"] and not movies("izleyen")[0]["DateCreated"].startswith("2026-01-05"))

print("— günü gelmiş ama dosyası olmayan duyuru —")
A("POST", "/PoyrazTema/Announce", {"TmdbId": 900003, "Kind": "movie", "Title": "Deneme Uc", "Year": 2022, "Date": today})
time.sleep(130)
assert len(up()) == 1 and len(td()) == 1, (up(), td())
assert not any("Deneme Uc" in s["body"] for s in sent), "dosya yokken bildirim gitmemeli"
print("✓ dosya yokken Yakında'da kalıyor, bildirim gitmiyor")
subprocess.run("cp -r '/tmp/hazir/Deneme Uc (2022) [tmdbid-900003]' /tmp/media/", shell=True, check=True)
A("POST", "/Library/Refresh")
wait("eklenince Bugün yayında'ya geçti", lambda: up() == [] and len(td()) == 2)
wait("bildirimi gitti", lambda: sum("Deneme Uc" in s["body"] or "Deneme Uc" in s["title"] for s in sent) >= 2, 60)
time.sleep(70)
m = [s for s in sent if "Deneme Uc" in s["body"] or "Deneme Uc" in s["title"]]
assert len(m) == 2, ("kullanıcı başına bir bildirim olmalı", m)
print("✓ kullanıcı başına tek bildirim")
log = subprocess.run("docker logs jf 2>&1", shell=True, capture_output=True, text=True).stdout
assert log.count("is now available") == 1, "kilit etiketi geri gelmemeli"
print("✓ kilit bir kez açıldı")
print("— günü gelmiş dizi duyurusunun üstüne yeni sezon —")
A("POST", "/Library/VirtualFolders?name=Diziler&collectionType=tvshows&refreshLibrary=true",
  {"LibraryOptions": {"PathInfos": [{"Path": "/dizi"}], "EnableInternetProviders": False}})


def eps(n=None):
    q = "/Items?Recursive=true&IncludeItemTypes=Episode"
    return sorted((x["ParentIndexNumber"], x["IndexNumber"]) for x in
                  (K(n, "GET", q + f"&userId={kids[n][1]}") if n else A("GET", q + f"&userId={uid}"))["Items"])


wait("iki bölüm kütüphanede", lambda: eps() == [(1, 1), (1, 2)])
dizi = {"TmdbId": 900010, "Kind": "tv", "Title": "Deneme Dizi", "Year": 2023}
A("POST", "/PoyrazTema/Announce", {**dizi, "Date": today, "HideSeasons": [1]})
wait("ilk sezon açıldı", lambda: any(x["TmdbId"] == 900010 for x in td()))
r = A("POST", "/PoyrazTema/Announce", {**dizi, "Date": tomorrow, "Note": "2. sezon", "HideSeasons": []})
assert r["Open"] == 2 and r["HiddenSeasons"] == [], r
time.sleep(15)
assert eps("izleyen") == [(1, 1), (1, 2)], ("açılmış bölümler kapanmamalı", eps("izleyen"))
x = next(x for x in up() if x["TmdbId"] == 900010)
assert x["SeriesId"] and x["Date"] == tomorrow and x["Note"] == "2. sezon", x
assert any(x["TmdbId"] == 900010 for x in td()), "ilk sezon Bugün yayında'da kalmalı"
print("✓ yeni sezon duyuruldu, ilk sezon açık")
try:
    A("POST", "/PoyrazTema/Announce", {**dizi, "Date": tomorrow})
    sys.exit("HATA: bekleyen duyurunun üstüne ikincisi eklenmemeli")
except urllib.error.HTTPError as e:
    m = e.read().decode()
    assert e.code == 400 and "duyurusu zaten var" in json.loads(m), m
print("✓ bekleyen duyuruda uyarı")
D = "/tmp/dizi/Deneme Dizi (2023) [tmdbid-900010]"
subprocess.run(["mkdir", "-p", D + "/Season 02"], check=True)
subprocess.run(["cp", D + "/Season 01/Deneme Dizi S01E01.mp4", D + "/Season 02/Deneme Dizi S02E01.mp4"], check=True)
A("POST", "/Library/Refresh")
wait("yeni bölüm geldi", lambda: (2, 1) in eps())
wait("yeni bölüm gününe kadar gizli", lambda: eps("izleyen") == [(1, 1), (1, 2)])
print("TAMAM")
