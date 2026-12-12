"""Paket kimliğinde (App ID) Push Notifications yeteneğini açar. Zaten açıksa bir şey yapmaz.
Ortam: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID."""
import json, os, sys, time, urllib.error, urllib.parse, urllib.request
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


bid = os.environ["BUNDLE_ID"]
data = call("GET", "/bundleIds?" + urllib.parse.urlencode({"filter[identifier]": bid}))["data"]
match = [d for d in data if d["attributes"]["identifier"] == bid]
if not match:
    sys.exit(f"Paket kimliği bulunamadı: {bid}")
iid = match[0]["id"]
caps = call("GET", f"/bundleIds/{iid}/bundleIdCapabilities")["data"]
if any(c["attributes"].get("capabilityType") == "PUSH_NOTIFICATIONS" for c in caps):
    print("Push Notifications zaten açık")
    sys.exit(0)
try:
    call("POST", "/bundleIdCapabilities", {"data": {
        "type": "bundleIdCapabilities",
        "attributes": {"capabilityType": "PUSH_NOTIFICATIONS"},
        "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": iid}}}}})
    print("Push Notifications açıldı")
except urllib.error.HTTPError as e:
    print(f"::warning::Push yeteneği açılamadı ({e.code}): {e.read().decode()[:400]}")
