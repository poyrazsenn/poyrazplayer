"""Android TV derlemesini benzeticide, gerçek bir Jellyfin'le ve yalnızca kumanda tuşlarıyla dener (CI).

  dene.py sunucu  → docker'da Jellyfin; tool/preview/img'deki uydurma yapımlarla kütüphane kurar
  dene.py donus   → yalnızca ana ekrana gidip dönme (commit iletisinde [yalnız dönüş])
  dene.py yol     → yalnızca görüntünün yolları: doğrudan, ekran kartı, kopyalama; işlemci yükü (commit iletisinde [yalnız yol])
  dene.py gez     → APK'yı kurar, tuşlarla gezer; ekran görüntülerini /tmp/ekran'a yazar, oynatmayı Jellyfin'in
                    oturum bilgisinden doğrular"""
import datetime
import json
import os
import pathlib
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request

U = "http://localhost:8096"
M = pathlib.Path("/tmp/tvmedya")
IMG = pathlib.Path(__file__).resolve().parent.parent / "preview/img"
OUT = pathlib.Path("/tmp/ekran")
PKT = "com.poyrazsenn.poyrazplayer.deneme"
fails = []


def req(m, p, tok="", body=None, dev="kurulum"):
    a = f'MediaBrowser Client="kurulum", Device="CI", DeviceId="{dev}", Version="1"' + (f', Token="{tok}"' if tok else "")
    r = urllib.request.Request(U + p.replace(" ", "%20"), method=m, data=None if body is None else json.dumps(body).encode(),
                               headers={"Authorization": a, "Content-Type": "application/json"})
    with urllib.request.urlopen(r, timeout=60) as x:
        raw = x.read()
        try:
            return json.loads(raw) if raw else None
        except ValueError:
            return raw.decode(errors="replace")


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
        time.sleep(1.5)
    print("✗", what, "—", str(v)[:300], flush=True)
    if must:
        sys.exit("DURDU: " + what)
    return None


def check(name, ok, info=""):
    print(("✓ " if ok else "✗ HATA: ") + name + ("" if ok else f" — {str(info)[:500]}"), flush=True)
    if not ok:
        fails.append(name)
    return ok


def sh(c, **k):
    return subprocess.run(c, shell=True, capture_output=True, text=True, **k)


# ======================= sunucu =======================
FILM = {"tuz": ("Tuz ve Taş", 2024, "Dram", "Kapanan tuz ocağının son bekçisi, yıllar önce gömülen bir sırrın peşine düşer."),
        "tren": ("Gece Treni", 2025, "Gerilim", "Kasabaya gelen son trenin yolcuları, istasyonun yirmi yıldır kapalı olduğunu öğrenir. Dışarıda kar bastırırken trenin saati "
                 "geriye doğru işlemeye başlar ve herkes, o gece neden bu trene bindiğini hatırlamak zorunda kalır. Sabaha kadar yalnızca bir istasyon vardır."),
        "mavi": ("Mavi Saat", 2023, "Romantik", "Her gün aynı iskelede, aynı saatte iki yabancı."),
        "vagon": ("Son Vagon", 2026, "Macera", "Bozkırda duran bir vagon ve içindeki harita."),
        "fener": ("Eski Fener", 2022, "Gizem", "Sönen fenerin ışığı bir gece kendiliğinden yanar.")}
DIZI = {"kuzey": ("Kuzey Hattı", 2026, "Gizem", "Kutup hattında kaybolan bir ekibin ardından gönderilen son tren.", {1: 6, 2: 3}),
        "liman": ("Sessiz Liman", 2025, "Dram", "Balıkçıların sustuğu bir kasabada geçen kış.", {1: 3}),
        "kar": ("Kar Yolu", 2024, "Gizem", "Kapanan dağ yolunda mahsur kalan bir köyün ilk kışı.", {1: 2})}


def nfo(p, tag, **k):
    p.write_text(f'<?xml version="1.0" encoding="utf-8"?>\n<{tag}>' + "".join(f"<{a}>{b}</{a}>" for a, b in k.items()) + f"</{tag}>")


def sunucu():
    for s, t in (("tur", "Türkçe altyazı satırı"), ("eng", "English subtitle line")):
        pathlib.Path(f"/tmp/{s}.srt").write_text("".join(
            f"{i + 1}\n00:{i * 4 // 60:02}:{i * 4 % 60:02},000 --> 00:{(i * 4 + 3) // 60:02}:{(i * 4 + 3) % 60:02},500\n{t} {i + 1}\n\n" for i in range(110)))
    r = sh("ffmpeg -loglevel error -y -f lavfi -i testsrc2=s=1280x720:r=24 -f lavfi -i sine=440:b=4 -f lavfi -i sine=660 -i /tmp/tur.srt -i /tmp/eng.srt "
           "-t 420 -map 0 -map 1 -map 2 -map 3 -map 4 -c:v libx264 -preset ultrafast -crf 30 -g 48 -pix_fmt yuv420p -c:a aac -b:a 96k -c:s srt "
           "-metadata:s:a:0 language=tur -metadata:s:a:1 language=eng -metadata:s:s:0 language=tur -metadata:s:s:1 language=eng /tmp/ornek.mkv")
    assert r.returncode == 0, r.stderr
    print("örnek video", os.path.getsize("/tmp/ornek.mkv") // 1024, "KB")
    # 4K örnek: yüzey ekran çözünürlüğüne iniyor mu (benzetici yazılımla çözüyor, kare hızı düşük tutulur)
    r = sh("ffmpeg -loglevel error -y -f lavfi -i testsrc2=s=3840x2160:r=6 -f lavfi -i sine=440 -t 180 -map 0 -map 1 "
           "-c:v libx264 -preset ultrafast -crf 34 -g 12 -pix_fmt yuv420p -c:a aac -b:a 96k /tmp/ornek4k.mkv")
    assert r.returncode == 0, r.stderr

    # Mi Stick 4K'da kasan filmin eşi: 1918×802, 24 kare, 10 Mb/sn H.264, EAC3 5.1, gömülü Türkçe altyazı
    r = sh("ffmpeg -loglevel error -y -f lavfi -i testsrc2=s=1918x802:r=24000/1001 -f lavfi -i sine=440:b=4 -i /tmp/tur.srt -t 420 -map 0 -map 1 -map 2 "
           "-vf noise=alls=10:allf=t -c:v libx264 -preset ultrafast -b:v 10M -maxrate 14M -bufsize 20M -g 96 -pix_fmt yuv420p "
           "-c:a eac3 -ac 6 -b:a 768k -c:s srt -metadata:s:a:0 language=eng -metadata:s:s:0 language=tur /tmp/ornekstick.mkv")
    assert r.returncode == 0, r.stderr
    # aynı filmin iki değişik hâli (donma aranırken): kenarları 16'nın katı olan ve düşük bit hızlı olan
    for ad, olcu, hiz in (("stickb", "1920x800", "10M"), ("stickc", "1918x802", "2M")):
        r = sh(f"ffmpeg -loglevel error -y -f lavfi -i testsrc2=s={olcu}:r=24000/1001 -f lavfi -i sine=440:b=4 -i /tmp/tur.srt -t 150 -map 0 -map 1 -map 2 "
               f"-vf noise=alls=10:allf=t -c:v libx264 -preset ultrafast -b:v {hiz} -maxrate {hiz} -bufsize 20M -g 96 -pix_fmt yuv420p "
               f"-c:a eac3 -ac 6 -b:a 768k -c:s srt -metadata:s:a:0 language=eng -metadata:s:s:0 language=tur /tmp/ornek{ad}.mkv")
        assert r.returncode == 0, r.stderr
    # çiplerin çözemediği tür (H.264 10 bit): doğrudan yol olmayınca uygulama kendiliğinden öteki yola geçmeli
    r = sh("ffmpeg -loglevel error -y -f lavfi -i testsrc2=s=1280x720:r=24 -f lavfi -i sine=440:b=4 -t 180 -map 0 -map 1 "
           "-c:v libx264 -preset ultrafast -crf 26 -g 48 -pix_fmt yuv420p10le -c:a aac -b:a 96k /tmp/ornek10bit.mkv")
    assert r.returncode == 0, r.stderr
    print("Mi Stick örneği", os.path.getsize("/tmp/ornekstick.mkv") // 1024 // 1024, "MB")

    def art(k, d):
        for a, b in (("p.jpg", "poster.jpg"), ("l.jpg", "backdrop.jpg"), ("logo.png", "logo.png")):
            if (IMG / f"{k}-{a}").exists():
                sh(f"cp '{IMG}/{k}-{a}' '{d}/{b}'")

    for k, (ad, yil, tur, konu) in FILM.items():
        d = M / "filmler" / f"{ad} ({yil})"
        d.mkdir(parents=True)
        ornek = {"fener": "4k", "tren": "stick", "mavi": "10bit", "tuz": "stickb", "vagon": "stickc"}.get(k, "")
        sh(f"cp --reflink=auto /tmp/ornek{ornek}.mkv '{d}/{ad} ({yil}).mkv'")
        nfo(d / f"{ad} ({yil}).nfo", "movie", title=ad, year=yil, plot=konu, genre=tur, mpaa="13+", rating="7.4")
        art(k, d)
    for k, (ad, yil, tur, konu, sez) in DIZI.items():
        d = M / "diziler" / f"{ad} ({yil})"
        d.mkdir(parents=True)
        nfo(d / "tvshow.nfo", "tvshow", title=ad, year=yil, plot=konu, genre=tur)
        art(k, d)
        for s, n in sez.items():
            b = d / f"Season {s:02}"
            b.mkdir()
            for e in range(1, n + 1):
                sh(f"cp --reflink=auto /tmp/ornek.mkv '{b}/{ad} S{s:02}E{e:02}.mkv'")
                nfo(b / f"{ad} S{s:02}E{e:02}.nfo", "episodedetails", title=["Hat", "Makas", "Tipi", "İstasyon", "Buz", "Dönüş"][e - 1], season=s, episode=e,
                    plot="Bölümün kısa özeti: ekip geceyi terk edilmiş istasyonda geçirir.")
    sh(f"docker run -d --name jf -p 8096:8096 -v /tmp/tvcfg:/config -v {M}:/medya:ro jellyfin/jellyfin:latest")
    wait("sunucu açıldı", lambda: (req("GET", "/System/Info/Public") or {}).get("Version"))
    wait("ilk kullanıcı", lambda: req("GET", "/Startup/User"))
    req("POST", "/Startup/Configuration", body={"UICulture": "tr", "MetadataCountryCode": "TR", "PreferredMetadataLanguage": "tr"})
    req("POST", "/Startup/User", body={"Name": "poyraz", "Password": "deneme123"})
    req("POST", "/Startup/RemoteAccess", body={"EnableRemoteAccess": True, "EnableAutomaticPortMapping": False})
    req("POST", "/Startup/Complete")
    tok, uid = giris()
    for n, t in (("Filmler", "movies"), ("Diziler", "tvshows")):
        req("POST", f"/Library/VirtualFolders?name={n}&collectionType={t}&refreshLibrary=false", tok,
            {"LibraryOptions": {"PathInfos": [{"Path": "/medya/" + n.lower()}], "EnableInternetProviders": False, "EnableRealtimeMonitor": False}})
    req("POST", "/Library/Refresh", tok)
    want = len(FILM) + sum(sum(x[4].values()) for x in DIZI.values())
    wait("kütüphane", lambda: len(ogeler(tok, uid, "Movie,Episode")) == want, 240)
    wait("tarama bitti", lambda: all(t["State"] == "Idle" for t in req("GET", "/ScheduledTasks", tok) if t["Key"] == "RefreshLibrary"), 240)
    # yarım kalanlar
    l = {x["Name"]: x for x in ogeler(tok, uid, "Movie")}
    ep = [x for x in ogeler(tok, uid, "Episode") if x["SeriesName"] == "Kuzey Hattı"]
    for x, dk in ((l["Tuz ve Taş"], 1), (l["Son Vagon"], 1), (l["Gece Treni"], 1), (next(e for e in ep if (e["ParentIndexNumber"], e["IndexNumber"]) == (1, 2)), 3)):
        req("POST", f"/UserItems/{x['Id']}/UserData?userId={uid}", tok, {"PlaybackPositionTicks": dk * 600000000, "Played": False})
    req("POST", f"/UserFavoriteItems/{l['Mavi Saat']['Id']}?userId={uid}", tok)
    # eklenme tarihleri: dosyalar az önce oluşturulduğu için hepsi "bugün" görünür, eski bir kütüphaneye benzetilir
    for ad, gun in (("Gece Treni", 10), ("Tuz ve Taş", 20), ("Mavi Saat", 45), ("Eski Fener", 400)):
        tarihle(tok, uid, l[ad]["Id"], gun)
    for x in ogeler(tok, uid, "Episode"):
        no = (x["ParentIndexNumber"], x["IndexNumber"])
        # Kuzey Hattı'nın 2. sezonu 100 gün önce başlamış, son iki bölümü dün gelmiş
        tarihle(tok, uid, x["Id"], {"Sessiz Liman": 60, "Kar Yolu": 200}.get(x["SeriesName"], 1 if no in ((2, 2), (2, 3)) else 100))
    for x in ogeler(tok, uid, "Season"):
        tarihle(tok, uid, x["Id"], 100)
    # dizinin "son eklenen" tarihi bölümlerinden yeniden hesaplansın (gerçek kütüphanede taramada olur)
    for x in ogeler(tok, uid, "Series"):
        req("POST", f"/Items/{x['Id']}/Refresh?metadataRefreshMode=Default&imageRefreshMode=None", tok)
    dizi = next(v["Id"] for v in req("GET", f"/Users/{uid}/Views", tok)["Items"] if v["Name"] == "Diziler")
    sonlar = lambda: req("GET", f"/Users/{uid}/Items/Latest?ParentId={dizi}&Limit=16&Fields=DateCreated,DateLastMediaAdded", tok)
    bugun = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d")
    wait("dizilerin tarihi bölümlerininki oldu", lambda: all(not (x.get("DateLastMediaAdded") or "").startswith(bugun) for x in sonlar()), 60, must=False)
    son = sonlar()
    print("sunucunun son dizileri", [(x["Type"], x.get("SeriesName") or x["Name"], x.get("DateLastMediaAdded"), x["DateCreated"][:10]) for x in son])
    once = (datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=15)).strftime("%Y-%m-%dT%H:%M:%SZ")
    n = len(req("GET", f"/Users/{uid}/Items?Recursive=true&IncludeItemTypes=Movie,Episode&MinDateCreated={once}", tok)["Items"])
    print(f"Jellyfin'e 'son 15 gün' süzgeciyle sorulunca gelen: {n}, kütüphanedeki dosya: {want}")
    check("Jellyfin eklenme tarihine göre süzmüyor (uygulama kendisi süzer)", n == want, n)


def giris():
    r = req("POST", "/Users/AuthenticateByName", body={"Username": "poyraz", "Pw": "deneme123"})
    return r["AccessToken"], r["User"]["Id"]


def tarihle(tok, uid, i, gun):
    x = req("GET", f"/Users/{uid}/Items/{i}", tok)
    x["DateCreated"] = (datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=gun)).strftime("%Y-%m-%dT%H:%M:%SZ")
    req("POST", f"/Items/{i}", tok, x)


def ogeler(tok, uid, kind):
    return req("GET", f"/Items?userId={uid}&Recursive=true&IncludeItemTypes={kind}&Fields=Path", tok)["Items"]


# ======================= kumanda =======================
def adb(*a, out=False):
    r = subprocess.run(["adb", *a], capture_output=True, timeout=120)
    return r.stdout if out else r.stdout.decode(errors="replace")


def tus(*k, ara=.8):
    for x in k:
        x, n = (x.split("*") + ["1"])[:2]
        for _ in range(int(n)):
            adb("shell", "input", "keyevent", "KEYCODE_" + {"ok": "DPAD_CENTER", "sag": "DPAD_RIGHT", "sol": "DPAD_LEFT", "yukari": "DPAD_UP",
                                                            "asagi": "DPAD_DOWN", "geri": "BACK"}.get(x, x))
            time.sleep(ara)


def yaz(t):
    adb("shell", "input", "text", t.replace(" ", "%s"))
    time.sleep(.6)


sayi = 0


def cek(ad, bekle=1.0):
    global sayi
    time.sleep(bekle)
    sayi += 1
    OUT.mkdir(exist_ok=True)
    p = OUT / f"{sayi:02}-{ad}.png"
    p.write_bytes(adb("exec-out", "screencap", "-p", out=True))
    print("📷", p.name, flush=True)
    return p


def renkli(p):
    """Ortadaki alanın ne kadarı canlı renkte (örnek video renk çubuklarıdır; siyah ekran 0 verir)"""
    from PIL import Image
    im = Image.open(p).convert("RGB").resize((96, 54)).crop((8, 12, 60, 38))
    px = list(im.getdata())
    return round(sum(max(q) - min(q) > 90 for q in px) / len(px), 2)


def goruntu(ad, p):
    v = renkli(p)
    check(ad, v > .3, v)


def yazilar():
    """Ekrandaki yazılar (erişilebilirlik ağacından)"""
    adb("shell", "uiautomator", "dump", "/sdcard/u.xml")
    x = adb("shell", "cat", "/sdcard/u.xml")
    return [t for t in re.findall(r'(?:text|content-desc)="([^"]+)"', x)]


def oturum(tok):
    """TV'nin oynattığı: (öğe adı, saniye, duraklatılmış mı)"""
    for s in req("GET", "/Sessions", tok):
        if s.get("Client") == "Poyraz Player" and s.get("NowPlayingItem"):
            p = s["PlayState"]
            return s["NowPlayingItem"]["Name"], (p.get("PositionTicks") or 0) / 1e7, p.get("IsPaused")
    return None


def basla():
    """APK'yı kurar, açar, kodla giriş yapar"""
    tok, uid = giris()
    print(adb("shell", "getprop", "ro.build.version.release").strip(), adb("shell", "wm", "size").strip(), adb("shell", "wm", "density").strip())
    print(adb("install", "-r", "build/app/outputs/flutter-apk/app-release.apk").strip())
    print(adb("shell", "cmd", "locale", "set-app-locales", PKT, "--locales", "tr-TR").strip())
    print("çizim", {k: adb("shell", "getprop", k).strip() for k in ("ro.hardware.egl", "ro.hardware.vulkan", "ro.product.model")},
          re.findall(r"GLES: .*", adb("shell", "dumpsys", "SurfaceFlinger"))[:1])
    adb("shell", "settings", "put", "global", "hide_error_dialogs", "1")  # yavaş açılan sistemin "yanıt vermiyor" kutusu öne geçmesin
    adb("shell", "setprop", "log.tag.PoyrazTV", "VERBOSE")
    adb("logcat", "-G", "8M")
    adb("logcat", "-c")
    adb("shell", "am", "start", "-n", f"{PKT}/com.poyrazsenn.jellyplus.MainActivity")
    cek("acilis", 1.2)
    cek("giris", 9)
    # sunucu adresi: orta tuş klavyeyi açar (telefon sistemi ilk yön tuşunu dokunmatik kipten çıkmak için yutar)
    tus("yukari")
    tus("ok")
    cek("klavye", 2)
    if "atv" in adb("shell", "getprop", "ro.product.model"):
        # TV klavyesinde yön tuşları klavyenin içinde gezmeli; geri tuşu klavyeyi kapatınca yeniden uygulamada
        tus("sag*2"); cek("klavyede-gezinme")
        yaz("10.0.2.2:8096"); cek("adres-yazildi")
        tus("geri"); cek("klavye-kapandi")
        tus("asagi")
    else:
        yaz("10.0.2.2:8096"); cek("adres-yazildi")
        tus("ENTER")
    cek("adresten-asagi")
    tus("ok")
    time.sleep(3)
    cek("kod")
    kod = wait("ekranda kod", lambda: next((m.group(1) for t in yazilar() for m in [re.search(r"\b(\d{6})\b", t)] if m), None), 40, must=False)
    if kod:
        req("POST", f"/QuickConnect/Authorize?code={kod}&userId={uid}", tok)
        time.sleep(9)
    else:
        # kodsuz: kullanıcı adı ve şifreyle
        tus("sag")
        tus("ok"); yaz("poyraz"); tus("ENTER"); tus("ok"); yaz("deneme123"); tus("ENTER")
        time.sleep(9)
    cek("ana-sayfa", 4)
    if not wait("giriş yapıldı", lambda: any(s.get("Client") == "Poyraz Player" for s in req("GET", "/Sessions", tok)), 20, must=False):
        fails.append("giriş")
        son()
    return tok


def odaktaki():
    return next((x.strip()[-90:] for x in adb("shell", "dumpsys", "window").splitlines() if "mCurrentFocus" in x), "")


def ana_ekrana_gidip_don(tok, ad):
    """Oynatırken ana ekran tuşu: film arkada sürmesin; dönünce görüntü ve kumanda çalışsın"""
    tus("HOME")
    wait("ana ekrana geçti", lambda: odaktaki() and PKT not in odaktaki(), 30, must=False)
    # sistem, arkada kalan uygulamayı ancak ana ekran çizilince durdurur (yavaş benzeticide saniyeler sürer)
    t0 = time.time()
    check("ana ekran tuşu duraklattı", wait("arkada duraklatılmış", lambda: oturum(tok)[2], 25, must=False), (oturum(tok), odaktaki()))
    print("duraklama", round(time.time() - t0, 1), "sn")
    adb("shell", "am", "start", "-n", f"{PKT}/com.poyrazsenn.jellyplus.MainActivity")
    wait("uygulama öne geldi", lambda: PKT in odaktaki(), 30, must=False); time.sleep(3)
    tus("ok"); time.sleep(4)
    h = oturum(tok)
    if not check("dönünce ilk basışta sürüyor", h and h[2] is False, (h, odaktaki())):
        print("klavye", adb("shell", "settings", "get", "secure", "default_input_method").strip())
        print("\n".join(x.strip()[:200] for x in adb("shell", "dumpsys", "input").splitlines() if re.search(r"FocusedWindows|FocusRequest|name='.*(poyraz|ActivityRecordInput)", x))[:1500])
        print("\n".join(x[:220] for x in adb("logcat", "-d").splitlines()[-400:] if re.search(r"InputDispatcher|WindowManager|InputMethod|KeyEvent|inputmethod", x))[-3000:])
        tus("ok"); time.sleep(4)
        check("dönünce ikinci basışta sürüyor", (oturum(tok) or (0, 0, 1))[2] is False, (oturum(tok), odaktaki()))
    goruntu("dönünce görüntü çıkıyor", cek(ad, 5))


def cik(tok):
    for _ in range(4):
        if not oturum(tok):
            break
        tus("geri"); time.sleep(3)


def motor():
    """Oynatma motorunun günlükteki son görüntü çıkışı: (çıkış, kare biçimi)"""
    v = re.findall(r"cplayer info: VO: \[(\w+)\] (.*)", adb("logcat", "-d", "-s", "flutter:V"))
    return (v[-1][0], v[-1][1].strip().split()[-1]) if v else ("", "")


def isler():
    """Uygulamanın iş parçacıkları: {(no, ad): şimdiye kadarki işlemci süresi (sn)}"""
    pid = adb("shell", "pidof", PKT).split()
    if not pid:
        raise RuntimeError("uygulama çalışmıyor")
    s = {}
    for x in adb("shell", f"cat /proc/{pid[0]}/task/*/stat").splitlines():
        m = re.match(r"(\d+) \((.*)\) (.*)", x)
        if m:
            a = m.group(3).split()
            s[(m.group(1), m.group(2))] = (int(a[11]) + int(a[12])) / 100
    return s


def yuk(ad, sn=12):
    a, t = isler(), time.time()
    time.sleep(sn)
    b, dt = isler(), time.time() - t
    p = sorted(((round((v - a.get(k, 0)) / dt * 100), k[1]) for k, v in b.items()), reverse=True)
    v = sum(x[0] for x in p)
    m = re.search(r"TOTAL(?: PSS)?:?\s+(\d+)", adb("shell", "dumpsys", "meminfo", PKT))
    print(f"   işlemci yükü, {ad}: %{v} (bir çekirdeğin) · bellek {int(m.group(1)) // 1024 if m else '?'} MB · "
          + ", ".join(f"{n} {y}" for y, n in p[:6] if y > 0), flush=True)
    return v


def panel(satir, ses=1):
    """Ses ve altyazı menüsünü açar, sol sütunda satıra iner. [ses]: filmdeki ses parçası sayısı.
    Sütun: ses parçaları, hız, gece modu, giriş/jenerik atla, görüntü yolu, oynatma bilgisi"""
    tus("yukari"); time.sleep(.6)
    tus("ok"); time.sleep(.8)
    tus(f"asagi*{ses - 1 + {'yol': 4, 'bilgi': 5}[satir]}", ara=.35)


def yol():
    """Görüntünün ekrana gittiği yollar: ikisinde de görüntü çıksın, doğrudan yolda işlemci boş kalsın"""
    tok = basla()
    cz = sorted(set(re.findall(r"\b((?:c2|OMX)\.[\w.]*(?:avc|h264)[\w.]*decoder)", adb("shell", "dumpsys", "media.player"))))
    print("H.264 çözücüler:", cz)
    cip = any(not c.startswith("OMX.google") for c in cz)  # motor Google'ın eski yazılım çözücüsünü kullanmıyor
    beklenen = ("mediacodec_embed", "mediacodec") if cip else ("gpu", "yuv420p")
    # Android 11 simülatörünün çözücüsü tam kareye sarınca takılıyor (kumandayla sarma ana kareye gider, orada takılmamalı)
    takilan = adb("shell", "getprop", "ro.build.version.sdk").strip() == "30"

    def dogru(m):
        return m == beklenen
    # devam et sırasında ikinci: Mi Stick 4K'da kasan filmin eşi
    tus("asagi*2"); tus("sag"); cek("devam-karti")
    tus("ok")
    wait("oynatma başladı", lambda: oturum(tok), 60, must=False)
    goruntu("açılışta görüntü çıkıyor", cek("yol-acilis", 7))
    print("motor", motor(), "oturum", oturum(tok))
    check("film doğru yolda açıldı", dogru(motor()), motor())
    y = {"Doğrudan": yuk("Doğrudan")}
    panel("bilgi"); tus("ok"); cek("yol-menu"); tus("geri"); cek("yol-bilgi", 3)
    for i, ad in enumerate(("Kopyalama", "Doğrudan", "Kopyalama", "Doğrudan")):
        once = oturum(tok) or ("", 0, None)
        panel("yol"); tus("ok"); tus("geri"); time.sleep(9)
        simdi = oturum(tok) or ("", 0, None)
        check(f"{i + 1}. değişim: kaldığı yerden sürüyor", simdi[1] >= once[1] - 3, (once, simdi))
        goruntu(f"{i + 1}. değişim, {ad}: görüntü çıkıyor", cek(f"yol-{i + 1}-{ad[:3].lower()}", 3))
        m = motor()
        print("motor", m, "oturum", oturum(tok))
        check(f"{ad} yoluna geçti", dogru(m) if ad == "Doğrudan" else m[0] == "gpu", m)
        y[f"{ad} {i + 1}"] = yuk(ad)
        if ad == "Kopyalama":
            y.setdefault("Kopyalama", y[f"{ad} {i + 1}"])
    check("doğrudan yolda işlemci daha boş", not cip or y["Doğrudan"] < y["Kopyalama"], y)
    panel("bilgi"); tus("ok"); tus("geri"); time.sleep(7)  # denetimler kendiliğinden gizlensin, orta tuş oynatıcıya kalsın
    # duraklat, sar, sürdür
    a = oturum(tok)
    tus("ok"); time.sleep(2)
    b = oturum(tok)
    check("duraklattı", b and b[2], (a, b))
    cek("yol-duraklatildi")
    tus("sol*3", ara=.3); time.sleep(4)
    goruntu("duraklatılmışken sarınca görüntü çıkıyor", cek("yol-sarildi"))
    tus("ok"); time.sleep(4)
    c = oturum(tok)
    # sarma ana kareye gider: en çok bir ana kare aralığı kadar daha geriye
    check("geri sardı ve sürdü", c and c[2] is False and -40 <= c[1] - b[1] <= -8, (b, c))
    for i in (1, 2):
        ana_ekrana_gidip_don(tok, f"yol-donus-{i}")
        check("dönünce yine doğru yolda", dogru(motor()), motor())

    def cevapsiz():
        return adb("logcat", "-d", "-s", "flutter:V").count("motoru cevap vermiyor")
    check("buraya kadar motor hiç takılmadı", not cevapsiz(), cevapsiz())
    if takilan:
        # çözücü bilerek takılır: ilkinde yeni motorla yine doğrudan, ikincisinde işlemciyle sürmeli
        for i, cikis in ((1, "mediacodec_embed"), (2, "gpu")):
            n = cevapsiz()
            for _ in range(4):
                tus("F9"); time.sleep(16)
                if cevapsiz() > n:
                    break
            else:
                print("takılmadı"); break
            a = oturum(tok); time.sleep(13); b = oturum(tok)
            check(f"{i}. takılma: film sürüyor", a and b and b[2] is False and b[1] > a[1], (a, b))
            goruntu(f"{i}. takılma: görüntü çıkıyor", cek(f"yol-takilma-{i}"))
            check(f"{i}. takılma: {cikis}", motor()[0] == cikis, motor())
    cik(tok)
    cek("yol-cikis", 3)
    # dizi: bölüm değişince görüntü sürüyor mu (devam et sırasında ilk kart film oldu, dizi ikinci)
    tus("yukari*8", ara=.4); tus("asagi*3"); tus("sag"); cek("yol-dizi-karti")
    tus("ok")
    if wait("bölüm başladı", lambda: oturum(tok), 60, must=False):
        goruntu("bölümde görüntü çıkıyor", cek("yol-bolum", 6))
        ilk = oturum(tok)
        print("motor", motor(), ilk)
        tus("asagi"); time.sleep(1.5); tus("sag"); cek("yol-bolum-seridi"); tus("ok"); time.sleep(9)
        check("sonraki bölüme geçti", oturum(tok) and oturum(tok)[0] != ilk[0], (ilk, oturum(tok)))
        goruntu("sonraki bölümde görüntü çıkıyor", cek("yol-bolum-2", 3))
        check("sonraki bölüm doğru yolda", dogru(motor()), motor())
        cik(tok)
    # çipin çözemediği film: kendiliğinden öteki yola geçer
    tus("yukari*8", ara=.4); tus("sag*2"); tus("ok"); time.sleep(2)
    tus("asagi"); tus("ok"); yaz("mavi"); tus("ENTER"); time.sleep(3)
    tus("ok"); cek("yol-10bit-film", 5)
    tus("ok")
    t = time.time()
    if wait("10 bit film başladı", lambda: oturum(tok), 60, must=False):
        print("başlaması", round(time.time() - t, 1), "sn")
        goruntu("10 bit filmde görüntü çıkıyor", cek("yol-10bit", 7))
        print("motor", motor())
        check("10 bit film arkadaki katmanda değil", motor()[0] == "gpu", motor())
        cik(tok)
    cek("yol-son", 2)
    son()


def devam_sirasi():
    """Ana sayfadaki 'izlemeye devam et' kartları, soldan sağa"""
    adb("shell", "uiautomator", "dump", "/sdcard/u.xml")
    x = adb("shell", "cat", "/sdcard/u.xml")
    k = []
    for n in re.findall(r"<node [^>]*>", x):
        ad = re.search(r'(?:text|content-desc)="([^"]+)"', n)
        b = re.search(r'bounds="\[(\d+),(\d+)\]', n)
        if ad and b and int(b.group(2)) > 560:
            for f in ("Gece Treni", "Tuz ve Taş", "Son Vagon", "Kuzey Hattı"):
                if ad.group(1).startswith(f):
                    k.append((int(b.group(1)), f))
    return [f for _, f in sorted(set(k))]


def durma():
    """Android 11'de doğrudan yolda uygulama donuyordu: hangi dosyada donuyor, iş parçacıkları nerede bekliyor"""
    tok = basla()
    print(adb("root").strip()); time.sleep(3)
    for deneme in ("Gece Treni", "Tuz ve Taş", "Son Vagon", "Kuzey Hattı", "Gece Treni"):
        tus("asagi*2"); time.sleep(1)
        s = devam_sirasi()
        print("---", deneme, "| sıra", s, flush=True)
        if deneme not in s:
            cek("durma-yok-" + deneme.split()[0].lower()); continue
        if s.index(deneme):
            tus(f"sag*{s.index(deneme)}")
        tus("ok"); time.sleep(22)
        o = oturum(tok)
        cek("durma-" + deneme.split()[0].lower())
        print("motor", motor(), "oturum", o)
        try:
            yuk(deneme, 5)
        except RuntimeError as e:
            print("  ", e)
        check(f"{deneme}: donmadı", bool(o), o)
        pid = adb("shell", "pidof", PKT).split()
        if pid and not o:
            iz = adb("shell", "debuggerd", "-b", pid[0])
            (OUT / f"iz-{deneme.split()[0].lower()}.txt").write_text(iz)
            for blok in re.split(r"\n(?=\")", iz):
                if re.search(r"libmpv|MediaCodec|libapp|mediakit", blok):
                    print("\n".join(z[:170] for z in blok.splitlines()[:24]), "\n")
        adb("shell", "am", "force-stop", PKT); time.sleep(3)
        adb("shell", "am", "start", "-n", f"{PKT}/com.poyrazsenn.jellyplus.MainActivity"); time.sleep(12)
    son()


def ayar():
    """Altyazı görünümü ve ses kanalları TV'ye özel: telefonunki TV'ye geçmez, TV'ninki telefona. Ötekiler ortak kalır."""
    tok, uid = giris()
    yer = f"/DisplayPreferences/poyraz?client=poyraz&userId={uid}"

    def hesap():
        return {k[2:]: v for k, v in (req("GET", yer, tok).get("CustomPrefs") or {}).items() if k.startswith("p_")}

    def telefon(**k):
        """Telefon bu ayarları değiştirmiş gibi hesaba yazar"""
        d = req("GET", yer, tok)
        d.update(Id=d.get("Id") or "poyraz", Client="poyraz", CustomPrefs={**(d.get("CustomPrefs") or {}), **{"p_" + a: b for a, b in k.items()}})
        req("POST", yer, tok, d)

    def tv():
        """TV'nin kendi kaydı"""
        x = adb("shell", "cat", f"/data/data/{PKT}/shared_prefs/FlutterSharedPreferences.xml")
        v = {a: b for a, b in re.findall(r'<(?:boolean|long|int) name="flutter\.(\w+)" value="([^"]*)"', x)}
        v.update({a: b.replace("VGhpcyBpcyB0aGUgcHJlZml4IGZvciBEb3VibGUu", "") for a, b in re.findall(r'<string name="flutter\.(\w+)">([^<]*)<', x)})
        if v.get("subsize"):
            v["subsize"] = str(round(float(v["subsize"]), 2))
        return {k: v.get(k) for k in ("subsize", "subcolor", "subbg", "sublift", "ach", "auto", "autonext")}

    tel = dict(subsize="1.7", subcolor="0", subbg="2", sublift="3", ach="2")
    telefon(**tel, auto="true", autonext="true")
    tok = basla()  # aynı cihazdan yeni giriş eski anahtarı geçersiz kılar
    print(adb("root").strip()); time.sleep(4)
    v = tv(); print("TV", v)
    check("ortak ayar TV'ye geldi", v["auto"] == "true", v)
    check("telefonun altyazı görünümü ve ses kanalı TV'ye geçmedi", not any(v[k] for k in tel), v)
    tus("yukari*8", ara=.4); tus("sag*5"); tus("ok"); cek("ayar-profil", 3)
    once = hesap()
    tus("asagi*4"); tus("ok"); time.sleep(2)
    tus("asagi"); tus("sag"); tus("ok*2"); tus("asagi"); tus("sag"); tus("ok"); cek("ayar-altyazi")
    tus("geri"); time.sleep(1); tus("asagi*2"); tus("ok"); time.sleep(2)
    tus("asagi*2"); tus("ok"); cek("ayar-ses"); tus("geri"); time.sleep(5)
    benim = dict(subsize="1.2", subcolor="1", ach="1")
    v = tv(); print("TV", v)
    check("TV'de değişti", all(v[k] == b for k, b in benim.items()), v)
    h = hesap(); print("hesap", h)
    check("TV'deki değişiklik hesaba yazılmadı", h == once, (once, h))
    tus("asagi*2"); tus("ok"); cek("ayar-sonraki-bolum"); time.sleep(4)
    h = hesap(); print("hesap", h)
    check("ortak ayar hesaba yazıldı", h.get("autonext") == "false", h)
    check("telefonunkiler yerinde", all(h.get(k) == b for k, b in tel.items()), h)
    telefon(subsize="0.8", subbg="1")
    adb("shell", "am", "force-stop", PKT); time.sleep(2)
    adb("shell", "am", "start", "-n", f"{PKT}/com.poyrazsenn.jellyplus.MainActivity"); time.sleep(20)
    v = tv(); print("TV", v)
    check("yeniden açılınca TV'ninkiler yerinde", all(v[k] == b for k, b in benim.items()) and not v["subbg"], v)
    tus("yukari*8", ara=.4); tus("sag*5"); tus("ok"); cek("ayar-yeniden-profil", 3)
    tus("asagi*4"); tus("ok"); cek("ayar-yeniden-altyazi", 2)
    son()


def donus():
    """Kısa deneme: yalnızca oynatırken ana ekrana gidip dönme (iki kez)"""
    tok = basla()
    tus("asagi*2"); cek("devam-karti")
    tus("ok")
    wait("oynatma başladı", lambda: oturum(tok), 60, must=False)
    goruntu("görüntü çıkıyor", cek("oynatici", 6))
    for i in (1, 2):
        ana_ekrana_gidip_don(tok, f"donus-{i}")
    cik(tok)
    cek("oynaticidan-cikis", 2)
    # sayfadayken gidip dönme: odak yerinde mi
    tus("HOME"); time.sleep(6)
    adb("shell", "am", "start", "-n", f"{PKT}/com.poyrazsenn.jellyplus.MainActivity")
    wait("uygulama öne geldi", lambda: PKT in odaktaki(), 30, must=False); time.sleep(2)
    cek("sayfaya-donus"); tus("sag"); cek("sayfaya-donus-sag"); tus("ok"); cek("sayfaya-donus-ok", 3)
    son()


def gez():
    tok = basla()
    tus("sag"); cek("ana-sag")
    tus("sag*2"); cek("ana-sonraki-film", 1.5)
    tus("asagi"); cek("ana-asagi-1")
    tus("asagi"); cek("ana-asagi-2")
    tus("sag*3"); cek("ana-sag-3")
    tus("asagi"); cek("ana-asagi-3")
    tus("asagi*3"); cek("ana-asagi-6")
    tus("yukari*8"); cek("ana-en-ust")
    tus("sag"); tus("ok"); cek("kesfet", 3)
    tus("sag"); tus("ok"); cek("ara", 3)
    tus("asagi"); cek("ara-kutu")
    tus("ok"); yaz("kuzey"); cek("ara-yazildi", 3)
    tus("ENTER"); cek("ara-sonuc", 2)
    tus("ok"); cek("dizi", 5)
    tus("asagi"); cek("dizi-asagi-1")
    tus("asagi"); cek("dizi-asagi-2")
    tus("asagi"); cek("dizi-asagi-3")
    tus("asagi*2"); cek("dizi-bolumler")
    tus("yukari*7"); cek("dizi-en-ust")
    tus("asagi"); cek("dizi-oynat-odak")
    tus("ok")
    o = wait("oynatma başladı", lambda: oturum(tok), 60, must=False)
    print("oturum", o)
    goruntu("görüntü çıkıyor", cek("oynatici", 6))
    if o:
        a = oturum(tok)
        tus("ok"); time.sleep(2)
        b = oturum(tok)
        check("orta tuş duraklattı", b and b[2], (a, b))
        cek("oynatici-duraklatildi")
        tus("sag*3", ara=.3); cek("oynatici-sariyor", .1); time.sleep(2)
        tus("ok"); time.sleep(3)
        c = oturum(tok)
        check("orta tuş sürdürdü", c and c[2] is False, c)
        check("sağ üç kez: 30 sn ileri", c and 22 <= c[1] - b[1] <= 48, (b, c))
        tus("yukari"); cek("oynatici-yukari")
        tus("ok"); cek("oynatici-ses-altyazi")
        tus("asagi*2"); cek("oynatici-ses-asagi")
        tus("sag"); cek("oynatici-altyazi")
        tus("yukari*3"); tus("asagi"); tus("ok"); cek("oynatici-altyazi-secildi", 1.5)
        cek("oynatici-altyazili", 8)
        tus("asagi"); cek("oynatici-bolumler", 2)
        tus("sag"); cek("oynatici-bolumler-sag")
        tus("geri"); cek("oynatici-geri-2")
        tus("geri"); time.sleep(1)
        for _ in range(4):
            if not oturum(tok):
                break
            tus("geri"); time.sleep(3)
        check("geri tuşu oynatıcıdan çıkardı", not oturum(tok), oturum(tok))
    cek("oynaticidan-cikis", 3)
    tus("geri"); cek("diziden-geri", 2)
    tus("geri"); cek("sekmeler")
    tus("sag*3"); tus("ok"); cek("profil", 3)
    tus("asagi"); cek("profil-asagi")
    tus("asagi*3"); cek("profil-asagi-4")
    tus("ok"); cek("altyazi-gorunumu", 2)
    tus("asagi"); tus("sag"); tus("ok*2"); cek("altyazi-boyutu")
    tus("asagi"); tus("sag"); tus("ok"); cek("altyazi-rengi")
    tus("geri"); tus("asagi*7", ara=.5); cek("profil-birlikte")
    tus("ok"); cek("birlikte-izle", 3)
    tus("asagi"); tus("ok"); cek("misafir", 3)
    tus("geri"); tus("geri"); tus("asagi"); cek("profil-alt")
    tus("geri"); tus("geri"); cek("ana-sayfaya-donus", 2)
    tus("sag*4"); tus("ok"); cek("bildirimler", 3)
    y = " | ".join(yazilar())
    check("bildirimlerde yalnızca son 15 gün", all(a in y for a in ("Son Vagon", "Gece Treni", "Kuzey Hattı"))
          and not any(a in y for a in ("Tuz ve Taş", "Mavi Saat", "Eski Fener", "Sessiz Liman", "Kar Yolu")), y)
    tus("asagi"); cek("bildirimler-asagi")
    tus("geri"); time.sleep(1); tus("sol*5", ara=.4); cek("bildirimlerden-donus")
    # kütüphane, basılı tutma, filtre, film sayfası
    tus("asagi"); tus("asagi"); tus("sag"); tus("ok"); cek("kutuphane", 4)
    tus("sag"); cek("kutuphane-sag")
    adb("shell", "input", "keyevent", "--longpress", "KEYCODE_DPAD_CENTER"); cek("basili-tut", 2)
    tus("geri"); tus("yukari"); cek("kutuphane-yukari")
    tus("ok"); cek("sirala", 2)
    tus("asagi"); cek("sirala-asagi")
    tus("geri"); tus("yukari"); tus("sag*3"); cek("kutuphane-sag-ust")
    tus("ok"); cek("filtreler", 3)
    tus("geri"); time.sleep(1); tus("asagi*2"); tus("sol*5"); tus("ok"); cek("film", 4)
    tus("sag"); cek("film-sag")
    tus("sol"); tus("ok")
    if wait("4K film başladı", lambda: oturum(tok), 60, must=False):
        goruntu("4K görüntü çıkıyor", cek("film-4k", 10))
        ana_ekrana_gidip_don(tok, "film-4k-donus")
        cik(tok)
    cek("filme-donus", 2)
    tus("geri"); tus("geri"); tus("geri"); tus("geri"); time.sleep(2)
    cek("cikis", 2)
    check("ana sayfada geri: uygulamadan çıktı", PKT not in adb("shell", "dumpsys", "activity", "activities").split("topResumedActivity=")[-1].splitlines()[0])
    son()


def son():
    print("en üstteki uygulama:", adb("shell", "dumpsys", "activity", "activities").split("topResumedActivity=")[-1].splitlines()[0][:120])
    log = adb("logcat", "-d", "-s", "flutter:V", "AndroidRuntime:E", "DEBUG:E", "PoyrazTV:V")
    (OUT / "logcat.txt").write_text(log)
    cizim = [x for x in adb("logcat", "-d").splitlines() if re.search(r"egl|gles|angle|gfxstream|rcCreateContext|HostConnection", x, re.I) and " mpv " not in x]
    (OUT / "cizim.txt").write_text("\n".join(cizim))
    print("--- çizim katmanı")
    print("\n".join(x[:220] for x in cizim[-40:]))
    print("--- oynatıcıdaki son tuşlar")
    print("\n".join([x[6:18] + " " + x[33:240] for x in log.splitlines() if "tuş " in x or "PoyrazTV" in x][-60:]))
    # "Reported frame time": simülatörün saati birkaç ms geri kayınca Flutter'ın yazdığı uyarı
    satir = [x for x in log.splitlines() if " mpv " not in x and "tuş " not in x and "PoyrazTV" not in x and "Reported frame time" not in x]
    print("--- uygulama günlüğü (mpv dışı, ilk 60 satır)")
    print("\n".join(satir[:60]))
    hata = [x.split("flutter : ")[-1] for x in satir if "flutter :" in x and re.search(r"exception|is not a subtype|Null check|overflowed|was not laid out|Error:", x, re.I)]
    check("uygulama günlüğünde hata yok", not hata, hata[:8])
    print("--- oynatıcı motoru")
    print("\n".join([x.split("flutter : ")[-1] for x in log.splitlines() if " mpv " in x and any(k in x for k in ("vo", "gpu", "egl", "error", "fatal", "warn", "decoder", "hwdec"))][:120]))
    # telefon sisteminde Gmail gibi başka uygulamalar da çökebiliyor: yalnızca bizimki sayılır
    coken = re.findall(r"Process: (\S+?),? PID|>>> (\S+) <<<", log)
    check("uygulama çökmedi", not any(PKT in "".join(c) for c in coken), coken)
    print("\n" + ("TAMAM" if not fails else f"{len(fails)} HATA: {fails}"))
    sys.exit(1 if fails else 0)


try:
    {"sunucu": sunucu, "gez": gez, "donus": donus, "yol": yol, "durma": durma, "ayar": ayar}[sys.argv[1]]()
except Exception:
    if sys.argv[1] != "sunucu":  # uygulama kapandıysa sebebi günlüktedir
        import traceback
        traceback.print_exc()
        tam = adb("logcat", "-d")
        (OUT / "logcat.txt").write_text(tam)
        olay = [x for x in (tam + adb("logcat", "-d", "-b", "events") + adb("logcat", "-d", "-b", "crash")).splitlines()
                if re.search(r"lowmemorykiller|ANR in|am_anr|am_kill|am_proc_died|am_crash|am_low_memory|Killing|has died|Fatal signal|backtrace|  #\d\d ", x)
                and (PKT in x or re.search(r"lowmem|Fatal|backtrace|#\d\d ", x))]
        (OUT / "cokme.txt").write_text("\n".join(olay))
        print("--- neden kapandı\n" + "\n".join(x[:260] for x in olay[-60:]))
    raise
