"""Poyraz Push — Jellyfin'e yeni film/bölüm eklenince Poyraz Player'a kilit ekranı bildirimi yollar.

Her dakika Jellyfin'e bakar. Uygulama, bildirim açık her cihazın jetonunu kullanıcının
DisplayPreferences'ına (client=poyraz, CustomPrefs t_<cihaz>) yazar; servis oradan okur ve
Apple'ın APNs sunucusuna gönderir. Kullanıcı sadece erişebildiği kütüphanelerin bildirimini alır.

Ortam değişkenleri:
  JF_URL           Jellyfin adresi (aynı docker ağında: http://jellyfin:8096)
  JF_KEY           Jellyfin API anahtarı (Pano → API Anahtarları)
  APNS_KEY_FILE    Apple'dan indirilen AuthKey_XXXX.p8 dosyasının yolu (varsayılan /keys/apns.p8)
  APNS_KEY_ID      Anahtar kimliği (10 karakter)
  APNS_TEAM_ID     Takım kimliği (varsayılan 5953XLAHD3)
  APNS_TOPIC       Paket kimliği (varsayılan com.poyrazsenn.poyrazplayer)
  APNS_SANDBOX     1 → geliştirme sunucusu (Xcode'dan kurulan sürüm). TestFlight/App Store için boş bırak.
  INTERVAL         Kaç saniyede bir bakılsın (varsayılan 60)
  STATE_FILE       Durum dosyası (varsayılan /state/state.json)
  TEST_USER        Doluysa açılışta bu kullanıcıya bir deneme bildirimi yollar
"""
import json
import logging
import os
import sys
import time
from datetime import datetime, timedelta, timezone

import httpx
import jwt

log = logging.getLogger("poyraz-push")
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s", stream=sys.stdout)
logging.getLogger("httpx").setLevel(logging.WARNING)  # her dakikaki istekleri yazmasın

JF_URL = os.environ.get("JF_URL", "http://jellyfin:8096").rstrip("/")
JF_KEY = os.environ.get("JF_KEY", "")
KEY_FILE = os.environ.get("APNS_KEY_FILE", "/keys/apns.p8")
KEY_ID = os.environ.get("APNS_KEY_ID", "")
TEAM_ID = os.environ.get("APNS_TEAM_ID", "5953XLAHD3")
TOPIC = os.environ.get("APNS_TOPIC", "com.poyrazsenn.poyrazplayer")
APNS = "https://api.sandbox.push.apple.com" if os.environ.get("APNS_SANDBOX") == "1" else "https://api.push.apple.com"
INTERVAL = int(os.environ.get("INTERVAL", "60"))
STATE_FILE = os.environ.get("STATE_FILE", "/state/state.json")
DP = "/DisplayPreferences/poyraz?client=poyraz&userId={uid}"

jf = httpx.Client(base_url=JF_URL, timeout=30, headers={
    "Authorization": f'MediaBrowser Client="Poyraz Push", Device="Server", DeviceId="poyraz-push", Version="1.0", Token="{JF_KEY}"',
})
apns = httpx.Client(http2=True, timeout=20)
_jwt = ("", 0.0)


def apns_token() -> str:
    global _jwt
    tok, at = _jwt
    if not tok or time.time() - at > 45 * 60:  # Apple: 20–60 dk arasında yenile
        with open(KEY_FILE) as f:
            key = f.read()
        tok = jwt.encode({"iss": TEAM_ID, "iat": int(time.time())}, key, algorithm="ES256", headers={"kid": KEY_ID})
        _jwt = (tok, time.time())
    return tok


# ---------------- durum ----------------
def load_state() -> dict:
    try:
        with open(STATE_FILE) as f:
            return json.load(f)
    except Exception:
        return {}


def save_state(s: dict) -> None:
    os.makedirs(os.path.dirname(STATE_FILE), exist_ok=True)
    tmp = STATE_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(s, f)
    os.replace(tmp, STATE_FILE)


# ---------------- Jellyfin ----------------
def jget(path: str, **params):
    r = jf.get(path, params=params or None)
    r.raise_for_status()
    return r.json()


def prefs(uid: str) -> dict:
    try:
        d = jget(DP.format(uid=uid))
        return d if isinstance(d, dict) else {}
    except httpx.HTTPError:
        return {}


def tokens(cp: dict) -> dict:
    """t_<cihaz> = '<jeton>|<gün>|<dil>' → {anahtar: (jeton, dil)}"""
    out = {}
    for k, v in cp.items():
        if k.startswith("t_") and isinstance(v, str) and v:
            p = v.split("|")
            out[k] = (p[0], p[2] if len(p) > 2 and p[2] in TX else "tr")
    return out


# bildirim metinleri (uygulamanın diline göre)
TX = {
    "tr": {"movie": "Yeni film eklendi. İzlemek için dokun.", "movies": "{n} yeni film eklendi", "more": "{names} ve daha fazlası",
           "ep": "Yeni bölüm: {code} · {name}", "ep0": "Yeni bölüm: {name}", "season": "{s}. sezondan {n} yeni bölüm eklendi",
           "eps": "{n} yeni bölüm eklendi", "code": "S{s}:B{e}", "show": "Dizi", "newmovie": "Yeni film",
           "test": "Poyraz Push çalışıyor", "testb": "Yeni film ve bölümler artık kilit ekranına gelecek."},
    "en": {"movie": "New movie added. Tap to watch.", "movies": "{n} new movies added", "more": "{names} and more",
           "ep": "New episode: {code} · {name}", "ep0": "New episode: {name}", "season": "{n} new episodes from season {s}",
           "eps": "{n} new episodes added", "code": "S{s}:E{e}", "show": "Show", "newmovie": "New movie",
           "test": "Poyraz Push is working", "testb": "New movies and episodes will now appear on your lock screen."},
    "de": {"movie": "Neuer Film hinzugefügt. Zum Ansehen tippen.", "movies": "{n} neue Filme hinzugefügt", "more": "{names} und mehr",
           "ep": "Neue Folge: {code} · {name}", "ep0": "Neue Folge: {name}", "season": "{n} neue Folgen aus Staffel {s}",
           "eps": "{n} neue Folgen hinzugefügt", "code": "S{s}:F{e}", "show": "Serie", "newmovie": "Neuer Film",
           "test": "Poyraz Push funktioniert", "testb": "Neue Filme und Folgen erscheinen jetzt im Sperrbildschirm."},
}


def drop_token(uid: str, key: str) -> None:
    d = prefs(uid)
    cp = dict(d.get("CustomPrefs") or {})
    if key not in cp:
        return
    cp.pop(key)
    d["CustomPrefs"] = cp
    d.setdefault("Id", "poyraz")
    d.setdefault("Client", "poyraz")
    try:
        jf.post(DP.format(uid=uid), json=d).raise_for_status()
        log.info("geçersiz jeton silindi: %s", key)
    except httpx.HTTPError as e:
        log.warning("jeton silinemedi: %s", e)


def followed(uid: str, sid: str, cache: dict) -> bool:
    """Favoride ya da en az bir bölümü izlenmiş dizi = takip ediliyor."""
    if sid in cache:
        return cache[sid]
    ok = False
    try:
        s = jget(f"/Users/{uid}/Items/{sid}")
        ud = s.get("UserData") or {}
        ok = bool(ud.get("IsFavorite") or ud.get("Played") or (ud.get("PlayedPercentage") or 0) > 0)
        if not ok:
            r = jget(f"/Users/{uid}/Items", ParentId=sid, Recursive="true", IncludeItemTypes="Episode",
                     IsPlayed="true", Limit=1, EnableTotalRecordCount="true")
            ok = (r.get("TotalRecordCount") or 0) > 0
    except httpx.HTTPError:
        ok = False
    cache[sid] = ok
    return ok


def ep_code(e: dict, x: dict) -> str:
    s, n = e.get("ParentIndexNumber"), e.get("IndexNumber")
    if s is None or n is None:
        return ""
    return x["code"].format(s=s, e=n)


def build(uid: str, items: list, cp: dict, lang: str = "tr", cache: dict | None = None) -> list:
    """Yeni öğelerden bildirim listesi: [(başlık, metin, veri, grup)]"""
    x = TX.get(lang, TX["tr"])
    want_mov = cp.get("p_pmov", "true") != "false"
    want_ep = cp.get("p_pep", "true") != "false"
    out = []
    movies = [i for i in items if i.get("Type") == "Movie"]
    eps = [i for i in items if i.get("Type") == "Episode" and i.get("SeriesId")]

    if want_mov and movies:
        if len(movies) <= 3:
            for m in movies:
                y = f" ({m['ProductionYear']})" if m.get("ProductionYear") else ""
                out.append((f"{m.get('Name', x['newmovie'])}{y}", x["movie"],
                            {"item": m["Id"], "type": "Movie"}, "movies"))
        else:
            names = ", ".join(m.get("Name", "") for m in movies[:3])
            out.append((x["movies"].format(n=len(movies)), x["more"].format(names=names), {}, "movies"))

    if want_ep and eps:
        cache = {} if cache is None else cache
        by: dict = {}
        for e in eps:
            by.setdefault(e["SeriesId"], []).append(e)
        for sid, group in by.items():
            if not followed(uid, sid, cache):
                continue
            group.sort(key=lambda e: (e.get("ParentIndexNumber") or 0, e.get("IndexNumber") or 0))
            name = group[0].get("SeriesName") or x["show"]
            season = group[0].get("ParentIndexNumber")
            data = {"item": sid, "type": "Series"}
            if season is not None:
                data["season"] = season
            if len(group) == 1:
                e = group[0]
                code = ep_code(e, x)
                body = x["ep"].format(code=code, name=e.get("Name", "")) if code else x["ep0"].format(name=e.get("Name", ""))
            else:
                seasons = sorted({e.get("ParentIndexNumber") for e in group if e.get("ParentIndexNumber") is not None})
                if len(seasons) == 1:
                    body = x["season"].format(s=seasons[0], n=len(group))
                else:
                    body = x["eps"].format(n=len(group))
            out.append((name, body, data, sid))
    return out


# ---------------- APNs ----------------
def send(token: str, title: str, body: str, data: dict, thread: str) -> str:
    """'' başarılı, 'gone' jeton geçersiz, diğer → hata metni"""
    payload = {"aps": {"alert": {"title": title, "body": body}, "sound": "default", "thread-id": thread}}
    payload.update(data)
    try:
        r = apns.post(f"{APNS}/3/device/{token}", json=payload, headers={
            "authorization": f"bearer {apns_token()}",
            "apns-topic": TOPIC,
            "apns-push-type": "alert",
            "apns-priority": "10",
        })
    except httpx.HTTPError as e:
        return str(e)
    if r.status_code == 200:
        return ""
    reason = ""
    try:
        reason = r.json().get("reason", "")
    except Exception:
        pass
    if r.status_code == 410 or reason in ("BadDeviceToken", "Unregistered", "DeviceTokenNotForTopic"):
        return "gone"
    return f"{r.status_code} {reason}"


# ---------------- döngü ----------------
def tick(state: dict) -> None:
    now = datetime.now(timezone.utc)
    since = state.get("since")
    if not since:
        # ilk çalışma: geçmişi bildirme, şu andan başla
        state["since"] = now.isoformat()
        log.info("ilk çalışma; bundan sonra eklenenler bildirilecek")
        return
    # Jellyfin taraması bir dakikaya yayılabilir: 10 dk geriye bak, gönderilenleri hatırla
    start = min(datetime.fromisoformat(since), now - timedelta(minutes=10))
    sent = state.setdefault("sent", {})
    users = jget("/Users")
    for u in users:
        if (u.get("Policy") or {}).get("IsDisabled"):
            continue
        uid = u["Id"]
        cp = prefs(uid).get("CustomPrefs") or {}
        toks = tokens(cp)
        if not toks:
            continue
        r = jget(f"/Users/{uid}/Items", Recursive="true", IncludeItemTypes="Movie,Episode",
                 MinDateCreated=start.strftime("%Y-%m-%dT%H:%M:%S.000Z"), SortBy="DateCreated", SortOrder="Ascending",
                 Fields="DateCreated,ProductionYear", EnableUserData="false", EnableImages="false", Limit=300)
        done = set(sent.get(uid, []))
        fresh = [i for i in r.get("Items", []) if i["Id"] not in done and not i.get("IsVirtualItem")]
        if not fresh:
            continue
        cache: dict = {}
        for lang in sorted({lg for _, lg in toks.values()}):
            for title, body, data, thread in build(uid, fresh, cp, lang, cache):
                sent_to = 0
                for key, (tok, lg) in list(toks.items()):
                    if lg != lang:
                        continue
                    res = send(tok, title, body, data, thread)
                    if res == "gone":
                        drop_token(uid, key)
                        toks.pop(key, None)
                    elif res:
                        log.warning("%s → %s: %s", u.get("Name"), key, res)
                    else:
                        sent_to += 1
                log.info("%s [%s]: %s — %s (%d cihaz)", u.get("Name"), lang, title, body, sent_to)
        sent[uid] = (list(done) + [i["Id"] for i in fresh])[-2000:]
    state["since"] = now.isoformat()


def test(name: str) -> None:
    for u in jget("/Users"):
        if u.get("Name", "").lower() != name.lower():
            continue
        toks = tokens(prefs(u["Id"]).get("CustomPrefs") or {})
        if not toks:
            log.warning("deneme: %s için kayıtlı cihaz yok (uygulamada bildirim izni verildi mi?)", name)
            return
        for key, (tok, lang) in toks.items():
            x = TX.get(lang, TX["tr"])
            res = send(tok, x["test"], x["testb"], {}, "test")
            log.info("deneme → %s: %s", key, res or "gönderildi")
        return
    log.warning("deneme: %s adında kullanıcı yok", name)


def main() -> None:
    missing = [k for k, v in {"JF_KEY": JF_KEY, "APNS_KEY_ID": KEY_ID}.items() if not v]
    if os.path.isdir(KEY_FILE):
        log.error("%s bir klasör, dosya değil: sunucudaki apns.p8 klasörünü silip Apple'dan indirdiğin .p8 dosyasını o adla koy", KEY_FILE)
        sys.exit(1)
    if missing or not os.path.isfile(KEY_FILE):
        log.error("eksik ayar: %s%s", ", ".join(missing), "" if os.path.isfile(KEY_FILE) else f" ve {KEY_FILE} dosyası")
        sys.exit(1)
    try:
        log.info("Jellyfin: %s (%d kullanıcı) · APNs: %s", JF_URL, len(jget("/Users")), APNS)
    except Exception as e:
        log.error("Jellyfin'e bağlanılamadı (%s): %s", JF_URL, e)
        sys.exit(1)
    if os.environ.get("TEST_USER"):
        test(os.environ["TEST_USER"])
    state = load_state()
    while True:
        try:
            tick(state)
            save_state(state)
        except Exception as e:
            log.warning("hata: %s", e)
        time.sleep(INTERVAL)


if __name__ == "__main__":
    main()
