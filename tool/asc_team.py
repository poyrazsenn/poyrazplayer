"""App Store Connect API ile paket kimliğinin takım kimliğini (Team ID) bulur.
Ortam: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID. Çıktı: takım kimliği."""
import json, os, sys, time, urllib.parse, urllib.request
import jwt  # pyjwt

tok = jwt.encode(
    {"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
    os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
q = urllib.parse.urlencode({"filter[identifier]": os.environ["BUNDLE_ID"]})
req = urllib.request.Request(f"https://api.appstoreconnect.apple.com/v1/bundleIds?{q}", headers={"Authorization": f"Bearer {tok}"})
data = json.load(urllib.request.urlopen(req))["data"]
match = [d for d in data if d["attributes"]["identifier"] == os.environ["BUNDLE_ID"]]
if not match:
    sys.exit(f"Paket kimliği bulunamadı: {os.environ['BUNDLE_ID']} (developer.apple.com → Identifiers)")
print(match[0]["attributes"]["seedId"])
