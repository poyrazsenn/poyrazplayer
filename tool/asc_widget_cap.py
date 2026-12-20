"""Ana ekran widget'ı için: widget paket kimliğini (BUNDLE_ID.widget) oluşturur, uygulamada ve widget'ta
App Groups yeteneğini açar. Zaten varsa bir şey yapmaz. App Group'un kendisini (group.BUNDLE_ID)
Xcode otomatik imzalama sırasında kaydeder.
Ortam: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID."""
import json, os, time, urllib.error, urllib.parse, urllib.request
import jwt  # pyjwt

tok = jwt.encode(
    {"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
    os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
H = {"Authorization": f"Bearer {tok}", "Content-Type": "application/json"}
API = "https://api.appstoreconnect.apple.com/v1"


def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method, headers=H, data=json.dumps(body).encode() if body else None)
    with urllib.request.urlopen(req) as r:
        return json.loads(r.read() or b"{}")


def bundle(identifier, name, create):
    data = call("GET", "/bundleIds?" + urllib.parse.urlencode({"filter[identifier]": identifier}))["data"]
    m = [d for d in data if d["attributes"]["identifier"] == identifier]
    if m:
        return m[0]["id"]
    if not create:
        return None
    r = call("POST", "/bundleIds", {"data": {"type": "bundleIds", "attributes": {
        "identifier": identifier, "name": name, "platform": "IOS"}}})
    print(f"paket kimliği oluşturuldu: {identifier}")
    return r["data"]["id"]


def app_groups(iid, label):
    caps = call("GET", f"/bundleIds/{iid}/bundleIdCapabilities")["data"]
    if any(c["attributes"].get("capabilityType") == "APP_GROUPS" for c in caps):
        print(f"{label}: App Groups zaten açık")
        return
    call("POST", "/bundleIdCapabilities", {"data": {
        "type": "bundleIdCapabilities",
        "attributes": {"capabilityType": "APP_GROUPS"},
        "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": iid}}}}})
    print(f"{label}: App Groups açıldı")


bid = os.environ["BUNDLE_ID"]
try:
    app = bundle(bid, "Poyraz Player", False)
    wid = bundle(bid + ".widget", "Poyraz Player Widget", True)
    bundle(bid + ".notify", "Poyraz Player Notifications", True)  # bildirimde afiş (yetenek gerekmez)
    if app:
        app_groups(app, "uygulama")
    app_groups(wid, "widget")
except urllib.error.HTTPError as e:
    print(f"::warning::Widget yetenekleri ayarlanamadı ({e.code}): {e.read().decode()[:400]}")
