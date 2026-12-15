"""Eski geliştirme sertifikalarını iptal eder.
Her CI çalışmasında Xcode (otomatik imzalama) temiz bir Mac'te yeni bir geliştirme sertifikası oluşturur;
Apple hesap başına sınırlı sayıda izin verdiği için sınır dolunca arşivleme "maximum number of certificates"
hatasıyla durur. Bu sertifikalar bir kez kullanılıp atılan CI sertifikalarıdır; dağıtım (App Store)
sertifikalarına dokunulmaz.
Ortam: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8."""
import json, os, time, urllib.error, urllib.parse, urllib.request
import jwt  # pyjwt

tok = jwt.encode(
    {"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
    os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
H = {"Authorization": f"Bearer {tok}", "Content-Type": "application/json"}
API = "https://api.appstoreconnect.apple.com/v1"
DEV = {"DEVELOPMENT", "IOS_DEVELOPMENT"}


def call(method, path):
    req = urllib.request.Request(API + path, method=method, headers=H)
    with urllib.request.urlopen(req) as r:
        return json.loads(r.read() or b"{}")


certs = call("GET", "/certificates?limit=200")["data"]
dev = [c for c in certs if c["attributes"].get("certificateType") in DEV]
print(f"Geliştirme sertifikası: {len(dev)} (toplam {len(certs)})")
for c in dev:
    a = c["attributes"]
    try:
        call("DELETE", f"/certificates/{c['id']}")
        print(f"İptal edildi: {a.get('name')} ({a.get('certificateType')}, bitiş {a.get('expirationDate', '')[:10]})")
    except urllib.error.HTTPError as e:
        print(f"::warning::İptal edilemedi {c['id']} ({e.code}): {e.read().decode()[:300]}")
