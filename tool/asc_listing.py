"""App Store sayfası (çok dilli), appstore/listing.json'dan.
  python3 tool/asc_listing.py promo    yayındaki ve yayını bekleyen sürümün yalnızca tanıtım metni
  python3 tool/asc_listing.py taslak   sürüm yoksa açar; metinleri, inceleme notunu ve (varsa build/magaza'daki) görselleri koyar
Uygulama adını yalnızca listing.json'da o dil için "name" varsa değiştirir; fiyata ve bölgelere dokunmaz, incelemeye göndermez.
Depo herkese açık, kayıtlar da öyle: deneme hesabı ve iletişim bilgileri hiçbir zaman yazdırılmaz."""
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
        text = e.read().decode(errors="replace")
        if "appStoreReviewDetail" in path:  # yanıtta iletişim ya da deneme hesabı geçebilir
            text = " ".join(x.get("code", "") for x in json.loads(text or "{}").get("errors", []))
        sys.exit(f"HATA {method} {path} → {e.code}\n{text}")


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
    for k, n in (("name", 30), ("subtitle", 30), ("keywords", 100), ("promotionalText", 170), ("description", 4000), ("whatsNew", 4000)):
        assert len(t.get(k, "")) <= n, f"{lang} {k}: {len(t[k])} > {n}"
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
# appstore/TASLAK'ta "geri çek" yazıyorsa bekleyen gönderim önce geri alınır (yalnızca inceleme başlamadıysa)
if "geri çek" in open("appstore/TASLAK", encoding="utf-8").read():
    for r in call("GET", f"/v1/reviewSubmissions?filter[app]={app['id']}&filter[platform]=IOS&filter[state]=WAITING_FOR_REVIEW")["data"]:
        call("PATCH", f"/v1/reviewSubmissions/{r['id']}", {"data": {"type": "reviewSubmissions", "id": r["id"], "attributes": {"canceled": True}}})
        print("gönderim geri çekildi:", r["attributes"].get("submittedDate"))
    for _ in range(30):
        vers = call("GET", f"/v1/apps/{app['id']}/appStoreVersions?filter[platform]=IOS&limit=20")["data"]
        if not any(state(v) in ("WAITING_FOR_REVIEW", "IN_REVIEW") for v in vers):
            break
        time.sleep(10)
    vers.sort(key=lambda v: v["attributes"]["createdDate"], reverse=True)
    print("durum:", [(v["attributes"]["versionString"], state(v)) for v in vers[:2]])
ver = next((v for v in vers if v["attributes"]["versionString"] == M["version"]), None)
# henüz yayımlanmamış sürüm yeni numarayla sürer (4.0.0 → 4.0.1)
if not ver and M.get("renames"):
    ver = next((v for v in vers if v["attributes"]["versionString"] == M["renames"] and state(v) in EDITABLE), None)
    if ver:
        ver = call("PATCH", f"/v1/appStoreVersions/{ver['id']}", {"data": {"type": "appStoreVersions", "id": ver["id"], "attributes": {"versionString": M["version"]}}})["data"]
        print("sürüm adı:", M["renames"], "→", M["version"])
other = [v["attributes"]["versionString"] for v in vers if state(v) in EDITABLE and (not ver or v["id"] != ver["id"])]
if other or (ver and state(ver) not in EDITABLE):
    sys.exit(f"Dur: açık başka sürüm {other} ya da {M['version']} düzenlenemez durumda ({ver and state(ver)})")
attrs = {"copyright": M["copyright"], "releaseType": "MANUAL"}  # onaydan sonra kendiliğinden yayınlanmasın
if ver:
    call("PATCH", f"/v1/appStoreVersions/{ver['id']}", {"data": {"type": "appStoreVersions", "id": ver["id"], "attributes": attrs}})
    print("sürüm zaten açık:", M["version"], state(ver))
else:
    ver = call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": M["version"], **attrs},
               "relationships": {"app": {"data": {"type": "apps", "id": app["id"]}}}}})["data"]
    print("sürüm açıldı:", M["version"], state(ver))
    time.sleep(5)
info = next(i for i in call("GET", f"/v1/apps/{app['id']}/appInfos")["data"] if i["attributes"].get("appStoreState") in EDITABLE)
name = app["attributes"]["name"]
for lang, t in M["locales"].items():
    # bir dil birinde açılınca Apple ötekinde de açabiliyor: her adımda yeniden oku
    il = by_loc(f"/v1/appInfos/{info['id']}/appInfoLocalizations")
    a = {"subtitle": t["subtitle"], "privacyPolicyUrl": PRIVACY + (f"#{t['privacyAnchor']}" if "privacyAnchor" in t else "")}
    if "name" in t or lang not in il:
        a["name"] = t.get("name", name)
    upsert("appInfoLocalizations", il.get(lang), a, "appInfo", info["id"], lang)
    vl = by_loc(f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")
    loc = upsert("appStoreVersionLocalizations", vl.get(lang), {k: t[k] for k in ("description", "keywords", "promotionalText", "whatsNew")} | URLS,
                 "appStoreVersion", ver["id"], lang)
    print(lang, "metinler tamam")
    folder = f"build/magaza/{lang.split('-')[0]}"
    if not os.path.isdir(folder):
        continue
    sets = {s["attributes"]["screenshotDisplayType"]: s for s in call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]}
    for kind in set(sets) - {"APP_IPHONE_67", "APP_IPAD_PRO_3GEN_129"}:  # önceki sürümden gelen eski görseller
        call("DELETE", f"/v1/appScreenshotSets/{sets[kind]['id']}")
        print("  ", kind, "eski görseller kaldırıldı")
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
# inceleme bilgisi: yalnızca not değişir; iletişim ve deneme hesabı önceki sürümden gelir, burada yazdırılmaz
rd = (call("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreReviewDetail") or {}).get("data")
if rd:
    rd = call("PATCH", f"/v1/appStoreReviewDetails/{rd['id']}", {"data": {"type": "appStoreReviewDetails", "id": rd["id"], "attributes": {"notes": M["reviewNotes"]}}})["data"]
else:
    rd = call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": {"notes": M["reviewNotes"], "demoAccountRequired": True},
              "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver["id"]}}}}})["data"]
a = rd["attributes"]
print("inceleme: not", len(a.get("notes") or ""), "| deneme hesabı", bool(a.get("demoAccountName") and a.get("demoAccountPassword")),
      "| iletişim", all(a.get(k) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")))

# geri oku: Apple görselleri işleyene kadar bekle, sonra neyin eksik olduğunu yaz
bad = []
for _ in range(20):
    bad, rows = [], []
    for lang, l in by_loc(f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations").items():
        t, b = M["locales"].get(lang), l["attributes"]
        if not t:
            bad.append(f"beklenmeyen dil {lang}")
            continue
        bad += [f"{lang} {k} farklı" for k in ("description", "keywords", "promotionalText", "whatsNew") if (b.get(k) or "").strip() != t[k].strip()]
        n = {}
        for x in call("GET", f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets")["data"]:
            st = [(p["attributes"].get("assetDeliveryState") or {}).get("state") for p in call("GET", f"/v1/appScreenshotSets/{x['id']}/appScreenshots")["data"]]
            n[x["attributes"]["screenshotDisplayType"]] = len(st)
            bad += [f"{lang} {x['attributes']['screenshotDisplayType']} {p}" for p in st if p != "COMPLETE"]
        rows.append(f"{lang}: görsel {n}")
    if not any("UPLOAD" in x or "None" in x for x in bad):
        break
    time.sleep(15)
print("\n".join(rows))
for lang, l in by_loc(f"/v1/appInfos/{info['id']}/appInfoLocalizations").items():
    print(lang, "|", l["attributes"].get("name"), "|", l["attributes"].get("subtitle"), "|", l["attributes"].get("privacyPolicyUrl"))
# listing.json'daki derleme numarası sürüme bağlanır (Apple işlemeyi bitirmiş olmalı)
if M.get("build"):
    bl = call("GET", f"/v1/builds?filter[app]={app['id']}&filter[version]={M['build']}&filter[preReleaseVersion.version]={M['version']}")["data"]
    if len(bl) == 1 and bl[0]["attributes"].get("processingState") == "VALID" and not bl[0]["attributes"].get("expired"):
        call("PATCH", f"/v1/appStoreVersions/{ver['id']}/relationships/build", {"data": {"type": "builds", "id": bl[0]["id"]}})
    else:
        bad.append(f"derleme {M['build']} hazır değil: {[x['attributes'].get('processingState') for x in bl]}")
b = call("GET", f"/v1/appStoreVersions/{ver['id']}/build").get("data")
print("derleme:", b and b["attributes"]["version"])
for x in call("GET", f"/v1/apps/{app['id']}/inAppPurchasesV2?limit=20")["data"]:
    print("satın alma:", x["attributes"].get("productId"), x["attributes"].get("state"))
v = call("GET", f"/v1/appStoreVersions/{ver['id']}")["data"]["attributes"]
print("SAYFA", v["versionString"], v.get("appStoreState"), v.get("releaseType"), v.get("copyright"))
print("EKSİK:" if bad else "EKSİK YOK", bad or "")
print("TAMAM (incelemeye gönderilmedi)")
sys.exit(1 if bad else 0)
