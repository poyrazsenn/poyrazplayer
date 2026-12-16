# Poyraz Push geçidi

Poyraz Player kilit ekranı bildirimlerinin tek çıkış kapısı. Apple, App Store'daki uygulamaya bildirimi yalnızca geliştiricinin APNs anahtarıyla kabul eder; anahtar sadece bu geçitte durur. Herkesin Jellyfin sunucusundaki **Poyraz Tema** eklentisi bildirimi geçide yollar, geçit Apple'a iletir.

> Bu servisi yalnızca Poyraz Player'ın geliştiricisi çalıştırır. Jellyfin sunucusu olanların bunu kurmasına gerek yok: Poyraz Tema eklentisini kurmaları yeter.

```
iPhone ──(Apple jetonu)──▶ geçit            geçit ──▶ Apple (APNs) ──▶ iPhone
iPhone ──(kimlik.anahtar)──▶ Jellyfin hesabı
Jellyfin + Poyraz Tema ──(kimlik.anahtar + başlık/metin)──▶ geçit
```

## Güvenlik

| | |
| --- | --- |
| Apple jetonu | Yalnızca geçitte durur; Jellyfin'e hiç yazılmaz |
| Gönderim anahtarı | Cihaz başına 256 bit rastgele; geçitte yalnızca SHA-256 özeti saklanır |
| Yetki | Bir sunucu sadece kendi kullanıcılarının ona verdiği cihazlara bildirim yollayabilir |
| İçerik | Yalnızca başlık (120), metin (240), öğe kimliği, tür ve sezon; kontrol karakterleri silinir. Sessiz bildirim, rozet ya da özel ses yok |
| Hız sınırı | Cihaz başına saatte 30, günde 200 bildirim; IP başına saatte 30 kayıt |
| Gizlilik | Bildirim metinleri saklanmaz ve günlüğe yazılmaz |
| Temizlik | Apple'ın geçersiz dediği ve 180 gün kullanılmayan cihazlar silinir |
| Çalışma | Ayrıcalıksız kullanıcıyla, yalnızca ters vekil (HTTPS) arkasında |

## Kurulum (VDS)

1. Klasörü hazırla ve Apple'dan indirilen `AuthKey_XXXXXXXXXX.p8` dosyasını `apns.p8` adıyla içine koy:

```bash
mkdir -p /opt/media-stack/poyraz-gateway/data
cp AuthKey_XXXXXXXXXX.p8 /opt/media-stack/poyraz-gateway/apns.p8
chown -R 10001 /opt/media-stack/poyraz-gateway
chmod 600 /opt/media-stack/poyraz-gateway/apns.p8
```

2. `docker-compose.yml`'e ekle:

```yaml
  poyraz-gateway:
    build: https://github.com/poyrazsenn/poyrazplayer.git#v2:server-gateway
    container_name: poyraz-gateway
    restart: unless-stopped
    environment:
      - APNS_KEY_ID=<Apple Key ID>
      - APNS_TEAM_ID=<Apple Team ID>
      - TRUST_PROXY=1
    volumes:
      - /opt/media-stack/poyraz-gateway/apns.p8:/keys/apns.p8:ro
      - /opt/media-stack/poyraz-gateway/data:/data
    ports:
      - "127.0.0.1:8090:8080"   # sadece ters vekil erişsin
```

3. Ters vekil (ör. Caddy) ile HTTPS:

```
push.ornek.com {
    reverse_proxy 127.0.0.1:8090
}
```

4. `docker compose up -d --build poyraz-gateway` → `curl https://push.ornek.com/v1/health` `{"ok": true}` dönmeli.
5. `sidestore` dalındaki `config.json`'a `"pushGateway": "https://push.ornek.com"` ekle. Uygulama ve eklenti adresi buradan okur (eklenti saatte bir), bu yüzden adres değişirse güncelleme gerekmez. GitHub değişkeni `PUSH_GATEWAY_URL` isteğe bağlı bir yedektir.
