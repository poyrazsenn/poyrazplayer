"""appstore/metadata.json'daki sürümü App Store incelemesine gönderir."""
import json, os, sys, time, urllib.error, urllib.parse, urllib.request
import jwt

API = "https://api.appstoreconnect.apple.com"
M = json.load(open("appstore/metadata.json"))


def token():
    t = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": t, "exp": t + 900, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method, data=None if body is None else json.dumps(body).encode(),
                                 headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        sys.exit(f"HATA {method} {path} → {e.code}\n{e.read().decode(errors='replace')}")


app = call("GET", f"/v1/apps?filter[bundleId]={urllib.parse.quote(os.environ['BUNDLE_ID'])}")["data"][0]["id"]
ver = next(v for v in call("GET", f"/v1/apps/{app}/appStoreVersions?filter[platform]=IOS&limit=20")["data"]
           if v["attributes"]["versionString"] == M["version"])
print("sürüm", M["version"], ver["attributes"].get("appStoreState"))
if ver["attributes"].get("appStoreState") in ("WAITING_FOR_REVIEW", "IN_REVIEW", "READY_FOR_SALE", "PENDING_DEVELOPER_RELEASE"):
    print("zaten gönderilmiş"); sys.exit(0)
b = (call("GET", f"/v1/appStoreVersions/{ver['id']}/build").get("data") or {}).get("attributes", {})
print("derleme:", b.get("version"), b.get("processingState"))
if not b.get("version"):
    sys.exit("Bu sürüme derleme eklenmemiş")
# açık (gönderilmemiş) bir inceleme paketi varsa onu kullan
subs = call("GET", f"/v1/reviewSubmissions?filter[app]={app}&filter[platform]=IOS&filter[state]=READY_FOR_REVIEW&limit=5")["data"]
sub = subs[0] if subs else call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions",
      "attributes": {"platform": "IOS"}, "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]
items = call("GET", f"/v1/reviewSubmissions/{sub['id']}/items")["data"]
if not items:
    call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
         "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
         "appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver["id"]}}}}})
r = call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {"type": "reviewSubmissions", "id": sub["id"], "attributes": {"submitted": True}}})
print("GÖNDERİLDİ:", r["data"]["attributes"].get("state"))
