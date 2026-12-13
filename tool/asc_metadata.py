"""App Store sayfasını appstore/metadata.json ve appstore/screenshots/ ile eşitler.
Gönderme (incelemeye yollama) yapmaz; sadece metinleri, kategorileri, ekran görüntülerini ve derlemeyi hazırlar."""
import hashlib, json, os, sys, time, urllib.error, urllib.parse, urllib.request
import jwt

API = "https://api.appstoreconnect.apple.com"
M = json.load(open("appstore/metadata.json"))
LOC = M["locale"]


def token():
    t = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": t, "exp": t + 900, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None, ok_missing=False):
    url = path if path.startswith("http") else API + path
    req = urllib.request.Request(url, method=method, data=None if body is None else json.dumps(body).encode(),
                                 headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        msg = e.read().decode(errors="replace")
        if ok_missing:
            print(f"  (atlandı: {method} {path} → {e.code}) {msg[:300]}")
            return None
        sys.exit(f"HATA {method} {path} → {e.code}\n{msg}")


def step(t):
    print(f"\n== {t}")


step("Uygulama")
app = call("GET", f"/v1/apps?filter[bundleId]={urllib.parse.quote(os.environ['BUNDLE_ID'])}")["data"][0]
APP = app["id"]
print("app:", APP, app["attributes"]["name"])
# içerik hakları: uygulama kullanıcının kendi sunucusundaki ve TMDB'deki üçüncü taraf içeriği gösterir
call("PATCH", f"/v1/apps/{APP}", {"data": {"type": "apps", "id": APP,
     "attributes": {"contentRightsDeclaration": "USES_THIRD_PARTY_CONTENT"}}}, ok_missing=True)

step(f"Sürüm {M['version']}")
vers = call("GET", f"/v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=20")["data"]
editable = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
ver = next((v for v in vers if v["attributes"]["versionString"] == M["version"]), None)
if ver is None:
    ed = next((v for v in vers if v["attributes"].get("appStoreState") in editable), None)
    if ed:
        ver = call("PATCH", f"/v1/appStoreVersions/{ed['id']}",
                   {"data": {"type": "appStoreVersions", "id": ed["id"], "attributes": {"versionString": M["version"]}}})["data"]
    else:
        ver = call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions",
              "attributes": {"platform": "IOS", "versionString": M["version"]},
              "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})["data"]
VER = ver["id"]
print("sürüm:", VER, ver["attributes"].get("appStoreState"))
call("PATCH", f"/v1/appStoreVersions/{VER}", {"data": {"type": "appStoreVersions", "id": VER,
     "attributes": {"copyright": f"{time.gmtime().tm_year} Poyraz Şen", "releaseType": "AFTER_APPROVAL"}}}, ok_missing=True)

step("Sürüm metinleri")
locs = call("GET", f"/v1/appStoreVersions/{VER}/appStoreVersionLocalizations")["data"]
loc = next((l for l in locs if l["attributes"]["locale"] == LOC), None)
attrs = {k: M[k] for k in ("description", "keywords", "promotionalText", "supportUrl", "marketingUrl")}
# "Yenilikler" metni (ilk sürümde Apple kabul etmez; sonraki her sürümde zorunlu)
if os.path.exists("appstore/yenilikler.txt") and any(v["attributes"]["versionString"] != M["version"] for v in vers):
    attrs["whatsNew"] = open("appstore/yenilikler.txt", encoding="utf-8").read().strip()
if loc is None:
    loc = call("POST", "/v1/appStoreVersionLocalizations", {"data": {"type": "appStoreVersionLocalizations",
          "attributes": {"locale": LOC, **attrs},
          "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": VER}}}}})["data"]
else:
    call("PATCH", f"/v1/appStoreVersionLocalizations/{loc['id']}",
         {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": attrs}})
LOCID = loc["id"]
print("tamam")

step("Uygulama bilgisi (alt başlık, gizlilik, kategori)")
infos = call("GET", f"/v1/apps/{APP}/appInfos")["data"]
info = next((i for i in infos if i["attributes"].get("appStoreState") != "READY_FOR_SALE"), infos[0])
ilocs = call("GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations")["data"]
il = next((l for l in ilocs if l["attributes"]["locale"] == LOC), None)
ia = {"subtitle": M["subtitle"], "privacyPolicyUrl": M["privacyPolicyUrl"]}
if il:
    call("PATCH", f"/v1/appInfoLocalizations/{il['id']}", {"data": {"type": "appInfoLocalizations", "id": il["id"], "attributes": ia}}, ok_missing=True)
else:
    print("  (uyarı: uygulama bilgisinde Türkçe dil yok; birincil dil Türkçe mi?)")
call("PATCH", f"/v1/appInfos/{info['id']}", {"data": {"type": "appInfos", "id": info["id"], "relationships": {
     "primaryCategory": {"data": {"type": "appCategories", "id": M["primaryCategory"]}},
     "secondaryCategory": {"data": {"type": "appCategories", "id": M["secondaryCategory"]}}}}}, ok_missing=True)
print("tamam")

step("Fiyat: ücretsiz")
sched = call("GET", f"/v1/apps/{APP}/appPriceSchedule", ok_missing=True)
pts = call("GET", f"/v1/apps/{APP}/appPricePoints?filter[territory]=USA&limit=200", ok_missing=True)
free = next((p for p in (pts or {}).get("data", []) if float(p["attributes"]["customerPrice"]) == 0.0), None)
if free:
    call("POST", "/v1/appPriceSchedules", {
        "data": {"type": "appPriceSchedules", "relationships": {
            "app": {"data": {"type": "apps", "id": APP}},
            "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
            "manualPrices": {"data": [{"type": "appPrices", "id": "${p0}"}]}}},
        "included": [{"type": "appPrices", "id": "${p0}", "attributes": {"startDate": None},
                      "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free["id"]}}}}]}, ok_missing=True)
    print("ücretsiz")
else:
    print("  ücretsiz fiyat noktası bulunamadı")

step("Satış bölgeleri: hepsi")
terr = call("GET", "/v1/territories?limit=200", ok_missing=True)
ids = [t["id"] for t in (terr or {}).get("data", [])]
if ids:
    inc = [{"type": "territoryAvailabilities", "id": f"${{t{i}}}", "attributes": {"available": True},
            "relationships": {"territory": {"data": {"type": "territories", "id": tid}}}} for i, tid in enumerate(ids)]
    call("POST", "/v2/appAvailabilities", {"data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True},
         "relationships": {"app": {"data": {"type": "apps", "id": APP}},
                           "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": x["id"]} for x in inc]}}},
         "included": inc}, ok_missing=True)
    print(len(ids), "bölge")

step("Yaş derecelendirmesi")
ar = call("GET", f"/v1/appInfos/{info['id']}/ageRatingDeclaration", ok_missing=True)
if ar and ar.get("data"):
    a = ar["data"]
    skip = {"kidsAgeBand", "ageRatingOverride", "ageRatingOverrideV2", "koreaAgeRatingOverride", "developerAgeRatingInfoUrl",
            "gracRatingClassificationNumber"}
    vals = {k: (False if isinstance(v, bool) else "NONE") for k, v in a["attributes"].items() if k not in skip}
    for _ in range(25):  # tür hatası verdikçe o alanı düzelt (Apple'ın soru listesi zamanla değişiyor)
        req = urllib.request.Request(f"{API}/v1/ageRatingDeclarations/{a['id']}", method="PATCH",
              data=json.dumps({"data": {"type": "ageRatingDeclarations", "id": a["id"], "attributes": vals}}).encode(),
              headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"})
        try:
            urllib.request.urlopen(req).read()
            print("tamam:", len(vals), "soru 'yok' olarak cevaplandı")
            break
        except urllib.error.HTTPError as e:
            msg = e.read().decode(errors="replace")
            import re
            m = re.search(r"attribute '([A-Za-z]+)'", msg)
            if not m or m.group(1) not in vals:
                print("  yaş derecelendirmesi:", msg[:300]); break
            k = m.group(1)
            if "Unexpected json type" in msg:
                vals[k] = False if isinstance(vals[k], str) else "NONE"
            else:
                vals.pop(k)

step("Ekran görüntüleri")
folder = "appstore/screenshots"
groups = {}
for f in sorted(os.listdir(folder)):
    if f.endswith(".png"):
        kind = {"iphone65": "APP_IPHONE_65", "iphone69": "APP_IPHONE_67", "ipad13": "APP_IPAD_PRO_3GEN_129"}.get(f.split("_")[0])
        if kind:
            groups.setdefault(kind, []).append(f)
sets = call("GET", f"/v1/appStoreVersionLocalizations/{LOCID}/appScreenshotSets")["data"]
for kind, files in groups.items():
    s = next((x for x in sets if x["attributes"]["screenshotDisplayType"] == kind), None)
    if s is None:
        s = call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": kind},
              "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": LOCID}}}}})["data"]
    for old in call("GET", f"/v1/appScreenshotSets/{s['id']}/appScreenshots")["data"]:
        call("DELETE", f"/v1/appScreenshots/{old['id']}", ok_missing=True)
    for f in files:
        data = open(os.path.join(folder, f), "rb").read()
        sc = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": f, "fileSize": len(data)},
              "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": s["id"]}}}}})["data"]
        for op in sc["attributes"]["uploadOperations"]:
            part = data[op["offset"]:op["offset"] + op["length"]]
            req = urllib.request.Request(op["url"], method=op["method"], data=part,
                                         headers={h["name"]: h["value"] for h in op["requestHeaders"]})
            urllib.request.urlopen(req).read()
        call("PATCH", f"/v1/appScreenshots/{sc['id']}", {"data": {"type": "appScreenshots", "id": sc["id"],
             "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
        print(f"  {kind}: {f}")

step("İnceleme notu")
rd = call("GET", f"/v1/appStoreVersions/{VER}/appStoreReviewDetail", ok_missing=True)
rdata = (rd or {}).get("data")
if rdata:
    call("PATCH", f"/v1/appStoreReviewDetails/{rdata['id']}", {"data": {"type": "appStoreReviewDetails", "id": rdata["id"],
         "attributes": {"notes": M["reviewNotes"], "demoAccountRequired": True}}}, ok_missing=True)
else:
    call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails",
         "attributes": {"notes": M["reviewNotes"], "demoAccountRequired": True},
         "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": VER}}}}}, ok_missing=True)
print("tamam (iletişim bilgisi ve deneme hesabını App Store Connect'te sen girersin)")

step("Derleme")
builds = call("GET", f"/v1/builds?filter[app]={APP}&filter[preReleaseVersion.version]={M['version']}&sort=-uploadedDate&limit=5")["data"]
ready = [b for b in builds if b["attributes"].get("processingState") == "VALID"]
if ready:
    b = ready[0]
    call("PATCH", f"/v1/appStoreVersions/{VER}/relationships/build", {"data": {"type": "builds", "id": b["id"]}}, ok_missing=True)
    print("sürüme bağlandı: build", b["attributes"]["version"])
else:
    print("  henüz işlenmiş derleme yok:", [(b["attributes"]["version"], b["attributes"].get("processingState")) for b in builds])
print("\nBİTTİ")
