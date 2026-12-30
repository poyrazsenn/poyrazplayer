"""App Store Connect'in ve App Store aramasının durumu. SALT OKUNUR: yalnızca GET yapar."""
import json, os, sys, time, urllib.error, urllib.parse, urllib.request
import jwt

API = "https://api.appstoreconnect.apple.com"
BID = os.environ["BUNDLE_ID"]


def get(path):
    t = int(time.time())
    tok = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": t, "exp": t + 900, "aud": "appstoreconnect-v1"},
                     os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
    try:
        with urllib.request.urlopen(urllib.request.Request(API + path, headers={"Authorization": f"Bearer {tok}"})) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        print(f"  (okunamadı {path} → {e.code}) {e.read().decode(errors='replace')[:200]}")
        return {"data": []}


app = get(f"/v1/apps?filter[bundleId]={urllib.parse.quote(BID)}")["data"][0]
A = app["id"]
print("UYGULAMA", json.dumps({k: app["attributes"].get(k) for k in ("name", "primaryLocale")}, ensure_ascii=False), A)
for v in get(f"/v1/apps/{A}/appStoreVersions?limit=6")["data"]:
    a = v["attributes"]
    print("\nSÜRÜM", a["versionString"], a.get("appStoreState"), a.get("releaseType"), a.get("createdDate"))
    if a.get("appStoreState") == "REPLACED_WITH_NEW_VERSION":
        continue
    for l in get(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations")["data"]:
        b = l["attributes"]
        print("  DİL", b["locale"], json.dumps({k: b.get(k) for k in ("keywords", "promotionalText")}, ensure_ascii=False),
              "açıklama", len(b.get("description") or ""))
        for s in get(f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets")["data"]:
            n = len(get(f"/v1/appScreenshotSets/{s['id']}/appScreenshots")["data"])
            print("    ekran", s["attributes"]["screenshotDisplayType"], n)
for b in get(f"/v1/builds?filter[app]={A}&sort=-uploadedDate&limit=3")["data"]:  # TestFlight'a giden son derlemeler
    d = get(f"/v1/builds/{b['id']}/buildBetaDetail").get("data") or {}
    print("\nDERLEME", b["attributes"]["version"], b["attributes"]["processingState"], b["attributes"]["uploadedDate"],
          "TestFlight:", (d.get("attributes") or {}).get("internalBuildState"))
for i in get(f"/v1/apps/{A}/appInfos")["data"]:
    print("\nBİLGİ", i["attributes"].get("appStoreState"), i["attributes"].get("state"))
    for l in get(f"/v1/appInfos/{i['id']}/appInfoLocalizations")["data"]:
        print("  ", l["attributes"]["locale"], "|", l["attributes"].get("name"), "|", l["attributes"].get("subtitle"))
for r in get(f"/v1/apps/{A}/customerReviews?limit=20&sort=-createdDate")["data"]:
    print("YORUM", r["attributes"]["rating"], r["attributes"]["territory"])

print("\n===== App Store araması (ilk 200 içindeki sıra; Apple'ın açık arama API'si, mağazadaki sırayla birebir olmayabilir)")
TERMS = ["jellyfin", "jellyfin client", "jellyfin player", "seerr", "jellyseerr", "overseerr", "seerr jellyfin", "media server",
         "personal media server", "media player", "home server", "self hosted", "streaming", "mkv player", "media requests", "poyraz player"]
for cc in ("us", "gb", "tr", "de"):
    for t in TERMS:
        u = "https://itunes.apple.com/search?" + urllib.parse.urlencode({"term": t, "country": cc, "entity": "software", "limit": 200})
        try:
            res = json.loads(urllib.request.urlopen(u, timeout=30).read())["results"]
        except Exception as e:
            print(cc, t, "HATA", e); time.sleep(5); continue
        pos = next((k + 1 for k, x in enumerate(res) if x["bundleId"] == BID), None)
        print(f"{cc} | {t} | biz: {pos} / {len(res)} | " + " ; ".join(f"{x['trackName'][:38]} ({x.get('userRatingCount', 0)})" for x in res[:6 if cc != 'us' else 10]))
        time.sleep(3.2)
u = f"https://itunes.apple.com/lookup?bundleId={BID}&country=us"
for x in json.loads(urllib.request.urlopen(u).read())["results"]:
    print("US SAYFA", json.dumps({k: x.get(k) for k in ("trackName", "version", "languageCodesISO2A", "averageUserRating", "userRatingCount", "genres", "minimumOsVersion", "releaseDate", "trackViewUrl")}, ensure_ascii=False))

# inceleme gönderimi: içinde hangi öğeler var; uygulama içi satın almanın durumu
for r in get(f"/v1/reviewSubmissions?filter[app]={A}&filter[platform]=IOS&limit=5")["data"]:
    n = get(f"/v1/reviewSubmissions/{r['id']}/items?limit=20")["data"]
    print("GÖNDERİM", r["attributes"].get("state"), r["attributes"].get("submittedDate"), [x["attributes"].get("state") for x in n])
for x in get(f"/v1/apps/{A}/inAppPurchasesV2?limit=20")["data"]:
    print("SATIN ALMA", x["attributes"].get("productId"), x["attributes"].get("state"))
