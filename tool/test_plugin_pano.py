"""Eklentinin Pano'da görünen her yeri gerçek Jellyfin'de üç dille açılır: ayar sayfası, görevler, eklenti açıklaması.
Türkçe tarayıcı Türkçe, ötekiler İngilizce görmeli. Yalnızca CI'da, geçici sunucuda çalışır; görüntüler /tmp/pano'ya yazılır."""
import datetime as dt, json, os, re, sys, time, urllib.request
from playwright.sync_api import sync_playwright

U = "http://localhost:8096"
ID = "5eacc010-65b0-4df5-b3de-6958a110efcb"
OUT = "/tmp/pano"
os.makedirs(OUT, exist_ok=True)
bad = 0


def check(ad, ok, neden=""):
    global bad
    print(("✓ " if ok else "✗ HATA: ") + ad + ("" if ok else f" — {str(neden)[:400]}"))
    bad += not ok


def req(m, p, tok="", body=None, dil=None):
    a = 'MediaBrowser Client="Deneme", Device="CI", DeviceId="pano", Version="1"' + (f', Token="{tok}"' if tok else "")
    h = {"Authorization": a, "Content-Type": "application/json", **({"Accept-Language": dil} if dil else {})}
    with urllib.request.urlopen(urllib.request.Request(U + p, method=m, headers=h, data=None if body is None else json.dumps(body).encode()), timeout=30) as x:
        raw = x.read()
        return json.loads(raw) if raw else None


def wait(ad, f, n=75):
    v = None
    for _ in range(n):
        try:
            v = f()
            if v:
                print("✓", ad)
                return v
        except Exception as e:
            v = e
        time.sleep(2)
    sys.exit(f"HATA: {ad} — {v}")


# açılırken önce bir bekleme sunucusu cevap veriyor; onda sürüm yok
wait("sunucu açıldı", lambda: (req("GET", "/System/Info/Public") or {}).get("Version"))
wait("ilk kullanıcı", lambda: req("GET", "/Startup/User"))
req("POST", "/Startup/Configuration", body={"UICulture": "en-US", "MetadataCountryCode": "US", "PreferredMetadataLanguage": "en"})
req("POST", "/Startup/User", body={"Name": "ev", "Password": "deneme123"})
req("POST", "/Startup/RemoteAccess", body={"EnableRemoteAccess": True, "EnableAutomaticPortMapping": False})
req("POST", "/Startup/Complete")
r = req("POST", "/Users/AuthenticateByName", body={"Username": "ev", "Pw": "deneme123"})
tok, uid = r["AccessToken"], r["User"]["Id"]
bilgi = req("GET", "/System/Info/Public")
print("Jellyfin", bilgi["Version"], "· eklenti", [p["Version"] for p in req("GET", "/Plugins", tok) if p["Name"] == "Poyraz Tema"])
req("POST", "/Library/VirtualFolders?name=Movies&collectionType=movies&refreshLibrary=true", tok,
    {"LibraryOptions": {"PathInfos": [{"Path": "/media"}], "EnableInternetProviders": False}})
son = [time.time()]


def filmler():
    if req("GET", f"/Items?Recursive=true&IncludeItemTypes=Movie&userId={uid}", tok)["TotalRecordCount"] == 2:
        return True
    if time.time() - son[0] > 25:  # açılış görevleri sürerken istenen ilk tarama bazen boşa gidiyor
        son[0] = time.time()
        req("POST", "/Library/Refresh", tok)


wait("film kütüphanede", filmler)
req("POST", "/PoyrazTema/Announce", tok, {"TmdbId": 900009, "Kind": "movie", "Title": "Salt and Stone", "Year": 2026,
                                          "Date": str(dt.date.today() + dt.timedelta(days=9)), "Note": "", "Users": []})

# ---- sunucunun verdiği yazılar ----
GOREV = {"en": {"Find missing theme music", "Download missing trailers", "Clean up leftover trailers"},
         "tr": {"Eksik tema müziklerini bul", "Eksik fragmanları indir", "Sahipsiz fragmanları temizle"}}
for dil, beklenen in ((None, "en"), ("en-US,en;q=0.9", "en"), ("de-DE,de;q=0.9", "en"), ("tr-TR,tr;q=0.9,en;q=0.8", "tr")):
    g = {t["Name"] for t in req("GET", "/ScheduledTasks", tok, dil=dil) if t["Category"] == "Poyraz Tema"}
    check(f"görev adları ({dil}): {beklenen}", g == GOREV[beklenen], g)
    d = next(p["Description"] for p in req("GET", "/Plugins", tok, dil=dil) if p["Name"] == "Poyraz Tema")
    check(f"eklenti açıklaması ({dil}): {beklenen}", d.startswith("Poyraz Player'ın" if beklenen == "tr" else "The server side"), d)

# ---- Pano ----
kimlik = {"Servers": [{"ManualAddress": U, "LocalAddress": U, "manualAddressOnly": True, "Id": bilgi["Id"], "Name": bilgi["ServerName"], "LastConnectionMode": 2,
                       "AccessToken": tok, "UserId": uid, "DateLastAccessed": int(time.time() * 1000)}]}
turkce = re.compile("[çğışÇĞİŞöüÖÜ]")
with sync_playwright() as p:
    b = p.chromium.launch(executable_path="/usr/bin/google-chrome", args=["--no-sandbox"])
    for yer, ad in (("en-US", "en"), ("tr-TR", "tr"), ("de-DE", "de")):
        hata, uyari = [], []
        pg = b.new_context(locale=yer, viewport={"width": 1100, "height": 900}).new_page()
        pg.on("pageerror", lambda e: hata.append(str(e)))
        pg.add_init_script(f"localStorage.setItem('jellyfin_credentials', {json.dumps(json.dumps(kimlik))}); localStorage.setItem('enableAutoLogin', 'true')")
        pg.goto(f"{U}/web/#/configurationpage?name=Poyraz%20Tema")
        try:
            pg.wait_for_selector("#PoyrazTemaConfigPage #ptMissing > *", timeout=60000)
        except Exception as e:
            pg.screenshot(path=f"{OUT}/{ad}-acilmadi.png")
            check(f"[{ad}] ayar sayfası açıldı", False, f"{pg.url} {e}")
            continue
        time.sleep(2)
        metin = pg.evaluate("document.querySelector('#PoyrazTemaConfigPage').innerText + '\\n' + [...document.querySelectorAll('#PoyrazTemaConfigPage [placeholder]')].map(e => e.placeholder).join('\\n')"
                            " + '\\n' + [...document.querySelectorAll('#PoyrazTemaConfigPage option')].map(e => e.textContent).join('\\n')")
        print(f"[{ad}] sayfanın dili:", pg.evaluate("document.documentElement.lang"))
        if ad == "tr":
            check("[tr] ayar sayfası Türkçe", "Kaydet" in metin and "Movies" not in metin, metin)
        else:
            check(f"[{ad}] ayar sayfası İngilizce", "Save" in metin and not turkce.search(metin), [x for x in metin.split("\n") if turkce.search(x)] or metin)
        check(f"[{ad}] filmler listelendi", "Deneme Bir" in metin, metin[-600:])
        check(f"[{ad}] duyuru listelendi", "Salt and Stone" in metin, metin[-600:])
        pg.evaluate("scrollTo(0, 0)")
        pg.screenshot(path=f"{OUT}/{ad}-ayar.png", full_page=True)
        # mesaj: hazır yeni yıl metni, ileri saate ayarla, listede gör, sil
        try:
            pg.click("#msYear")
            baslik = "Mutlu yıllar! 🎉" if ad == "tr" else "Happy New Year! 🎉"
            check(f"[{ad}] yeni yıl metni kutulara geldi", pg.input_value("#msTitle") == baslik and len(pg.input_value("#msBody")) > 20, pg.input_value("#msTitle"))
            pg.fill("#msAt", time.strftime("%Y-%m-%dT%H:%M", time.localtime(time.time() + 86400)))
            pg.click("#msSend")
            pg.wait_for_function("t => document.querySelector('#msList').innerText.includes(t)", arg=baslik, timeout=15000)
            time.sleep(1)
            pg.screenshot(path=f"{OUT}/{ad}-mesaj-gitti.png")
            pg.evaluate("document.querySelectorAll('.dialogContainer, .dialogBackdrop').forEach(e => e.remove())")
            pg.evaluate("document.querySelector('#msYear').scrollIntoView()")
            pg.screenshot(path=f"{OUT}/{ad}-mesaj.png")
            liste = req("GET", "/PoyrazTema/Message", tok)
            check(f"[{ad}] mesaj yarına ayarlandı", len(liste) == 1 and not liste[0]["Sent"], liste)
            pg.evaluate("document.querySelector('#msList button').click()")
            time.sleep(2)
            check(f"[{ad}] mesaj silindi", req("GET", "/PoyrazTema/Message", tok) == [])
        except Exception as e:
            pg.screenshot(path=f"{OUT}/{ad}-mesaj-hata.png")
            check(f"[{ad}] mesaj bölümü", False, e)
        # kaydedince değerler bozulmamalı
        once = req("GET", f"/Plugins/{ID}/Configuration", tok)
        pg.click("#PoyrazTemaConfigForm button[type=submit]")
        time.sleep(3)
        pg.screenshot(path=f"{OUT}/{ad}-kaydedildi.png")
        sonra = req("GET", f"/Plugins/{ID}/Configuration", tok)
        check(f"[{ad}] kaydedince ayarlar aynı", once == sonra, (once, sonra))
        for url, dosya, var in ((f"{U}/web/#/dashboard/tasks", "gorevler", GOREV["tr" if ad == "tr" else "en"]),
                                (f"{U}/web/#/dashboard/plugins/{ID.replace('-', '')}?name=Poyraz%20Tema", "eklenti", {"kilit ekranı" if ad == "tr" else "lock screen"})):
            pg.goto(url)
            try:
                pg.wait_for_function("t => t.every(x => document.body.innerText.includes(x))", arg=list(var), timeout=30000)
                check(f"[{ad}] {dosya}", True)
            except Exception:
                check(f"[{ad}] {dosya}", False, (var, pg.inner_text("body")[:800]))
            time.sleep(1)
            pg.screenshot(path=f"{OUT}/{ad}-{dosya}.png")
        check(f"[{ad}] sayfada hata yok", not [h for h in hata if "poyraz" in h.lower()], hata)
        if hata:
            print("   (Pano'nun kendi hataları)", hata[:3])
    b.close()
print("TAMAM" if not bad else f"{bad} HATA")
sys.exit(1 if bad else 0)
