# Poyraz Player — Gizlilik · Privacy · Datenschutz

[Türkçe](#türkçe) · [English](#english) · [Deutsch](#deutsch)

Son güncelleme · Last updated · Stand: 2026-12-26 (4.0)

## Türkçe

Poyraz Player, kendi Jellyfin sunucundaki film ve dizileri izlemen için bir istemcidir. Geliştirici hesabını, şifreni, izleme geçmişini ya da ne izlediğini görmez ve toplamaz. Geliştiricinin sakladığı tek şey, **bildirimleri açarsan** telefonunun Apple bildirim kimliğidir.

### Hangi veriler nereye gider

- **Jellyfin sunucun:** Girdiğin sunucu adresi, kullanıcı adın ve şifren yalnızca senin seçtiğin Jellyfin sunucusuna gönderilir. İzleme geçmişin, kaldığın yerler, favorilerin, ayarların ve profil fotoğrafın o sunucuda saklanır. Bu sunucu sana ya da sunucunun sahibine aittir; geliştiricinin erişimi yoktur.
- **Seerr (isteğe bağlı):** Bir Seerr sunucusu bağlarsan Keşfet ve istek özellikleri için ona istek gönderilir. Seerr de sana ya da sunucunun sahibine aittir.
- **Bildirimler (isteğe bağlı):** Bildirimleri açarsan telefonunun Apple bildirim kimliği (APNs jetonu) geliştiricinin bildirim geçidinde saklanır. Geçit bunu yalnızca Jellyfin sunucundan gelen bildirimi Apple üzerinden telefonuna iletmek için kullanır; adını, kullanıcı adını ya da hesabını istemez. Bildirimin başlığı, metni ve afiş bağlantısı geçitten geçer ama saklanmaz. Kötüye kullanımı önlemek için kayıt anındaki IP adresin yaklaşık bir gün tutulur. Kayıt; bildirimleri kapatınca, Apple kimliğin geçersiz olduğunu bildirince ya da 180 gün kullanılmayınca silinir.
- **YouTube:** Bir YouTube fragmanına dokunduğunda YouTube'un gömülü oynatıcısı (youtube-nocookie.com) açılır ve YouTube IP adresin gibi bağlantı bilgilerini görür. Fragman açmazsan YouTube'a bağlanılmaz.
- **TMDB:** Keşfet, Top 10 ve duyurulardaki afişler TMDB'nin görsel sunucusundan (image.tmdb.org) iner.
- **TVmaze:** Dizilerin yayın tarihlerini göstermek için TVmaze'in herkese açık API'sine dizinin kimliği (IMDb/TVDB numarası) gönderilir. Hesap ya da kişisel bilgi gönderilmez.
- **GitHub:** Uygulamanın ayar dosyası GitHub'dan okunur, fragman oynatıcısının sayfası GitHub Pages'te durur. Hesap ya da kişisel bilgi gönderilmez.
- **Destekçi paketi (isteğe bağlı):** Ödemeyi Apple alır. Geliştirici adını, kart bilgini ya da adresini görmez.
- **Cihazında:** Oturum bilgisi, ayarlar ve indirdiğin videolar yalnızca cihazında saklanır. Uygulamayı silince bunlar da silinir.

Bağlandığın her sunucu gibi YouTube, TMDB, TVmaze ve GitHub da IP adresini görür.

### Fotoğraflar ve kamera

Profil fotoğrafı seçtiğinde ya da çektiğinde fotoğraf yalnızca Jellyfin sunucuna yüklenir. Uygulama fotoğraf arşivinin başka hiçbir bölümüne erişmez.

### Takip, reklam ve analiz

Uygulamada reklam, izleme (tracking), analiz ya da çökme raporu toplayan üçüncü taraf hizmet yoktur.

### Çocuklar

Uygulama çocuklara yönelik değildir.

### İletişim

Sorular için: https://github.com/poyrazsenn/poyrazplayer/issues

## English

Poyraz Player is a client for watching movies and shows on your own Jellyfin server. The developer does not see or collect your account, password, watch history or what you watch. The only thing the developer stores is your phone's Apple push token, and only **if you turn on notifications**.

### Where your data goes

- **Your Jellyfin server:** The server address, user name and password you enter are sent only to the Jellyfin server you choose. Your watch history, progress, favorites, settings and profile photo are kept on that server. It belongs to you or to the server's owner; the developer has no access to it.
- **Seerr (optional):** If you connect a Seerr server, Discover and requests talk to it. It also belongs to you or to the server's owner.
- **Notifications (optional):** If you turn on notifications, your phone's Apple push token (APNs token) is stored on the developer's notification gateway. The gateway uses it only to pass notifications from your Jellyfin server to your phone through Apple; it does not ask for your name, user name or account. The title, text and poster link of a notification pass through the gateway but are not stored. To prevent abuse, your IP address at the time of registration is kept for about a day. The record is deleted when you turn notifications off, when Apple reports the token as invalid, or after 180 days without use.
- **YouTube:** When you tap a YouTube trailer, YouTube's embedded player (youtube-nocookie.com) opens and YouTube sees connection data such as your IP address. If you don't open a trailer, the app doesn't connect to YouTube.
- **TMDB:** Posters in Discover, Top 10 and announcements are loaded from TMDB's image server (image.tmdb.org).
- **TVmaze:** To show air dates, the ID of a show (IMDb/TVDB number) is sent to TVmaze's public API. No account or personal information is sent.
- **GitHub:** The app reads its configuration file from GitHub, and the page that hosts the trailer player is on GitHub Pages. No account or personal information is sent.
- **Supporter Pack (optional):** Apple handles the payment. The developer does not see your name, card or address.
- **On your device:** Your session, settings and downloaded videos are stored only on your device. Deleting the app deletes them.

Like any server you connect to, YouTube, TMDB, TVmaze and GitHub can see your IP address.

### Photos and camera

When you choose or take a profile photo, it is uploaded only to your Jellyfin server. The app does not access any other part of your photo library.

### Tracking, ads and analytics

The app contains no ads, tracking, analytics or third-party crash reporting.

### Children

The app is not directed at children.

### Contact

Questions: https://github.com/poyrazsenn/poyrazplayer/issues

## Deutsch

Poyraz Player ist ein Client für Filme und Serien auf deinem eigenen Jellyfin-Server. Der Entwickler sieht und sammelt weder dein Konto, dein Passwort, deinen Wiedergabeverlauf noch, was du schaust. Gespeichert wird beim Entwickler nur das Apple-Push-Token deines Telefons, und das nur, **wenn du Mitteilungen einschaltest**.

### Wohin deine Daten gehen

- **Dein Jellyfin-Server:** Serveradresse, Benutzername und Passwort gehen nur an den Jellyfin-Server, den du wählst. Verlauf, Fortschritt, Favoriten, Einstellungen und Profilfoto liegen auf diesem Server. Er gehört dir oder dem Betreiber; der Entwickler hat keinen Zugriff darauf.
- **Seerr (optional):** Verbindest du einen Seerr-Server, sprechen Entdecken und Anfragen mit ihm. Auch er gehört dir oder dem Betreiber.
- **Mitteilungen (optional):** Schaltest du Mitteilungen ein, wird das Apple-Push-Token (APNs-Token) deines Telefons auf dem Mitteilungs-Gateway des Entwicklers gespeichert. Das Gateway nutzt es nur, um Mitteilungen deines Jellyfin-Servers über Apple an dein Telefon weiterzugeben; nach Name, Benutzername oder Konto fragt es nicht. Titel, Text und Poster-Link einer Mitteilung laufen durch das Gateway, werden aber nicht gespeichert. Gegen Missbrauch wird deine IP-Adresse bei der Registrierung etwa einen Tag lang aufbewahrt. Der Eintrag wird gelöscht, wenn du Mitteilungen ausschaltest, wenn Apple das Token als ungültig meldet oder nach 180 Tagen ohne Nutzung.
- **YouTube:** Tippst du auf einen YouTube-Trailer, öffnet sich der eingebettete Player von YouTube (youtube-nocookie.com), und YouTube sieht Verbindungsdaten wie deine IP-Adresse. Öffnest du keinen Trailer, verbindet sich die App nicht mit YouTube.
- **TMDB:** Poster in Entdecken, Top 10 und Ankündigungen kommen vom Bildserver von TMDB (image.tmdb.org).
- **TVmaze:** Um Sendetermine anzuzeigen, wird die Kennung einer Serie (IMDb-/TVDB-Nummer) an die öffentliche API von TVmaze gesendet. Konto oder persönliche Daten werden nicht gesendet.
- **GitHub:** Die App liest ihre Konfigurationsdatei von GitHub, und die Seite mit dem Trailer-Player liegt auf GitHub Pages. Konto oder persönliche Daten werden nicht gesendet.
- **Unterstützerpaket (optional):** Die Zahlung wickelt Apple ab. Der Entwickler sieht weder Name noch Karte oder Adresse.
- **Auf deinem Gerät:** Anmeldung, Einstellungen und heruntergeladene Videos liegen nur auf deinem Gerät. Löschst du die App, sind sie weg.

Wie jeder Server, mit dem du dich verbindest, können YouTube, TMDB, TVmaze und GitHub deine IP-Adresse sehen.

### Fotos und Kamera

Wählst oder machst du ein Profilfoto, wird es nur auf deinen Jellyfin-Server geladen. Auf andere Teile deiner Fotomediathek greift die App nicht zu.

### Tracking, Werbung und Analyse

Die App enthält keine Werbung, kein Tracking, keine Analyse und keine Absturzberichte über Dritte.

### Kinder

Die App richtet sich nicht an Kinder.

### Kontakt

Fragen: https://github.com/poyrazsenn/poyrazplayer/issues
