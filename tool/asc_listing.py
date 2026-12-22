"""App Store sayfası (çok dilli), appstore/listing.json'dan.
  python3 tool/asc_listing.py promo    yayındaki ve yayını bekleyen sürümün yalnızca tanıtım metni
  python3 tool/asc_listing.py taslak   düzenlenebilir sürümün metinleri ve (varsa build/magaza'daki) görselleri
Uygulama adını yalnızca listing.json'da o dil için "name" varsa değiştirir; fiyata ve bölgelere dokunmaz, sürüm oluşturmaz, incelemeye göndermez."""
import hashlib, json, os, sys, time, urllib.error, urllib.parse, urllib.request
import jwt

API = "https://api.appstoreconnect.apple.com"
M = json.load(open("appstore/listing.json", encoding="utf-8"))
MODE = sys.argv[1]
URLS = {"supportUrl": "https://github.com/poyrazsenn/poyrazplayer/issues", "marketingUrl": "https://github.com/poyrazsenn/poyrazplayer"}
PRIVACY = "https://github.com/poyrazsenn/poyrazplayer/blob/main/docs/gizlilik.md"


def call(method, path, body=None):
    t = int(time.time())
    tok = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": t, "exp": t + 900, "aud": "appstoreconnect-v1"},
                     os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
    req = urllib.request.Request(API + path, method=method, data=None if body is None else json.dumps(body).encode(),
                                 headers={"Authorization": f"Bearer {tok}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        sys.exit(f"HATA {method} {path} → {e.code}\n{e.read().decode(errors='replace')}")


def upsert(kind, found, attrs, parent, pid, locale):
    """Dil kaydı varsa güncelle, yoksa oluştur"""
    if found:
        return call("PATCH", f"/v1/{kind}/{found['id']}", {"data": {"type": kind, "id": found["id"], "attributes": attrs}})["data"]
    return call("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": {"locale": locale, **attrs},
                "relationships": {parent: {"data": {"type": parent + "s", "id": pid}}}}})["data"]


app = call("GET", f"/v1/apps?filter[bundleId]={urllib.parse.quote(os.environ['BUNDLE_ID'])}")["data"][0]
vers = call("GET", f"/v1/apps/{app['id']}/appStoreVersions?filter[platform]=IOS&limit=20")["data"]
vers.sort(key=lambda v: v["attributes"]["createdDate"], reverse=True)
state = lambda v: v["attributes"].get("appStoreState")
by_loc = lambda path: {l["attributes"]["locale"]: l for l in call("GET", path)["data"]}

if MODE == "promo":
    live = next((v for v in vers if state(v) == "READY_FOR_SALE"), None)
    wait = [v for v in vers if state(v) == "PENDING_DEVELOPER_RELEASE"]
    for v in ([live] if live else []) + wait:
        locs = by_loc(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations")
        for lang, text in M["promo"].items():
            assert len(text) <= 170, lang
            if lang not in locs:
                print(v["attributes"]["versionString"], lang, "dili yok, atlandı")
                continue
            print(v["attributes"]["versionString"], state(v), lang, "\n  eski:", locs[lang]["attributes"].get("promotionalText"))
            call("PATCH", f"/v1/appStoreVersionLocalizations/{locs[lang]['id']}", {"data": {
                "type": "appStoreVersionLocalizations", "id": locs[lang]["id"], "attributes": {"promotionalText": text}}})
            now = by_loc(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations")[lang]["attributes"]["promotionalText"]
            print("  yeni:", now)
            assert now == text
    print("TAMAM")
    sys.exit()

assert MODE == "taslak", "promo ya da taslak"
for lang, t in M["locales"].items():
    for k, n in (("name", 30), ("subtitle", 30), ("keywords", 100), ("promotionalText", 170), ("description", 4000)):
        assert len(t.get(k, "")) <= n, f"{lang} {k}: {len(t[k])} > {n}"
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
ver = next((v for v in vers if state(v) in EDITABLE and v["attributes"]["versionString"] == M["version"]), None)
if not ver:
    sys.exit(f"Düzenlenebilir {M['version']} sürümü yok: önce App Store Connect'te oluşturulmalı")
info = next(i for i in call("GET", f"/v1/apps/{app['id']}/appInfos")["data"] if i["attributes"].get("appStoreState") in EDITABLE)
vl, il = by_loc(f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations"), by_loc(f"/v1/appInfos/{info['id']}/appInfoLocalizations")
name = app["attributes"]["name"]
for lang, t in M["locales"].items():
    a = {"subtitle": t["subtitle"], "privacyPolicyUrl": PRIVACY}
    if "name" in t or lang not in il:
        a["name"] = t.get("name", name)
    upsert("appInfoLocalizations", il.get(lang), a, "appInfo", info["id"], lang)
    loc = upsert("appStoreVersionLocalizations", vl.get(lang), {k: t[k] for k in ("description", "keywords", "promotionalText")} | URLS,
                 "appStoreVersion", ver["id"], lang)
    print(lang, "metinler tamam")
    folder = f"build/magaza/{lang.split('-')[0]}"
    if not os.path.isdir(folder):
        continue
    sets = {s["attributes"]["screenshotDisplayType"]: s for s in call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]}
    for dev, kind in (("iphone", "APP_IPHONE_67"), ("ipad", "APP_IPAD_PRO_3GEN_129")):
        files = sorted(f for f in os.listdir(folder) if f.startswith(dev + "_"))
        s = sets.get(kind) or call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": kind},
              "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]
        for old in call("GET", f"/v1/appScreenshotSets/{s['id']}/appScreenshots")["data"]:
            call("DELETE", f"/v1/appScreenshots/{old['id']}")
        for f in files:
            data = open(os.path.join(folder, f), "rb").read()
            sc = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": f, "fileSize": len(data)},
                  "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": s["id"]}}}}})["data"]
            for op in sc["attributes"]["uploadOperations"]:
                urllib.request.urlopen(urllib.request.Request(op["url"], method=op["method"], data=data[op["offset"]:op["offset"] + op["length"]],
                                       headers={h["name"]: h["value"] for h in op["requestHeaders"]})).read()
            call("PATCH", f"/v1/appScreenshots/{sc['id']}", {"data": {"type": "appScreenshots", "id": sc["id"],
                 "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
        print("  ", kind, len(files), "görsel")
print("TAMAM (incelemeye gönderilmedi)")
