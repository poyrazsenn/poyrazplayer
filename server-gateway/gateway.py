"""Poyraz Push geçidi — Poyraz Player kilit ekranı bildirimlerinin tek çıkış kapısı.

Apple, App Store'daki Poyraz Player'a bildirimi yalnızca geliştiricinin APNs anahtarıyla kabul eder.
Bu anahtar sadece bu geçitte durur. Herkesin Jellyfin sunucusundaki Poyraz Tema eklentisi bildirimi
buraya yollar, geçit de Apple'a iletir. Böylece kimse anahtara ya da Apple hesabına ihtiyaç duymaz.

Güvenlik modeli
  * Cihaz kaydı: uygulama Apple jetonunu yalnızca buraya gönderir; karşılığında rastgele bir
    cihaz kimliği ve 256 bitlik gönderim anahtarı alır. Jeton Jellyfin'e hiç yazılmaz.
  * Geçitte anahtarın kendisi değil, SHA-256 özeti saklanır. Veritabanı çalınsa bile kimse gönderim yapamaz.
  * Gönderim: Authorization: Bearer <kimlik>.<anahtar>. Bir sunucu yalnızca kendi kullanıcılarının
    kendisine verdiği cihazlara bildirim yollayabilir; başka cihaz kimliği tahmin edilemez.
  * İçerik sınırı: sadece başlık + metin + (öğe kimliği, tür, sezon, TMDB kimliği) + yalnızca image.tmdb.org'dan
    bir afiş. Uzunluklar kırpılır, kontrol
    karakterleri silinir; sessiz (arka plan) bildirim, ses ya da rozet değiştirme yoktur.
  * Hız sınırı: cihaz başına saatte 30, günde 200 bildirim; IP başına saatte 30 kayıt.
  * Gizlilik: bildirim metinleri kaydedilmez, günlüğe yazılmaz. Günlükte yalnızca sayılar ve hata kodları olur.
  * Apple jetonu geçersiz derse (410) cihaz silinir; 180 gün kullanılmayan cihazlar da silinir.

Uç noktalar
  POST   /v1/devices        {"token": "<APNs jetonu>", "sandbox": false}  → {"id", "key"}
  GET    /v1/devices        (Bearer)                                        → 200 geçerli | 401
  DELETE /v1/devices        (Bearer)                                        → 204
  POST   /v1/send           (Bearer) {"title","body","thread"?,"item"?,"type"?,"season"?,"tmdb"?,"mt"?,"image"?}
                                                  → 200 | 401 | 410 (cihaz yok, unut) | 429
  GET    /v1/health                                                         → 200

Ortam değişkenleri
  APNS_KEY_FILE   AuthKey_XXXX.p8 yolu (varsayılan /keys/apns.p8)
  APNS_KEY_ID     Anahtar kimliği
  APNS_TEAM_ID    Takım kimliği
  APNS_TOPIC      Paket kimliği (varsayılan com.poyrazsenn.poyrazplayer)
  DB_FILE         SQLite dosyası (varsayılan /data/gateway.db)
  PORT            Dinlenecek port (varsayılan 8080)
  TRUST_PROXY     1 → istemci IP'sini X-Forwarded-For'dan al (yalnızca ters vekil arkasında)
"""
import base64
import hashlib
import hmac
import json
import logging
import os
import re
import secrets
import sqlite3
import sys
import threading
import time
import unicodedata
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import httpx
import jwt

log = logging.getLogger("poyraz-gateway")
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s", stream=sys.stdout)
logging.getLogger("httpx").setLevel(logging.WARNING)

KEY_FILE = os.environ.get("APNS_KEY_FILE", "/keys/apns.p8")
KEY_ID = os.environ.get("APNS_KEY_ID", "")
TEAM_ID = os.environ.get("APNS_TEAM_ID", "")
TOPIC = os.environ.get("APNS_TOPIC", "com.poyrazsenn.poyrazplayer")
DB_FILE = os.environ.get("DB_FILE", "/data/gateway.db")
PORT = int(os.environ.get("PORT", "8080"))
TRUST_PROXY = os.environ.get("TRUST_PROXY") == "1"

APNS_PROD = "https://api.push.apple.com"
APNS_SANDBOX = "https://api.sandbox.push.apple.com"

MAX_BODY = 2048
TITLE_MAX, BODY_MAX, THREAD_MAX = 120, 240, 64
PER_HOUR, PER_DAY = 30, 200
REG_PER_HOUR = 30
IDLE_DAYS = 180
TYPES = {"Movie", "Series", "Episode", "Season"}
TOKEN_RE = re.compile(r"^[0-9a-f]{64,200}$")
ID_RE = re.compile(r"^[A-Za-z0-9_-]{22}$")
GUID_RE = re.compile(r"^[0-9a-fA-F-]{32,36}$")
# bildirimdeki afiş: yalnızca TMDB görseli (başka adres sessizce atılır)
IMAGE_RE = re.compile(r"^https://image\.tmdb\.org/t/p/w(92|154|185|342|500|780)/[A-Za-z0-9_-]{5,64}\.(jpg|jpeg|png)$")

apns = httpx.Client(http2=True, timeout=15)
db_lock = threading.Lock()
_jwt = ("", 0.0)


# ---------------- veritabanı ----------------
def db() -> sqlite3.Connection:
    c = sqlite3.connect(DB_FILE, check_same_thread=False, isolation_level=None)
    c.execute("PRAGMA journal_mode=WAL")
    c.execute("""CREATE TABLE IF NOT EXISTS devices(
        id TEXT PRIMARY KEY, key_hash TEXT NOT NULL, token TEXT NOT NULL UNIQUE, sandbox INTEGER NOT NULL,
        created INTEGER NOT NULL, last_used INTEGER NOT NULL)""")
    c.execute("CREATE TABLE IF NOT EXISTS hits(k TEXT NOT NULL, t INTEGER NOT NULL)")
    c.execute("CREATE INDEX IF NOT EXISTS hits_k ON hits(k, t)")
    return c


def b64(n: int) -> str:
    return base64.urlsafe_b64encode(secrets.token_bytes(n)).rstrip(b"=").decode()


def digest(key: str) -> str:
    return hashlib.sha256(key.encode()).hexdigest()


def limited(c: sqlite3.Connection, key: str, window: int, limit: int) -> bool:
    """Bu anahtar son `window` saniyede `limit`e ulaştıysa True; değilse sayar."""
    now = int(time.time())
    n = c.execute("SELECT COUNT(*) FROM hits WHERE k=? AND t>?", (key, now - window)).fetchone()[0]
    if n >= limit:
        return True
    c.execute("INSERT INTO hits(k,t) VALUES(?,?)", (key, now))
    return False


def cleanup(c: sqlite3.Connection) -> None:
    now = int(time.time())
    c.execute("DELETE FROM hits WHERE t<?", (now - 86400,))
    n = c.execute("DELETE FROM devices WHERE last_used<?", (now - IDLE_DAYS * 86400,)).rowcount
    if n:
        log.info("kullanılmayan %d cihaz silindi", n)


# ---------------- APNs ----------------
def apns_jwt() -> str:
    global _jwt
    tok, at = _jwt
    if not tok or time.time() - at > 45 * 60:
        with open(KEY_FILE) as f:
            key = f.read()
        tok = jwt.encode({"iss": TEAM_ID, "iat": int(time.time())}, key, algorithm="ES256", headers={"kid": KEY_ID})
        _jwt = (tok, time.time())
    return tok


def push(token: str, sandbox: bool, payload: dict) -> int:
    """200 gönderildi · 410 jeton geçersiz · diğer: Apple/ağ hatası (502)"""
    try:
        r = apns.post(f"{APNS_SANDBOX if sandbox else APNS_PROD}/3/device/{token}", json=payload, headers={
            "authorization": f"bearer {apns_jwt()}",
            "apns-topic": TOPIC,
            "apns-push-type": "alert",
            "apns-priority": "10",
        })
    except httpx.HTTPError:
        return 502
    if r.status_code == 200:
        return 200
    reason = ""
    try:
        reason = r.json().get("reason", "")
    except Exception:
        pass
    if r.status_code == 410 or reason in ("BadDeviceToken", "Unregistered", "DeviceTokenNotForTopic"):
        return 410
    log.warning("APNs %s %s", r.status_code, reason)
    return 502


def clean(s, n: int) -> str:
    """Kontrol ve biçim karakterlerini at, boşlukları sadeleştir, kırp."""
    if not isinstance(s, str):
        return ""
    s = "".join(ch for ch in s if unicodedata.category(ch)[0] != "C")
    s = " ".join(s.split())
    return s[:n]


# ---------------- HTTP ----------------
class H(BaseHTTPRequestHandler):
    server_version = "poyraz-gateway"
    sys_version = ""
    timeout = 30  # sn; bağlanıp susan istemci iş parçacığını sonsuza dek tutmasın
    conn: sqlite3.Connection = None  # type: ignore

    def log_message(self, *_):  # istek satırlarını (ve dolayısıyla hiçbir içeriği) yazma
        pass

    def ip(self) -> str:
        if TRUST_PROXY:
            # vekil gerçek adresi sona ekler; baştakileri istemci kendisi yazmış olabilir
            f = self.headers.get("X-Forwarded-For", "").split(",")[-1].strip()
            if f:
                return f
        return self.client_address[0]

    def reply(self, code: int, obj=None) -> None:
        data = b"" if obj is None else json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        if data:
            self.wfile.write(data)

    def body(self):
        try:
            n = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            return None
        if n <= 0 or n > MAX_BODY:
            return None
        try:
            v = json.loads(self.rfile.read(n))
        except Exception:
            return None
        return v if isinstance(v, dict) else None

    def device(self):
        """Bearer <kimlik>.<anahtar> → (kimlik, jeton, sandbox) ya da None"""
        a = self.headers.get("Authorization", "")
        if not a.startswith("Bearer "):
            return None
        cred = a[7:].strip()
        did, _, key = cred.partition(".")
        if not ID_RE.match(did) or len(key) != 43:
            return None
        with db_lock:
            row = self.conn.execute("SELECT key_hash, token, sandbox FROM devices WHERE id=?", (did,)).fetchone()
        if not row or not hmac.compare_digest(row[0], digest(key)):
            return None
        return did, row[1], bool(row[2])

    def do_GET(self):
        if self.path == "/v1/health":
            return self.reply(200, {"ok": True})
        if self.path == "/v1/devices":
            # uygulama açılışta anahtarının hâlâ geçerli olduğunu doğrular
            return self.reply(200 if self.device() else 401)
        self.reply(404)

    def do_DELETE(self):
        if self.path != "/v1/devices":
            return self.reply(404)
        d = self.device()
        if not d:
            return self.reply(401)
        with db_lock:
            self.conn.execute("DELETE FROM devices WHERE id=?", (d[0],))
        self.reply(204)

    def do_POST(self):
        if self.path == "/v1/devices":
            return self.register()
        if self.path == "/v1/send":
            return self.send()
        self.reply(404)

    def register(self):
        b = self.body()
        token = (b or {}).get("token", "")
        if not isinstance(token, str) or not TOKEN_RE.match(token.lower()):
            return self.reply(400, {"error": "token"})
        token = token.lower()
        sandbox = bool((b or {}).get("sandbox"))
        with db_lock:
            if limited(self.conn, "r:" + self.ip(), 3600, REG_PER_HOUR):
                return self.reply(429)
            did, key = b64(16), b64(32)
            now = int(time.time())
            # aynı jeton yeniden kaydolursa eski kimlik geçersiz olur (cihaz başına tek kayıt)
            self.conn.execute("DELETE FROM devices WHERE token=?", (token,))
            self.conn.execute("INSERT INTO devices VALUES(?,?,?,?,?,?)", (did, digest(key), token, int(sandbox), now, now))
        log.info("cihaz kaydı")
        self.reply(200, {"id": did, "key": key})

    def send(self):
        d = self.device()
        if not d:
            log.info("gönderim → 401 (geçersiz anahtar)")
            return self.reply(401)
        did, token, sandbox = d
        b = self.body()
        if b is None:
            log.info("gönderim → 400 (gövde yok ya da geçersiz)")
            return self.reply(400)
        title, text = clean(b.get("title"), TITLE_MAX), clean(b.get("body"), BODY_MAX)
        if not title and not text:
            log.info("gönderim → 400 (boş bildirim)")
            return self.reply(400)
        with db_lock:
            if limited(self.conn, "h:" + did, 3600, PER_HOUR) or limited(self.conn, "d:" + did, 86400, PER_DAY):
                log.info("gönderim → 429 (hız sınırı)")
                return self.reply(429)
        aps = {"alert": {"title": title, "body": text}, "sound": "default"}
        thread = clean(b.get("thread"), THREAD_MAX)
        if thread:
            aps["thread-id"] = thread
        payload: dict = {"aps": aps}
        item, typ = b.get("item"), b.get("type")
        if isinstance(item, str) and GUID_RE.match(item) and typ in TYPES:
            payload["item"], payload["type"] = item, typ
            s = b.get("season")
            if isinstance(s, int) and 0 <= s < 1000:
                payload["season"] = s
        # duyuru: sunucuda olmayan yapım (uygulama Seerr sayfasını açar)
        tmdb, mt = b.get("tmdb"), b.get("mt")
        if isinstance(tmdb, int) and 0 < tmdb < 100_000_000 and mt in ("movie", "tv"):
            payload["tmdb"], payload["mt"] = tmdb, mt
        img = b.get("image")
        if isinstance(img, str) and IMAGE_RE.match(img):
            payload["image"] = img
            aps["mutable-content"] = 1  # uygulamadaki bildirim eklentisi afişi indirip ekler
        res = push(token, sandbox, payload)
        log.info("gönderim → %s", res)
        with db_lock:
            if res == 410:
                self.conn.execute("DELETE FROM devices WHERE id=?", (did,))
            elif res == 200:
                self.conn.execute("UPDATE devices SET last_used=? WHERE id=?", (int(time.time()), did))
        self.reply(res if res in (200, 410) else 502)


def janitor(conn: sqlite3.Connection) -> None:
    while True:
        time.sleep(3600)
        try:
            with db_lock:
                cleanup(conn)
        except Exception as e:
            log.warning("temizlik: %s", e)


def main() -> None:
    if os.path.isdir(KEY_FILE):
        log.error("%s bir klasör: Apple'dan indirdiğin .p8 dosyasını bu adla koy", KEY_FILE)
        sys.exit(1)
    missing = [k for k, v in {"APNS_KEY_ID": KEY_ID, "APNS_TEAM_ID": TEAM_ID}.items() if not v]
    if missing or not os.path.isfile(KEY_FILE):
        log.error("eksik ayar: %s%s", ", ".join(missing), "" if os.path.isfile(KEY_FILE) else f" ve {KEY_FILE}")
        sys.exit(1)
    apns_jwt()  # anahtar bozuksa hemen dursun
    os.makedirs(os.path.dirname(DB_FILE) or ".", exist_ok=True)
    old = os.umask(0o077)
    conn = db()
    os.umask(old)
    with db_lock:
        cleanup(conn)
    H.conn = conn
    threading.Thread(target=janitor, args=(conn,), daemon=True).start()
    n = conn.execute("SELECT COUNT(*) FROM devices").fetchone()[0]
    log.info("Poyraz Push geçidi :%d · %d cihaz · %s", PORT, n, TOPIC)
    srv = ThreadingHTTPServer(("0.0.0.0", PORT), H)
    srv.daemon_threads = True
    srv.serve_forever()


if __name__ == "__main__":
    main()
