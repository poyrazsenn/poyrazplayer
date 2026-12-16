# Poyraz Push (eski)

> **4.0 beta 6 ile yerini [Poyraz Push geçidi](../server-gateway) ve Poyraz Tema eklentisinin bildirim özelliği aldı.** Beta 6 ve sonrası bu servisi kullanmaz; beta 5.x için çalışmaya devam eder. Yeni düzende Jellyfin sunucusu olanların Apple anahtarına ya da Docker servisine ihtiyacı yok: Poyraz Tema eklentisi yeter.

Jellyfin'e yeni film ya da takip ettiğin dizinin yeni bölümü eklenince Poyraz Player'a (App Store / TestFlight sürümü) kilit ekranı bildirimi yollar.

- Her dakika Jellyfin'e bakar; ek eklenti gerekmez.
- Her kullanıcı sadece erişebildiği kütüphanelerin bildirimini alır.
- "Takip edilen dizi" = favoride olan ya da en az bir bölümü izlenmiş dizi.
- Uygulamada Ayarlar → Bildirimler'den türler açılıp kapatılabilir.

## Kurulum

1. **Apple anahtarı:** developer.apple.com → Certificates, Identifiers & Profiles → Keys → **+** → "Apple Push Notifications service (APNs)" işaretle → indir (`AuthKey_XXXXXXXXXX.p8`). Anahtar kimliğini (Key ID) not et. Dosya sadece sunucuya gider; repoya ya da sohbete koyma.
2. **Jellyfin API anahtarı:** Pano → API Anahtarları → **+** → ad: `poyraz-push`.
3. Dosyayı sunucuya koy: `/opt/media-stack/poyraz-push/apns.p8`
4. `docker-compose.yml`'e ekle (Jellyfin ile aynı dosyaya):

```yaml
  poyraz-push:
    build: https://github.com/poyrazsenn/poyrazplayer.git#v2:server-push
    container_name: poyraz-push
    restart: unless-stopped
    environment:
      - JF_URL=http://jellyfin:8096
      - JF_KEY=<Jellyfin API anahtarı>
      - APNS_KEY_ID=<Apple Key ID>
      - TEST_USER=<kendi Jellyfin kullanıcı adın>   # açılışta deneme bildirimi; çalışınca silebilirsin
    volumes:
      - /opt/media-stack/poyraz-push/apns.p8:/keys/apns.p8:ro
      - /opt/media-stack/poyraz-push/state:/state
```

5. `docker compose up -d --build poyraz-push` ve `docker logs -f poyraz-push`

`JF_URL`'deki `jellyfin`, compose dosyasındaki Jellyfin servisinin adıdır.
