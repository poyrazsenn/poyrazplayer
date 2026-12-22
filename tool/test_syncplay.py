"""Birlikte izle uçtan uca denemesi: gerçek bir Jellyfin'e (docker, localhost:8096) iki kullanıcıyla bağlanır;
lib/syncplay.dart ile aynı istekleri aynı sırayla yapar. Yalnızca CI'da, geçici sunucuda çalışır."""
import json, subprocess, sys, threading, time, urllib.request, urllib.error
import websocket

U = "http://localhost:8096"


def req(m, p, tok="", dev="kurulum", body=None):
    a = f'MediaBrowser Client="Poyraz Player", Device="iPhone", DeviceId="{dev}", Version="4"' + (f', Token="{tok}"' if tok else "")
    r = urllib.request.Request(U + p, method=m, data=None if body is None else json.dumps(body).encode(),
                               headers={"Authorization": a, "Content-Type": "application/json"})
    with urllib.request.urlopen(r, timeout=30) as x:
        raw = x.read()
        return json.loads(raw) if raw else None


def retry(f, n=60):
    for i in range(n):
        try:
            v = f()
            if v:
                return v
        except Exception as e:
            v = e
        time.sleep(2)
    sys.exit(f"olmadı: {v}")


info = retry(lambda: (lambda i: i if i.get("Version") else None)(req("GET", "/System/Info/Public")))
print("Jellyfin", info["Version"])
if not info.get("StartupWizardCompleted"):
    retry(lambda: req("GET", "/Startup/User"))
    req("POST", "/Startup/Configuration", body={"UICulture": "en-US", "MetadataCountryCode": "US", "PreferredMetadataLanguage": "en"})
    req("POST", "/Startup/User", body={"Name": "ev", "Password": "deneme123"})
    req("POST", "/Startup/RemoteAccess", body={"EnableRemoteAccess": True, "EnableAutomaticPortMapping": False})
    req("POST", "/Startup/Complete")


class C:
    def __init__(s, name, pw, dev):
        s.dev = dev
        r = req("POST", "/Users/AuthenticateByName", dev=dev, body={"Username": name, "Pw": pw})
        s.tok, s.uid, s.msgs = r["AccessToken"], r["User"]["Id"], []

    def r(s, m, p, b=None):
        return req(m, p, s.tok, s.dev, b)

    def connect(s, key="ApiKey", header=True):
        h = [f'Authorization: MediaBrowser Client="Poyraz Player", Device="iPhone", DeviceId="{s.dev}", Version="4", Token="{s.tok}"'] if header else []
        s.ws = websocket.create_connection(f"ws://localhost:8096/socket?{key}={s.tok}&deviceId={s.dev}", header=h, timeout=60)
        threading.Thread(target=s.loop, daemon=True).start()

    def loop(s):
        try:
            while True:
                m = json.loads(s.ws.recv())
                if m["MessageType"].startswith("SyncPlay"):
                    s.msgs.append(m)
                    print("   ", s.dev, "<-", m["MessageType"], json.dumps(m["Data"])[:230])
        except Exception:
            pass

    def wait(s, what, t=12):
        end = time.time() + t
        while time.time() < end:
            for m in list(s.msgs):
                d = m["Data"]
                if what in (d.get("Command"), d.get("Type")):
                    s.msgs.remove(m)
                    return d
            time.sleep(.05)
        sys.exit(f"HATA: {s.dev} için {what} gelmedi")

    def ready(s, ticks, pl):
        now = time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime()) + ".000Z"
        s.r("POST", "/SyncPlay/Ready", {"When": now, "PositionTicks": ticks, "IsPlaying": False, "PlaylistItemId": pl})


a = C("ev", "deneme123", "telefon-a")
a.r("POST", "/Library/VirtualFolders?name=Filmler&collectionType=movies&refreshLibrary=true",
    {"LibraryOptions": {"PathInfos": [{"Path": "/media"}], "EnableInternetProviders": False}})
its = retry(lambda: (lambda l: l if len(l) == 2 else None)(a.r("GET", f"/Users/{a.uid}/Items?Recursive=true&IncludeItemTypes=Movie")["Items"]))
a.r("POST", "/Users/New", {"Name": "misafir", "Password": "misafir123"})
b = C("misafir", "misafir123", "telefon-b")

try:
    a.connect("api_key", header=False)
    print("eski api_key: kabul edildi")
except Exception as e:
    print("eski api_key: REDDEDİLDİ →", str(e)[:90])
a.msgs.clear()
a.connect(); b.connect()
g = a.r("POST", "/SyncPlay/New", {"GroupName": "ev ile izle"})
print("New yanıtı:", g)
a.wait("GroupJoined")
S = 10_000_000
a.r("POST", "/SyncPlay/SetNewQueue", {"PlayingQueue": [its[0]["Id"]], "PlayingItemPosition": 0, "StartPositionTicks": 5 * S})
q = a.wait("PlayQueue")
while not q["Data"]["Playlist"]:
    q = a.wait("PlayQueue")
pl = q["Data"]["Playlist"][0]["PlaylistItemId"]
a.ready(5 * S, pl)
a.wait("Unpause"); print("OK tek kişi oynuyor")
rooms = b.r("GET", "/SyncPlay/List"); print("odalar:", rooms); assert len(rooms) == 1
b.r("POST", "/SyncPlay/Join", {"GroupId": rooms[0]["GroupId"]})
b.wait("GroupJoined"); a.wait("UserJoined")
q = b.wait("PlayQueue"); start = q["Data"]["StartPositionTicks"]
b.ready(start, pl)
print("OK misafir katıldı")
time.sleep(.5)
for c in (a, b):
    if c is b: c.wait("Unpause")
for cmd in ("Pause", "Unpause"):
    a.msgs.clear(); b.msgs.clear()
    b.r("POST", "/SyncPlay/" + cmd)
    x, y = a.wait(cmd), b.wait(cmd)
    assert (x["When"], x["PositionTicks"]) == (y["When"], y["PositionTicks"])
    print("OK", cmd, "ikisine aynı anda")
a.msgs.clear(); b.msgs.clear()
a.r("POST", "/SyncPlay/Seek", {"PositionTicks": 20 * S})
for c in (a, b):
    t = c.wait("Seek")["PositionTicks"]; assert t == 20 * S
a.ready(20 * S, pl); b.ready(20 * S, pl)
a.wait("Unpause"); b.wait("Unpause"); print("OK sarma")
a.msgs.clear(); b.msgs.clear()
a.r("POST", "/SyncPlay/SetNewQueue", {"PlayingQueue": [its[1]["Id"]], "PlayingItemPosition": 0, "StartPositionTicks": 0})
for c in (a, b):
    p2 = c.wait("PlayQueue")["Data"]["Playlist"][0]; assert p2["ItemId"].replace("-", "") == its[1]["Id"]
a.ready(0, p2["PlaylistItemId"]); b.ready(0, p2["PlaylistItemId"])
a.wait("Unpause"); b.wait("Unpause"); print("OK bölüm değiştirme")
a.r("POST", "/SyncPlay/Leave"); b.wait("UserLeft"); print("OK ayrılma")
print("HEPSİ TAMAM")
