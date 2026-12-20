"""Destekçi paketi: App Store Connect'te tek seferlik uygulama içi satın almayı (2,99 $) oluşturur ya da eşitler.
Tekrar çalıştırılabilir: var olanı bulur, eksikleri tamamlar. İncelemeye göndermez (inceleme ekran görüntüsü
uygulamadaki ekran hazır olunca eklenir)."""
import json, os, sys, time, urllib.error, urllib.parse, urllib.request
import jwt

API = "https://api.appstoreconnect.apple.com"
PID = "com.poyrazsenn.poyrazplayer.supporter"
PRICE = "2.99"
LOCS = {
    "tr": ("Destekçi paketi", "Uygulama simgeleri ve renk temaları"),
    "en-US": ("Supporter Pack", "App icons and color themes"),
    "de-DE": ("Unterstützerpaket", "App-Symbole und Farbthemen"),
}


def token():
    t = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": t, "exp": t + 900, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None, soft=False):
    url = path if path.startswith("http") else API + path
    req = urllib.request.Request(url, method=method, data=None if body is None else json.dumps(body).encode(),
                                 headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        msg = e.read().decode(errors="replace")
        if soft:
            print(f"  (atlandı: {method} {path} → {e.code}) {msg[:400]}")
            return None
        sys.exit(f"HATA {method} {path} → {e.code}\n{msg}")


def all_pages(path):
    out = []
    while path:
        r = call("GET", path)
        out += r.get("data", [])
        path = (r.get("links") or {}).get("next")
    return out


app = call("GET", f"/v1/apps?filter[bundleId]={urllib.parse.quote(os.environ['BUNDLE_ID'])}")["data"][0]
APP = app["id"]
print("uygulama:", app["attributes"]["name"])

# 1) ürün
iaps = all_pages(f"/v1/apps/{APP}/inAppPurchasesV2?limit=200")
iap = next((i for i in iaps if i["attributes"].get("productId") == PID), None)
if iap is None:
    iap = call("POST", "/v2/inAppPurchases", {"data": {
        "type": "inAppPurchases",
        "attributes": {"name": "Destekçi paketi", "productId": PID, "inAppPurchaseType": "NON_CONSUMABLE",
                       "familySharable": True,
                       "reviewNote": "One-time purchase that unlocks cosmetic extras only (alternate app icons, accent color themes, themed launch animation). Settings > Support the developer. No app functionality is locked."},
        "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})["data"]
    print("ürün oluşturuldu:", PID)
else:
    print("ürün zaten var:", PID, iap["attributes"].get("state"))
IID = iap["id"]

# 2) adlar ve açıklamalar
have = {l["attributes"]["locale"]: l for l in all_pages(f"/v2/inAppPurchases/{IID}/inAppPurchaseLocalizations")}
for loc, (name, desc) in LOCS.items():
    if loc in have:
        call("PATCH", f"/v1/inAppPurchaseLocalizations/{have[loc]['id']}", {"data": {
            "type": "inAppPurchaseLocalizations", "id": have[loc]["id"], "attributes": {"name": name, "description": desc}}}, soft=True)
    else:
        call("POST", "/v1/inAppPurchaseLocalizations", {"data": {
            "type": "inAppPurchaseLocalizations", "attributes": {"locale": loc, "name": name, "description": desc},
            "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": IID}}}}}, soft=True)
    print("dil:", loc, name)

# 3) fiyat: ABD 2,99 $ temel, diğer ülkeler Apple'ın eşdeğeri
pp = next((p for p in all_pages(f"/v2/inAppPurchases/{IID}/pricePoints?filter[territory]=USA&limit=200")
           if p["attributes"].get("customerPrice") == PRICE), None)
if pp is None:
    sys.exit("2,99 $ fiyat basamağı bulunamadı")
call("POST", "/v1/inAppPurchasePriceSchedules", {
    "data": {"type": "inAppPurchasePriceSchedules", "relationships": {
        "inAppPurchase": {"data": {"type": "inAppPurchases", "id": IID}},
        "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
        "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${p0}"}]}}},
    "included": [{"type": "inAppPurchasePrices", "id": "${p0}", "attributes": {"startDate": None},
                  "relationships": {"inAppPurchasePricePoint": {"data": {"type": "inAppPurchasePricePoints", "id": pp["id"]}}}}]}, soft=True)
print("fiyat:", PRICE, "$ (ABD temel)")

# 4) bütün ülkelerde satışta
terr = [{"type": "territories", "id": t["id"]} for t in all_pages("/v1/territories?limit=200")]
call("POST", "/v1/inAppPurchaseAvailabilities", {"data": {
    "type": "inAppPurchaseAvailabilities", "attributes": {"availableInNewTerritories": True},
    "relationships": {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": IID}},
                      "availableTerritories": {"data": terr}}}}, soft=True)
print("satış:", len(terr), "ülke")

# 5) inceleme ekran görüntüsü (appstore/iap_review.png): Apple'ın satın almayı incelemesi için
import hashlib
SHOT = "appstore/iap_review.png"
if os.path.exists(SHOT):
    cur = call("GET", f"/v2/inAppPurchases/{IID}/appStoreReviewScreenshot", soft=True)
    data = open(SHOT, "rb").read()
    md5 = hashlib.md5(data).hexdigest()
    old = (cur or {}).get("data")
    if old and old["attributes"].get("sourceFileChecksum") == md5 and (old["attributes"].get("assetDeliveryState") or {}).get("state") == "COMPLETE":
        print("inceleme görüntüsü zaten güncel")
    else:
        if old:
            call("DELETE", f"/v1/inAppPurchaseAppStoreReviewScreenshots/{old['id']}", soft=True)
        r = call("POST", "/v1/inAppPurchaseAppStoreReviewScreenshots", {"data": {
            "type": "inAppPurchaseAppStoreReviewScreenshots",
            "attributes": {"fileName": "iap_review.png", "fileSize": len(data)},
            "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": IID}}}}})["data"]
        for op in r["attributes"]["uploadOperations"]:
            chunk = data[op["offset"]:op["offset"] + op["length"]]
            req = urllib.request.Request(op["url"], method=op["method"], data=chunk,
                                         headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
            urllib.request.urlopen(req).read()
        call("PATCH", f"/v1/inAppPurchaseAppStoreReviewScreenshots/{r['id']}", {"data": {
            "type": "inAppPurchaseAppStoreReviewScreenshots", "id": r["id"],
            "attributes": {"uploaded": True, "sourceFileChecksum": md5}}})
        print("inceleme görüntüsü yüklendi")
    time.sleep(25)

st = call("GET", f"/v2/inAppPurchases/{IID}")["data"]["attributes"].get("state")
sc = call("GET", f"/v2/inAppPurchases/{IID}/appStoreReviewScreenshot", soft=True)
_a = ((sc or {}).get("data") or {}).get("attributes", {})
print("görüntü durumu:", _a.get("fileSize"), _a.get("imageAsset", {}) and (_a["imageAsset"] or {}).get("width"), (_a.get("imageAsset") or {}).get("height"), json.dumps(_a.get("assetDeliveryState")))
for l in all_pages(f"/v2/inAppPurchases/{IID}/inAppPurchaseLocalizations"):
    print("dil durumu:", l["attributes"]["locale"], l["attributes"].get("state"))
ps = call("GET", f"/v2/inAppPurchases/{IID}/iapPriceSchedule?include=manualPrices,baseTerritory", soft=True)
print("fiyat planı:", "var" if ps and ps.get("data") else "yok", len((ps or {}).get("included", [])))
av = call("GET", f"/v2/inAppPurchases/{IID}/inAppPurchaseAvailability", soft=True)
print("satış:", "var" if av and av.get("data") else "yok")
print("\nDurum:", st, "(inceleme ekran görüntüsü uygulamadaki ekran hazır olunca eklenecek)")
