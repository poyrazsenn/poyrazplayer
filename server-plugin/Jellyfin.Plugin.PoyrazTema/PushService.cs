using System.Collections.Concurrent;
using System.Net;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using Jellyfin.Data;
using Jellyfin.Data.Enums;
using Jellyfin.Database.Implementations.Enums;
using MediaBrowser.Controller;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.Library;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>
/// Kilit ekranı bildirimleri. Yeni eklenen film ve bölümler birikip durulunca (en az 90 saniye, en çok 10 dakika)
/// her kullanıcı için yalnızca erişebildiği öğeleri ve takip ettiği dizileri (favori ya da en az bir bölümü izlenmiş)
/// Poyraz Push geçidine yollar. Geçit Apple'a iletir. Geçide ulaşılamazsa bildirim bekletilir, kaybolmaz.
///
/// Cihaz bilgisi: uygulama, geçide kaydolunca aldığı "kimlik.anahtar"ı kullanıcının Jellyfin hesabına
/// yazar (DisplayPreferences "poyraz", CustomPrefs g_&lt;cihaz&gt; = "kimlik.anahtar|gün|dil").
/// Apple jetonu sunucuya hiç gelmez. Anahtar yalnızca o cihaza, geçidin hız sınırları içinde bildirim yollatır.
/// </summary>
public class PushService : BackgroundService
{
    private const string Client = "poyraz";
    private static readonly Guid PrefsId = Md5Guid("poyraz");

    private readonly ILibraryManager _library;
    private readonly IUserManager _users;
    private readonly IUserDataManager _userData;
    private readonly IDisplayPreferencesManager _prefs;
    private readonly IHttpClientFactory _http;
    private readonly ILogger<PushService> _log;

    public PushService(ILibraryManager library, IUserManager users, IUserDataManager userData, IDisplayPreferencesManager prefs, IHttpClientFactory http, ILogger<PushService> log)
    {
        _library = library;
        _users = users;
        _userData = userData;
        _prefs = prefs;
        _http = http;
        _log = log;
    }

    /// <summary>Uygulamanın da okuduğu uzaktan ayar: geçit adresi değişirse eklenti güncellemesi gerekmez.</summary>
    private const string RemoteConfigUrl = "https://raw.githubusercontent.com/poyrazsenn/poyrazplayer/sidestore/config.json";

    private static string _remoteGateway = string.Empty;
    private static volatile bool _remoteTried;

    /// <summary>Sunucu yeni açıldı, geçidin adresi daha sorulmadı (ilk dakika).</summary>
    public static bool Starting => !_remoteTried && GatewayUrl.Length == 0;

    private DateTime _remoteAt = DateTime.MinValue;

    /// <summary>Geçit adresi: ayarlardaki (kendi geçidini çalıştıranlar) → uzaktan ayar → derlemedeki.</summary>
    public static string GatewayUrl
    {
        get
        {
            var c = Plugin.Instance?.Configuration.PushGateway;
            var u = !string.IsNullOrWhiteSpace(c) ? c.Trim()
                : !string.IsNullOrEmpty(_remoteGateway) ? _remoteGateway
                : BuildInfo.Gateway;
            u = u.TrimEnd('/');
            return u.StartsWith("https://", StringComparison.Ordinal) ? u : string.Empty;
        }
    }

    private async Task RefreshRemote(CancellationToken ct)
    {
        if (DateTime.UtcNow - _remoteAt < TimeSpan.FromHours(1))
        {
            return;
        }

        _remoteAt = DateTime.UtcNow;
        try
        {
            var c = _http.CreateClient();
            c.Timeout = TimeSpan.FromSeconds(15);
            using var doc = JsonDocument.Parse(await c.GetStringAsync(RemoteConfigUrl, ct).ConfigureAwait(false));
            if (doc.RootElement.TryGetProperty("pushGateway", out var g) && g.ValueKind == JsonValueKind.String)
            {
                var v = (g.GetString() ?? string.Empty).Trim();
                if (v.StartsWith("https://", StringComparison.Ordinal) && Uri.TryCreate(v, UriKind.Absolute, out _))
                {
                    _remoteGateway = v;
                }
            }
        }
        catch (Exception e) when (!ct.IsCancellationRequested)
        {
            _remoteAt = DateTime.UtcNow.AddMinutes(-55); // bir saat değil, beş dakika sonra yeniden dene
            _log.LogDebug(Dil.T("Poyraz Push: uzaktan ayar okunamadı: {Msg}", "Poyraz Push: couldn't read the remote settings: {Msg}"), e.Message);
        }
        finally
        {
            _remoteTried = true;
        }
    }

    private static bool Enabled => (Plugin.Instance?.Configuration.Push ?? true) && GatewayUrl.Length > 0;

    private static string StatePath => Path.Combine(Plugin.Instance!.DataFolderPath, "push-state.json");

    protected override async Task ExecuteAsync(CancellationToken stop)
    {
        // Buradan sızan hata yalnızca bu hizmeti değil, bütün Jellyfin'i durdurur (.NET'in varsayılanı):
        // sunucunun kapanması dışında hiçbir şey dışarı çıkmaz.
        _library.ItemAdded += OnAdded;
        _library.ItemRemoved += OnRemoved;
        try
        {
            await Task.Delay(TimeSpan.FromSeconds(60), stop).ConfigureAwait(false);
            var state = LoadState();
            while (!stop.IsCancellationRequested)
            {
                try
                {
                    await RefreshRemote(stop).ConfigureAwait(false);
                    if (Enabled)
                    {
                        try
                        {
                            await Tick(state, stop).ConfigureAwait(false);
                        }
                        finally
                        {
                            SaveState(state); // yarıda kalsa da gönderilenler hatırlansın, bir daha gitmesin
                        }
                    }
                    else if (Plugin.Instance?.Configuration.Push == false && (state.Since != null || !_added.IsEmpty))
                    {
                        // kapalıyken eklenenler yeniden açılınca topluca bildirilmesin
                        state.Since = null;
                        _added.Clear();
                        _gone.Clear();
                        SaveState(state);
                    }
                }
                catch (Exception e) when (!stop.IsCancellationRequested)
                {
                    _log.LogWarning("Poyraz Push: {Msg}", e.Message);
                }

                await Task.Delay(TimeSpan.FromSeconds(60), stop).ConfigureAwait(false);
            }
        }
        catch (OperationCanceledException)
        {
            // sunucu kapanıyor
        }
        finally
        {
            _library.ItemAdded -= OnAdded;
            _library.ItemRemoved -= OnRemoved;
        }
    }

    // ---------------- yeni eklenenler ----------------
    private static readonly TimeSpan Quiet = TimeSpan.FromSeconds(90);
    private static readonly TimeSpan MaxWait = TimeSpan.FromMinutes(10);
    private static readonly BaseItemKind[] Kinds = { BaseItemKind.Movie, BaseItemKind.Episode };

    /// <summary>Eklenmiş ama henüz bildirilmemiş öğeler (kimlik → eklendiği an).</summary>
    private readonly ConcurrentDictionary<string, DateTime> _added = new();

    /// <summary>Son bir günde kütüphaneden çıkanlar: adı değişen ya da daha iyisiyle değiştirilen dosya "yeni" sayılmasın.</summary>
    private readonly ConcurrentDictionary<string, DateTime> _gone = new();

    private bool _caughtUp;

    /// <summary>
    /// Jellyfin'in "eklendi" olayı. Önceden eklenme tarihi son 10 dakikada olanlar aranıyordu; ama Jellyfin bu tarihi
    /// dosyadan alır (varsayılan ayar): kütüphaneyi gece tarayan sunucuda ya da saatler sonra taşınan dosyada film
    /// "10 dakikadan eski" kalıyor, bildirimi hiç gitmiyordu.
    /// </summary>
    private void OnAdded(object? sender, ItemChangeEventArgs e)
    {
        if (e.Item is Movie or Episode && !e.Item.IsVirtualItem)
        {
            _added[e.Item.Id.ToString("N")] = DateTime.UtcNow;
        }
    }

    private void OnRemoved(object? sender, ItemChangeEventArgs e)
    {
        // henüz bildirilmemiş öğe adı değişince çıkıp yeniden giriyorsa o yenisi bildirilsin
        if (e.Item is not (Movie or Episode) || e.Item.IsVirtualItem || _added.TryRemove(e.Item.Id.ToString("N"), out _))
        {
            return;
        }

        foreach (var k in SameAs(e.Item))
        {
            _gone[k] = DateTime.UtcNow;
        }
    }

    /// <summary>Dosyası değişse de aynı kalan kimlik: filmde TMDB/IMDb ya da ad ve yıl, bölümde dizi adı, sezon ve bölüm.</summary>
    private static IEnumerable<string> SameAs(BaseItem i)
    {
        if (i is Episode e)
        {
            if (e.IndexNumber is int n)
            {
                yield return $"e|{Scoring.Norm(e.SeriesName ?? string.Empty)}|{e.ParentIndexNumber ?? -1}|{n}";
            }

            yield break;
        }

        foreach (var k in new[] { "Tmdb", "Imdb" })
        {
            if (i.ProviderIds.TryGetValue(k, out var v) && !string.IsNullOrEmpty(v))
            {
                yield return $"m|{k}|{v}";
            }
        }

        yield return $"m|{Scoring.Norm(i.Name ?? string.Empty)}|{i.ProductionYear}";
    }

    /// <summary>
    /// Bildirilmeye hazır olanlar. Tarama ya da sezon yüklemesi sürüyorsa beklenir: bölümler tek tek değil toplu
    /// bildirilsin, ad ve kimlik bilgisi de gelmiş olsun.
    /// </summary>
    private List<BaseItem> Settled(DateTime now)
    {
        foreach (var (k, at) in _gone)
        {
            if (now - at > TimeSpan.FromDays(1))
            {
                _gone.TryRemove(k, out _);
            }
        }

        var waiting = _added.ToArray();
        if (waiting.Length == 0)
        {
            return new();
        }

        var late = now - waiting.Min(kv => kv.Value) >= MaxWait;
        if (!late && (now - waiting.Max(kv => kv.Value) < Quiet || _library.IsScanRunning))
        {
            return new();
        }

        var list = new List<BaseItem>();
        foreach (var (k, at) in waiting)
        {
            var i = Guid.TryParse(k, out var g) ? _library.GetItemById(g) : null;
            if (i is Movie or Episode && !i.IsVirtualItem
                && i.DateCreated >= now.AddDays(-7) // daha eski dosya: taşınan ya da yeniden kurulan kütüphane
                && now - at < TimeSpan.FromDays(1)
                && !SameAs(i).Any(_gone.ContainsKey))
            {
                list.Add(i);
            }
            else
            {
                _added.TryRemove(k, out _);
            }
        }

        // bilgisi (adı, kimliği) henüz alınmamış öğe varsa biraz daha bekle
        return late || list.All(i => i.DateLastRefreshed > DateTime.MinValue) ? list : new();
    }

    // ---------------- döngü ----------------
    private async Task Tick(PushState state, CancellationToken ct)
    {
        var now = DateTime.UtcNow;
        _mazeLeft = 40;
        if (state.Since == null)
        {
            // ilk çalışma: geçmişi bildirme
            state.Since = now;
            _caughtUp = true;
            _added.Clear();
            _log.LogInformation(Dil.T("Poyraz Push açık; bundan sonra eklenenler bildirilecek", "Poyraz Push is on; anything added from now on will be notified"));
            return;
        }

        if (!_caughtUp)
        {
            // eklenti çalışmazken ya da kapanırken eklenenler (bildirilenler kullanıcı başına hatırlanır, yeniden gitmez)
            foreach (var i in _library.GetItemList(new InternalItemsQuery
            {
                IncludeItemTypes = Kinds,
                MinDateCreated = state.Since.Value.AddMinutes(-10),
                Recursive = true,
                IsVirtualItem = false,
                Limit = 1000,
            }))
            {
                _added.TryAdd(i.Id.ToString("N"), now - Quiet);
            }

            _caughtUp = true;
        }

        // Kilitlenen yapım kimseye görünmüyor: duyurudan önce "eklendi" bildirimi gitmişse de açıldığı gün haber verilsin
        foreach (var l in state.Sent.Values)
        {
            l.RemoveAll(AnnounceLock.IsHeldId);
        }

        var batch = Settled(now);
        var failed = false;
        foreach (var user in _users.GetUsers().ToList())
        {
            ct.ThrowIfCancellationRequested();
            if (user.HasPermission(PermissionKind.IsDisabled))
            {
                continue;
            }

            try
            {
                var devices = Devices(user.Id);
                if (devices.Count > 0)
                {
                    NewItems(user, devices, batch, state);
                    DownloadRequests(user, devices, state);
                    await Upcoming(user, devices, state, ct).ConfigureAwait(false);
                }
            }
            catch (Exception e) when (!ct.IsCancellationRequested)
            {
                failed = true; // bir kullanıcıdaki hata ötekilerin bildirimini durdurmasın
                _log.LogWarning("Poyraz Push: {User}: {Msg}", user.Username, e.Message);
            }
        }

        // hata olduysa bir saate kadar yeniden denenir; gönderilmiş olanlar kullanıcı başına hatırlanır
        foreach (var i in batch)
        {
            var k = i.Id.ToString("N");
            if (!failed || !_added.TryGetValue(k, out var at) || now - at > TimeSpan.FromHours(1))
            {
                _added.TryRemove(k, out _);
            }
        }

        state.Since = now;
        try
        {
            Announce(state);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            _log.LogWarning(Dil.T("Poyraz Push: duyurular okunamadı: {Msg}", "Poyraz Push: couldn't read the announcements: {Msg}"), e.Message);
        }

        try
        {
            Messages(state);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            _log.LogWarning(Dil.T("Poyraz Push: mesajlar okunamadı: {Msg}", "Poyraz Push: couldn't read the messages: {Msg}"), e.Message);
        }

        await Flush(state, ct).ConfigureAwait(false);
    }

    /// <summary>Zamanı gelen yönetici mesajlarını sıraya koyar. Önce "gönderildi" yazılır: arada kapanırsa iki kez gitmesin.</summary>
    private void Messages(PushState state)
    {
        var now = DateTime.UtcNow;
        if (!MessageStore.All().Any(m => !m.Sent && m.At <= now))
        {
            return;
        }

        var devices = _users.GetUsers().Where(u => !u.HasPermission(PermissionKind.IsDisabled)).ToDictionary(u => u.Id, u => Devices(u.Id));
        var due = MessageStore.Update(l =>
        {
            var d = l.Where(m => !m.Sent && m.At <= now).ToList();
            foreach (var m in d)
            {
                m.Sent = true;
                m.Devices = devices.Where(x => m.VisibleTo(x.Key)).Sum(x => x.Value.Count);
            }

            return d;
        });
        foreach (var m in due)
        {
            foreach (var (uid, l) in devices.Where(x => m.VisibleTo(x.Key)))
            {
                foreach (var d in l)
                {
                    Queue(state, uid, d, new Note(m.Title, m.Body, "msg-" + m.Id), now.AddHours(12));
                }
            }
        }
    }

    private void NewItems(Jellyfin.Database.Implementations.Entities.User user, List<Device> devices, List<BaseItem> batch, PushState state)
    {
        if (batch.Count == 0)
        {
            return;
        }

        var uid = user.Id.ToString("N");
        state.Sent.TryGetValue(uid, out var doneList);
        var done = new HashSet<string>(doneList ?? new List<string>());

        // Duyuru gününe kadar kilitli yapıma "eklendi" denmez. Kullanıcının göremediği (kütüphane izni, yaş sınırı,
        // engellenen etiket) öğe de bildirilmez.
        var fresh = batch
            .Where(i => !done.Contains(i.Id.ToString("N")) && !AnnounceLock.IsHeld(i) && !AnnounceLock.IsDue(i) && i.IsVisibleStandalone(user))
            .OrderBy(i => i.DateCreated)
            .ToList();
        if (fresh.Count == 0)
        {
            return;
        }

        var cp = _prefs.ListCustomItemDisplayPreferences(user.Id, PrefsId, Client);
        var followCache = new Dictionary<Guid, bool>();
        var notes = devices.Select(d => d.Lang).Distinct().ToDictionary(l => l, l => Build(user, fresh, cp, l, followCache));
        foreach (var d in devices)
        {
            notes[d.Lang].ForEach(n => Queue(state, user.Id, d, n, DateTime.UtcNow.AddHours(12)));
        }

        state.Sent[uid] = done.Concat(fresh.Select(i => i.Id.ToString("N"))).TakeLast(2000).ToList();
        _log.LogInformation(Dil.T("Poyraz Push: {User} için {N} yeni öğe işlendi", "Poyraz Push: {User}: new items processed: {N}"), user.Username, fresh.Count);
    }

    // ---------------- gönderim ve bekleyenler ----------------

    private static bool Dead(HttpStatusCode c) => c is HttpStatusCode.Gone or HttpStatusCode.Unauthorized;

    /// <summary>Sonra yeniden denenecek durum: ağ hatası, geçit ya da Apple'ın geçici hatası, hız sınırı.</summary>
    private static bool Later(HttpStatusCode c) => c != HttpStatusCode.OK && !Dead(c) && c is not (HttpStatusCode.BadRequest or HttpStatusCode.RequestEntityTooLarge);

    /// <summary>
    /// Bildirimi sıraya koyar; tur sonunda gönderilir. Geçide ulaşılamazsa [until] anına kadar bekler (önceden
    /// gönderilmiş sayılıp kayboluyordu). Sıra durumla birlikte kaydedilir: sunucu o sırada kapansa da unutulmaz.
    /// </summary>
    private static void Queue(PushState state, Guid user, Device d, Note n, DateTime until)
    {
        state.Outbox.Add(new Pending { User = user.ToString("N"), Key = d.Key, Note = n, Until = until });
        if (state.Outbox.Count > 1000)
        {
            state.Outbox.RemoveRange(0, state.Outbox.Count - 1000);
        }
    }

    /// <summary>Sıradaki bildirimleri gönderir. İki hatadan sonra bu tur bırakılır: geçide ulaşılamıyor.</summary>
    private async Task Flush(PushState state, CancellationToken ct)
    {
        var fails = 0;
        var devices = new Dictionary<string, List<Device>>();
        foreach (var p in state.Outbox.ToList())
        {
            var now = DateTime.UtcNow;
            if (p.Until > now && (fails >= 2 || p.Next > now))
            {
                continue;
            }

            Device? d = null;
            if (p.Until > now && Guid.TryParse(p.User, out var uid))
            {
                if (!devices.TryGetValue(p.User, out var l))
                {
                    devices[p.User] = l = Devices(uid);
                }

                d = l.FirstOrDefault(x => x.Key == p.Key);
            }

            if (d == null)
            {
                state.Outbox.Remove(p); // süresi geçti ya da cihaz bu hesaptan çıktı
                continue;
            }

            var res = await Send(d.Cred, p.Note, ct).ConfigureAwait(false);
            if (Later(res))
            {
                p.Tries++;
                p.Next = now.AddMinutes(Math.Min(30, 1 << Math.Min(p.Tries - 1, 5)));
                fails += res == HttpStatusCode.TooManyRequests ? 0 : 1; // hız sınırı yalnızca o cihazındır
                continue;
            }

            state.Outbox.Remove(p);
            if (Dead(res))
            {
                DropDevice(Guid.Parse(p.User), p.Key);
                devices[p.User].Remove(d);
            }
        }
    }

    // ---------------- başka cihazdan gönderilen indirmeler ----------------

    /// <summary>
    /// Uygulama bir öğeyi başka cihaza indirmek için onun dq_&lt;cihaz&gt; sırasına yazar; o cihaza
    /// "indirme isteği" bildirimi gider. Cihaz uygulama açılınca sırayı alır ve indirir.
    /// </summary>
    private void DownloadRequests(Jellyfin.Database.Implementations.Entities.User user, List<Device> devices, PushState state)
    {
        var cp = _prefs.ListCustomItemDisplayPreferences(user.Id, PrefsId, Client);
        foreach (var (k, v) in cp)
        {
            if (!k.StartsWith("dq_", StringComparison.Ordinal) || string.IsNullOrEmpty(v) || v == "[]")
            {
                continue;
            }

            var dev = k[3..];
            var d = devices.FirstOrDefault(x => x.Key == "g_" + dev);
            if (d == null)
            {
                continue;
            }

            List<(string Id, string Name)> q;
            try
            {
                using var doc = System.Text.Json.JsonDocument.Parse(v);
                q = doc.RootElement.EnumerateArray()
                    .Select(e => (e.TryGetProperty("i", out var i) ? i.GetString() ?? string.Empty : string.Empty,
                                  e.TryGetProperty("n", out var n) ? n.GetString() ?? string.Empty : string.Empty))
                    .Where(e => e.Item1.Length > 0)
                    .ToList();
            }
            catch (System.Text.Json.JsonException)
            {
                continue;
            }

            var fresh = q.Where(e => !state.DqSent.Contains(dev + ":" + e.Id)).ToList();
            if (fresh.Count == 0)
            {
                continue;
            }

            var x = Texts[d.Lang];
            var first = fresh[0].Name.Length > 120 ? fresh[0].Name[..120] : fresh[0].Name;
            var body = fresh.Count == 1 ? first : F(x["dqmore"], ("n", first), ("c", fresh.Count - 1));
            Queue(state, user.Id, d, new Note(x["dq"], body + " · " + x["dqopen"], "dq" + dev), DateTime.UtcNow.AddDays(1));
            state.DqSent.AddRange(fresh.Select(e => dev + ":" + e.Id));
            if (state.DqSent.Count > 2000)
            {
                state.DqSent.RemoveRange(0, state.DqSent.Count - 2000);
            }
        }
    }

    // ---------------- duyurular ("21 Aralık günü yayında") ----------------
    private static readonly Dictionary<string, (string Culture, string Fmt)> DateFmt = new()
    {
        ["tr"] = ("tr-TR", "d MMMM"),
        ["en"] = ("en-US", "MMMM d"),
        ["de"] = ("de-DE", "d. MMMM"),
    };

    private void Announce(PushState state)
    {
        var list = AnnouncementStore.All().Where(a => !a.Done).ToList();
        if (list.Count == 0)
        {
            return;
        }

        var users = _users.GetUsers().Where(u => !u.HasPermission(PermissionKind.IsDisabled)).ToList();
        var nowUtc = DateTimeOffset.UtcNow;
        foreach (var a in list)
        {
            var date = a.DateValue;

            // kapatma (yapım geldi / süresi geçti) ve kilit: AnnounceLock
            if (date == null)
            {
                continue;
            }

            var daySent = new HashSet<string>(a.DaySent);
            var notes = new List<(Guid User, Device Device, Note Note, DateTime Until)>();
            var opened = new List<string>();

            // yapım sunucuda ve günü geldi: "Sunucuna eklendi". Dosya henüz yoksa o gün bildirim gitmez, eklenince gider.
            var item = a.ItemId.Length > 0 && Guid.TryParse(a.ItemId, out var gid) ? _library.GetItemById(gid) : null;

            // duyurunun açtığı öğeler: film, dizide (yalnızca yeni) bölümler
            var opens = item == null ? new HashSet<string>() : AnnounceScope.Files(AnnounceScope.Covered(a, item)).Select(i => i.Id.ToString("N")).ToHashSet();

            // artık herkesin kütüphanesinde: seçili kullanıcılara yapılan duyuruda da herkese haber ver
            foreach (var u in users.Where(u => item != null || a.VisibleTo(u.Id)))
            {
                var uid = u.Id.ToString("N");
                var dayHit = false;
                var add = item != null && !daySent.Contains(uid) && item.IsVisibleStandalone(u) && (a.VisibleTo(u.Id) || Wants(u, item));
                if (add && state.Sent.TryGetValue(uid, out var got) && got.Any(opens.Contains))
                {
                    daySent.Add(uid); // eklendiği an normal bildirimi gitmiş
                    continue;
                }

                foreach (var d in Devices(u.Id))
                {
                    var x = Texts[d.Lang];
                    var localNow = nowUtc.ToOffset(TimeSpan.FromMinutes(d.Tz));
                    var until = new DateTimeOffset(date.Value, TimeSpan.FromMinutes(d.Tz)).UtcDateTime; // "… günü yayında" o gün başlayınca anlamsız
                    Note? n = null;
                    var body = a.Title + (a.Note.Length > 0 ? " — " + a.Note : string.Empty);
                    if (item == null && !a.Announced && localNow.Date < date.Value)
                    {
                        var (cul, fmt) = DateFmt[d.Lang];
                        n = new Note(F(x["ann"], ("d", date.Value.ToString(fmt, new System.Globalization.CultureInfo(cul)))), body, "ann" + a.Id[..8]);
                    }
                    else if (item == null && a.DateChanged && localNow.Date < date.Value)
                    {
                        // tarih değişti: ertelendi ya da öne alındı
                        var (cul, fmt) = DateFmt[d.Lang];
                        var later = !DateTime.TryParse(a.PrevDate, System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.None, out var prev) || date.Value > prev;
                        n = new Note(F(x[later ? "annlater" : "annsooner"], ("d", date.Value.ToString(fmt, new System.Globalization.CultureInfo(cul)))), body, "ann" + a.Id[..8]);
                    }
                    else if (add && localNow.Hour >= 9)
                    {
                        n = new Note(x["annday"], body, "ann" + a.Id[..8], a.ItemId, a.Kind == "tv" ? "Series" : "Movie");
                        until = DateTime.UtcNow.AddHours(12);
                        dayHit = true;
                    }

                    if (n == null)
                    {
                        continue;
                    }

                    n = n with { Image = AnnouncementStore.Image(a, "w500"), Tmdb = a.TmdbId, Mt = a.Kind };
                    notes.Add((u.Id, d, n, until));
                }

                if (dayHit)
                {
                    daySent.Add(uid);
                    opened.Add(uid);
                }
            }

            // Önce "gönderildi" diye kaydet: kaydedilemiyorsa (disk dolu) aynı bildirim her dakika yeniden gitmesin.
            AnnouncementStore.Update(l =>
            {
                foreach (var x in l.Where(x => x.Id == a.Id))
                {
                    x.Announced = true;
                    x.DateChanged = x.DateChanged && x.Date != a.Date; // bu arada bir daha ertelendiyse o da duyurulsun
                    x.DaySent = daySent.ToList();
                }

                return 0;
            });
            notes.ForEach(n => Queue(state, n.User, n.Device, n.Note, n.Until));

            // sunucu gün boyu kapalı kalıp sonra açılırsa aynı yapım bir de "yeni eklendi" diye gitmesin
            foreach (var uid in opened)
            {
                state.Sent.TryGetValue(uid, out var old);
                state.Sent[uid] = (old ?? new List<string>()).Concat(opens).TakeLast(2000).ToList();
            }
        }
    }

    /// <summary>Duyuru kendisine yapılmamış kullanıcı: "yeni film / bölüm" bildirimi ayarı ve dizi takibi geçerlidir.</summary>
    private bool Wants(Jellyfin.Database.Implementations.Entities.User u, BaseItem item)
    {
        var cp = _prefs.ListCustomItemDisplayPreferences(u.Id, PrefsId, Client);
        return !(cp.TryGetValue(item is Series ? "p_pep" : "p_pmov", out var v) && v == "false")
            && (item is not Series || Followed(u, item.Id, new Dictionary<Guid, bool>()));
    }

    // ---------------- cihazlar ----------------
    public sealed record Device(string Key, string Cred, string Lang, int Tz);

    /// <summary>g_&lt;cihaz&gt; = "kimlik.anahtar|gün|dil"</summary>
    public List<Device> Devices(Guid userId)
    {
        var cp = _prefs.ListCustomItemDisplayPreferences(userId, PrefsId, Client);
        var list = new List<Device>();
        foreach (var (k, v) in cp)
        {
            if (!k.StartsWith("g_", StringComparison.Ordinal) || string.IsNullOrEmpty(v))
            {
                continue;
            }

            var p = v.Split('|');
            if (p[0].Length < 60 || p[0].Length > 80 || !p[0].Contains('.'))
            {
                continue;
            }

            var lang = p.Length > 2 && Texts.ContainsKey(p[2]) ? p[2] : "tr";
            var tz = p.Length > 3 && int.TryParse(p[3], out var t) && t is >= -840 and <= 840 ? t : 180;
            list.Add(new Device(k, p[0], lang, tz));
        }

        return list;
    }

    private void DropDevice(Guid userId, string key)
    {
        var cp = _prefs.ListCustomItemDisplayPreferences(userId, PrefsId, Client);
        if (cp.Remove(key))
        {
            _prefs.SetCustomItemDisplayPreferences(userId, PrefsId, Client, cp);
            _log.LogInformation(Dil.T("Poyraz Push: geçersiz cihaz kaydı silindi", "Poyraz Push: removed an invalid device record"));
        }
    }

    // ---------------- geçit ----------------
    public sealed record Note(string Title, string Body, string Thread, string? Item = null, string? Type = null, int? Season = null,
        string? Image = null, int? Tmdb = null, string? Mt = null);

    public async Task<HttpStatusCode> Send(string cred, Note n, CancellationToken ct)
    {
        // Geçit 2 KB'tan uzun gövdeyi kabul etmez: Türkçe ve Kiril harfler olduğu gibi yazılsın (kaçışlı yazım altı kat uzundu),
        // metin de geçidin göstereceği kadar olsun. Content-Length'li gövde: parça parça geleni de kabul etmez.
        var json = JsonSerializer.Serialize(new Dictionary<string, object?>
        {
            ["title"] = Cut(n.Title, 120),
            ["body"] = Cut(n.Body, 240),
            ["thread"] = n.Thread,
            ["item"] = n.Item,
            ["type"] = n.Type,
            ["season"] = n.Season,
            ["image"] = n.Image,
            ["tmdb"] = n.Tmdb,
            ["mt"] = n.Mt,
        }.Where(kv => kv.Value != null).ToDictionary(kv => kv.Key, kv => kv.Value), Relaxed);
        try
        {
            using var req = new HttpRequestMessage(HttpMethod.Post, GatewayUrl + "/v1/send");
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", cred);
            req.Content = new StringContent(json, Encoding.UTF8, "application/json");
            var c = _http.CreateClient();
            c.Timeout = TimeSpan.FromSeconds(20);
            using var r = await c.SendAsync(req, ct).ConfigureAwait(false);
            if (r.StatusCode != HttpStatusCode.OK)
            {
                _log.LogWarning(Dil.T("Poyraz Push: geçit {Code} döndü", "Poyraz Push: the gateway returned {Code}"), (int)r.StatusCode);
            }

            return r.StatusCode;
        }
        catch (Exception e) when (e is HttpRequestException or UriFormatException or FormatException or InvalidOperationException)
        {
            _log.LogWarning(Dil.T("Poyraz Push: geçide ulaşılamadı: {Msg}", "Poyraz Push: couldn't reach the gateway: {Msg}"), e.Message);
            return HttpStatusCode.BadGateway;
        }
        catch (TaskCanceledException) when (!ct.IsCancellationRequested)
        {
            return HttpStatusCode.GatewayTimeout;
        }
    }

    private static readonly JsonSerializerOptions Relaxed = new() { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    private static string Cut(string s, int max)
    {
        if (s.Length <= max)
        {
            return s;
        }

        var end = char.IsHighSurrogate(s[max - 2]) ? max - 2 : max - 1; // emojiyi ortadan bölme
        return s[..end].TrimEnd() + "…";
    }

    // ---------------- metinler ----------------
    public static readonly Dictionary<string, Dictionary<string, string>> Texts = new()
    {
        ["tr"] = new()
        {
            ["movie"] = "Yeni film eklendi. İzlemek için dokun.", ["movies"] = "{n} yeni film eklendi", ["more"] = "{names} ve daha fazlası",
            ["ep"] = "Yeni bölüm: {code} · {name}", ["ep0"] = "Yeni bölüm: {name}", ["season"] = "{s}. sezondan {n} yeni bölüm eklendi",
            ["eps"] = "{n} yeni bölüm eklendi", ["code"] = "S{s}:B{e}", ["show"] = "Dizi", ["newmovie"] = "Yeni film",
            ["test"] = "Poyraz Push çalışıyor", ["testb"] = "Yeni film ve bölümler artık kilit ekranına gelecek.",
            ["up"] = "{show} · Yakında", ["today"] = "Bugün {t}", ["tomorrow"] = "Yarın {t}",
            ["ann"] = "{d} günü yayında", ["annday"] = "Sunucuna eklendi",
            ["annlater"] = "{d} tarihine ertelendi", ["annsooner"] = "{d} tarihine öne alındı",
            ["dq"] = "İndirme isteği", ["dqmore"] = "{n} ve {c} içerik daha", ["dqopen"] = "açınca iner",
        },
        ["en"] = new()
        {
            ["movie"] = "New movie added. Tap to watch.", ["movies"] = "{n} new movies added", ["more"] = "{names} and more",
            ["ep"] = "New episode: {code} · {name}", ["ep0"] = "New episode: {name}", ["season"] = "{n} new episodes from season {s}",
            ["eps"] = "{n} new episodes added", ["code"] = "S{s}:E{e}", ["show"] = "Show", ["newmovie"] = "New movie",
            ["test"] = "Poyraz Push is working", ["testb"] = "New movies and episodes will now appear on your lock screen.",
            ["up"] = "{show} · Coming up", ["today"] = "Today {t}", ["tomorrow"] = "Tomorrow {t}",
            ["ann"] = "Coming {d}", ["annday"] = "Added to your server",
            ["annlater"] = "Postponed to {d}", ["annsooner"] = "Moved up to {d}",
            ["dq"] = "Download request", ["dqmore"] = "{n} and {c} more", ["dqopen"] = "downloads when you open the app",
        },
        ["de"] = new()
        {
            ["movie"] = "Neuer Film hinzugefügt. Zum Ansehen tippen.", ["movies"] = "{n} neue Filme hinzugefügt", ["more"] = "{names} und mehr",
            ["ep"] = "Neue Folge: {code} · {name}", ["ep0"] = "Neue Folge: {name}", ["season"] = "{n} neue Folgen aus Staffel {s}",
            ["eps"] = "{n} neue Folgen hinzugefügt", ["code"] = "S{s}:F{e}", ["show"] = "Serie", ["newmovie"] = "Neuer Film",
            ["test"] = "Poyraz Push funktioniert", ["testb"] = "Neue Filme und Folgen erscheinen jetzt im Sperrbildschirm.",
            ["up"] = "{show} · Demnächst", ["today"] = "Heute {t}", ["tomorrow"] = "Morgen {t}",
            ["ann"] = "Ab {d}", ["annday"] = "Auf deinem Server hinzugefügt",
            ["annlater"] = "Verschoben auf {d}", ["annsooner"] = "Vorgezogen auf {d}",
            ["dq"] = "Download-Anfrage", ["dqmore"] = "{n} und {c} weitere", ["dqopen"] = "lädt beim Öffnen der App",
        },
    };

    private static string F(string t, params (string K, object? V)[] a)
    {
        foreach (var (k, v) in a)
        {
            t = t.Replace("{" + k + "}", Convert.ToString(v, System.Globalization.CultureInfo.InvariantCulture), StringComparison.Ordinal);
        }

        return t;
    }

    private List<Note> Build(Jellyfin.Database.Implementations.Entities.User user, List<BaseItem> items, Dictionary<string, string?> cp, string lang, Dictionary<Guid, bool> cache)
    {
        var x = Texts[lang];
        var wantMov = !cp.TryGetValue("p_pmov", out var pm) || pm != "false";
        var wantEp = !cp.TryGetValue("p_pep", out var pe) || pe != "false";
        var outp = new List<Note>();

        var movies = items.OfType<Movie>().ToList();
        if (wantMov && movies.Count > 0)
        {
            if (movies.Count <= 3)
            {
                foreach (var m in movies)
                {
                    outp.Add(new Note(m.Name ?? x["newmovie"], x["movie"], "movies", m.Id.ToString("N"), "Movie"));
                }
            }
            else
            {
                var names = string.Join(", ", movies.Take(3).Select(m => m.Name));
                outp.Add(new Note(F(x["movies"], ("n", movies.Count)), F(x["more"], ("names", names)), "movies"));
            }
        }

        var eps = items.OfType<Episode>().Where(e => !e.SeriesId.Equals(Guid.Empty)).ToList();
        if (wantEp && eps.Count > 0)
        {
            foreach (var group in eps.GroupBy(e => e.SeriesId))
            {
                if (!Followed(user, group.Key, cache))
                {
                    continue;
                }

                var g = group.OrderBy(e => e.ParentIndexNumber ?? 0).ThenBy(e => e.IndexNumber ?? 0).ToList();
                var name = g[0].SeriesName ?? x["show"];
                var season = g[0].ParentIndexNumber;
                string body;
                if (g.Count == 1)
                {
                    var e = g[0];
                    body = e.ParentIndexNumber is int s && e.IndexNumber is int n
                        ? F(x["ep"], ("code", F(x["code"], ("s", s), ("e", n))), ("name", e.Name))
                        : F(x["ep0"], ("name", e.Name));
                }
                else
                {
                    var seasons = g.Where(e => e.ParentIndexNumber != null).Select(e => e.ParentIndexNumber!.Value).Distinct().ToList();
                    body = seasons.Count == 1 ? F(x["season"], ("s", seasons[0]), ("n", g.Count)) : F(x["eps"], ("n", g.Count));
                }

                outp.Add(new Note(name, body, group.Key.ToString("N")[..16], group.Key.ToString("N"), "Series", season));
            }
        }

        return outp;
    }

    // ---------------- yaklaşan bölümler (TVmaze) ----------------
    private sealed record NextEp(int Id, int? Season, int? Number, string? Name, DateTimeOffset Air, string? Network, int Show, string? ShowName);

    /// <summary>Yaklaşan bölümü aranacak dizi: kütüphaneden (JfId dolu) ya da Seerr isteğinden.</summary>
    private sealed record Cand(string Key, string? Name, string? Tvdb, string? Imdb, Guid? JfId);

    private readonly Dictionary<int, (DateTime At, NextEp? Ep)> _next = new();
    private DateTime _lastTvmaze = DateTime.MinValue;

    /// <summary>Takip edilen devam eden dizilerin sıradaki bölümü 24 saat içinde yayındaysa bir kez bildir.</summary>
    private async Task Upcoming(Jellyfin.Database.Implementations.Entities.User user, List<Device> devices, PushState state, CancellationToken ct)
    {
        var uid = user.Id.ToString("N");
        if (state.UpAt.TryGetValue(uid, out var at) && DateTime.UtcNow - at < TimeSpan.FromMinutes(30))
        {
            return;
        }

        state.UpAt[uid] = DateTime.UtcNow;
        _mazeCut = false;
        var cp = _prefs.ListCustomItemDisplayPreferences(user.Id, PrefsId, Client);
        if (cp.TryGetValue("p_pup", out var pu) && pu == "false")
        {
            return;
        }

        // adaylar: kütüphanede takip edilen diziler + kullanıcının Seerr'den istediği diziler (sunucuda olmasa da)
        var cands = new List<Cand>();
        var series = _library.GetItemList(new InternalItemsQuery(user)
        {
            IncludeItemTypes = new[] { BaseItemKind.Series },
            Recursive = true,
        }).OfType<Series>().Where(s => s.Status != MediaBrowser.Model.Entities.SeriesStatus.Ended).ToList();
        var cache = new Dictionary<Guid, bool>();
        foreach (var s in series)
        {
            if (Followed(user, s.Id, cache))
            {
                s.ProviderIds.TryGetValue("Tvdb", out var tvdb);
                s.ProviderIds.TryGetValue("Imdb", out var imdb);
                cands.Add(new Cand(s.Id.ToString("N"), s.Name, tvdb, imdb, s.Id));
            }
        }

        foreach (var r in await SeerrShows(user.Id, state, ct).ConfigureAwait(false))
        {
            cands.Add(r);
        }

        var now = DateTimeOffset.UtcNow;
        var seen = new HashSet<int>();
        foreach (var c in cands)
        {
            ct.ThrowIfCancellationRequested();
            var ep = await NextEpisode(c.Key, c.Tvdb, c.Imdb, state, ct).ConfigureAwait(false);
            if (ep == null || !seen.Add(ep.Show) || ep.Air <= now || ep.Air > now.AddHours(24))
            {
                continue;
            }

            var key = uid + ":" + ep.Id;
            if (state.UpSent.Contains(key))
            {
                continue;
            }

            state.UpSent.Add(key);
            if (state.UpSent.Count > 3000)
            {
                state.UpSent.RemoveRange(0, state.UpSent.Count - 3000);
            }

            foreach (var d in devices)
            {
                var x = Texts[d.Lang];
                var local = ep.Air.ToOffset(TimeSpan.FromMinutes(d.Tz));
                var today = now.ToOffset(TimeSpan.FromMinutes(d.Tz)).Date;
                var when = F(local.Date == today ? x["today"] : x["tomorrow"], ("t", local.ToString("HH:mm", System.Globalization.CultureInfo.InvariantCulture)));
                var parts = new List<string> { when };
                if (!string.IsNullOrWhiteSpace(ep.Network))
                {
                    parts.Add(ep.Network!);
                }

                var code = ep.Season is int sn && ep.Number is int en ? F(x["code"], ("s", sn), ("e", en)) : null;
                var tail = string.Join(" · ", new[] { code, ep.Name }.Where(v => !string.IsNullOrWhiteSpace(v)));
                var body = string.Join(" · ", parts) + (tail.Length > 0 ? " — " + tail : string.Empty);
                var name = !string.IsNullOrWhiteSpace(c.Name) ? c.Name : ep.ShowName ?? x["show"];
                var note = c.JfId is Guid jf
                    ? new Note(F(x["up"], ("show", name)), body, jf.ToString("N")[..16], jf.ToString("N"), "Series", ep.Season)
                    : new Note(F(x["up"], ("show", name)), body, "tvmaze" + ep.Show);

                // "Bugün / Yarın 21:00": bekleyen bildirim gece yarısını ya da yayın saatini geçerse yanlış olur
                var midnight = new DateTimeOffset(today.AddDays(1), local.Offset);
                var until = (ep.Air < midnight ? ep.Air : midnight).UtcDateTime;
                Queue(state, user.Id, d, note, until);
            }

            _log.LogInformation(Dil.T("Poyraz Push: {User} için yaklaşan bölüm bildirildi", "Poyraz Push: {User} was notified of an upcoming episode"), user.Username);
        }

        if (_mazeCut)
        {
            state.UpAt.Remove(uid); // bu turun payı bitti: sonraki turda kaldığı yerden (bakılanlar bellekte)
        }
    }

    /// <summary>TVmaze'den dizinin sıradaki bölümü (6 saat önbellek; TVmaze sınırı için istekler arası bekleme).</summary>
    private async Task<NextEp?> NextEpisode(string sid, string? tvdb, string? imdb, PushState state, CancellationToken ct)
    {
        if (!state.Tvmaze.TryGetValue(sid, out var tv))
        {
            if (state.TvmazeMiss.TryGetValue(sid, out var miss) && DateTime.UtcNow - miss < TimeSpan.FromDays(7))
            {
                return null;
            }

            // Kimliği henüz gelmemiş yeni dizi "bulunamadı" diye kaydedilmez; TVmaze'de olmayan da haftada bir yeniden aranır.
            var asked = 0;
            foreach (var (k, v) in new[] { ("thetvdb", tvdb), ("imdb", imdb) }.Where(q => !string.IsNullOrEmpty(q.Item2)))
            {
                using var doc = await Tvmaze($"https://api.tvmaze.com/lookup/shows?{k}={Uri.EscapeDataString(v!)}", ct).ConfigureAwait(false);
                if (doc != null && doc.RootElement.TryGetProperty("id", out var id) && id.TryGetInt32(out tv) && tv > 0)
                {
                    break;
                }

                tv = 0;
                if (!_lookupMiss)
                {
                    return null; // ağ hatası: sonra yeniden dene
                }

                asked++;
            }

            if (tv == 0)
            {
                if (asked > 0)
                {
                    state.TvmazeMiss[sid] = DateTime.UtcNow;
                }

                return null;
            }

            state.Tvmaze[sid] = tv;
            state.TvmazeMiss.Remove(sid);
        }

        if (_next.TryGetValue(tv, out var c) && DateTime.UtcNow - c.At < TimeSpan.FromHours(6))
        {
            return c.Ep;
        }

        NextEp? ep = null;
        using (var doc = await Tvmaze($"https://api.tvmaze.com/shows/{tv}?embed=nextepisode", ct).ConfigureAwait(false))
        {
            if (doc == null)
            {
                return null;
            }

            var r = doc.RootElement;
            string? network = null;
            if (r.TryGetProperty("webChannel", out var wc) && wc.ValueKind == JsonValueKind.Object && wc.TryGetProperty("name", out var wn))
            {
                network = wn.GetString();
            }
            else if (r.TryGetProperty("network", out var nw) && nw.ValueKind == JsonValueKind.Object && nw.TryGetProperty("name", out var nn))
            {
                network = nn.GetString();
            }

            if (r.TryGetProperty("_embedded", out var em) && em.TryGetProperty("nextepisode", out var ne)
                && ne.TryGetProperty("airstamp", out var st) && st.ValueKind == JsonValueKind.String
                && DateTimeOffset.TryParse(st.GetString(), System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.AssumeUniversal, out var air)
                && ne.TryGetProperty("id", out var eid) && eid.TryGetInt32(out var epId))
            {
                int? Int(string k) => ne.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.Number && v.TryGetInt32(out var i) ? i : null;
                var name = ne.TryGetProperty("name", out var en) && en.ValueKind == JsonValueKind.String ? en.GetString() : null;
                var showName = r.TryGetProperty("name", out var sn) && sn.ValueKind == JsonValueKind.String ? sn.GetString() : null;
                ep = new NextEp(epId, Int("season"), Int("number"), name, air, network, tv, showName);
            }
        }

        _next[tv] = (DateTime.UtcNow, ep);
        return ep;
    }

    // ---------------- Seerr: kullanıcının istediği diziler ----------------
    private Dictionary<string, int>? _seerrUsers;
    private DateTime _seerrUsersAt = DateTime.MinValue;

    private static string SeerrUrl => (Plugin.Instance?.Configuration.SeerrUrl ?? string.Empty).Trim().TrimEnd('/');

    private static string SeerrKey => (Plugin.Instance?.Configuration.SeerrApiKey ?? string.Empty).Trim();

    private DateTime _seerrSkip = DateTime.MinValue;

    private async Task<JsonDocument?> Seerr(string path, CancellationToken ct)
    {
        if (DateTime.UtcNow < _seerrSkip)
        {
            return null;
        }

        try
        {
            using var req = new HttpRequestMessage(HttpMethod.Get, SeerrUrl + path);
            req.Headers.Add("X-Api-Key", SeerrKey);
            var c = _http.CreateClient();
            c.Timeout = TimeSpan.FromSeconds(15);
            using var r = await c.SendAsync(req, ct).ConfigureAwait(false);
            if (!r.IsSuccessStatusCode)
            {
                _log.LogWarning(Dil.T("Poyraz Push: Seerr {Code} döndü ({Path})", "Poyraz Push: Seerr returned {Code} ({Path})"), (int)r.StatusCode, path.Split('?')[0]);
                return null;
            }

            return JsonDocument.Parse(await r.Content.ReadAsStringAsync(ct).ConfigureAwait(false));
        }
        catch (Exception e) when (e is HttpRequestException or JsonException or UriFormatException or InvalidOperationException or FormatException
            || (e is TaskCanceledException && !ct.IsCancellationRequested))
        {
            _seerrSkip = DateTime.UtcNow.AddMinutes(10); // kapalıyken her kullanıcı için 15 saniye beklenmesin
            _log.LogWarning(Dil.T("Poyraz Push: Seerr'e ulaşılamadı: {Msg}", "Poyraz Push: couldn't reach Seerr: {Msg}"), e.Message);
            return null;
        }
    }

    /// <summary>Bu Jellyfin kullanıcısının Seerr'den istediği (reddedilmemiş) diziler.</summary>
    private async Task<List<Cand>> SeerrShows(Guid jfUser, PushState state, CancellationToken ct)
    {
        var outp = new List<Cand>();
        if (!SeerrUrl.StartsWith("http", StringComparison.OrdinalIgnoreCase) || SeerrKey.Length == 0)
        {
            return outp;
        }

        // Jellyfin kullanıcısı → Seerr kullanıcısı (saatte bir)
        if (_seerrUsers == null || DateTime.UtcNow - _seerrUsersAt > TimeSpan.FromHours(1))
        {
            using var doc = await Seerr("/api/v1/user?take=1000", ct).ConfigureAwait(false);
            if (doc != null && doc.RootElement.TryGetProperty("results", out var res))
            {
                var map = new Dictionary<string, int>();
                foreach (var u in res.EnumerateArray())
                {
                    if (u.TryGetProperty("jellyfinUserId", out var j) && j.ValueKind == JsonValueKind.String
                        && u.TryGetProperty("id", out var id) && id.TryGetInt32(out var sid))
                    {
                        map[(j.GetString() ?? string.Empty).Replace("-", string.Empty, StringComparison.Ordinal).ToLowerInvariant()] = sid;
                    }
                }

                _seerrUsers = map;
                _seerrUsersAt = DateTime.UtcNow;
            }
        }

        if (_seerrUsers == null || !_seerrUsers.TryGetValue(jfUser.ToString("N"), out var seerrId))
        {
            return outp;
        }

        using var reqs = await Seerr($"/api/v1/request?take=200&skip=0&filter=all&sort=added&requestedBy={seerrId}", ct).ConfigureAwait(false);
        if (reqs == null || !reqs.RootElement.TryGetProperty("results", out var list))
        {
            return outp;
        }

        foreach (var r in list.EnumerateArray())
        {
            if (!r.TryGetProperty("type", out var t) || t.GetString() != "tv")
            {
                continue;
            }

            if (r.TryGetProperty("status", out var st) && st.TryGetInt32(out var sv) && sv == 3)
            {
                continue; // reddedilmiş istek
            }

            if (!r.TryGetProperty("media", out var m) || !m.TryGetProperty("tmdbId", out var tm) || !tm.TryGetInt32(out var tmdb))
            {
                continue;
            }

            string? tvdb = m.TryGetProperty("tvdbId", out var tv) && tv.ValueKind == JsonValueKind.Number ? tv.GetInt32().ToString(System.Globalization.CultureInfo.InvariantCulture) : null;
            string? imdb = m.TryGetProperty("imdbId", out var im) && im.ValueKind == JsonValueKind.String ? im.GetString() : null;
            var key = "tmdb" + tmdb;
            if (tvdb == null && imdb == null && !state.Tvmaze.ContainsKey(key))
            {
                if (state.TvmazeMiss.TryGetValue(key, out var miss) && DateTime.UtcNow - miss < TimeSpan.FromDays(7))
                {
                    continue;
                }

                // istekte TVDB yoksa dizinin kendi sayfasından al
                using var d = await Seerr($"/api/v1/tv/{tmdb}", ct).ConfigureAwait(false);
                if (d != null && d.RootElement.TryGetProperty("externalIds", out var ex))
                {
                    tvdb = ex.TryGetProperty("tvdbId", out var a) && a.ValueKind == JsonValueKind.Number ? a.GetInt32().ToString(System.Globalization.CultureInfo.InvariantCulture) : null;
                    imdb = ex.TryGetProperty("imdbId", out var b) && b.ValueKind == JsonValueKind.String ? b.GetString() : null;
                    if (tvdb == null && string.IsNullOrEmpty(imdb))
                    {
                        state.TvmazeMiss[key] = DateTime.UtcNow;
                    }
                }
            }

            outp.Add(new Cand(key, null, tvdb, imdb, null));
        }

        return outp;
    }

    private bool _lookupMiss;

    /// <summary>Bir turda en fazla 40 TVmaze isteği (yaklaşık yarım dakika): yeni eklenenlerin bildirimi arkada beklemesin.</summary>
    private int _mazeLeft;
    private bool _mazeCut;

    /// <summary>TVmaze isteği: 404 → null ve _lookupMiss=true; ağ hatası ya da turun payı bitti → null ve _lookupMiss=false.</summary>
    private async Task<JsonDocument?> Tvmaze(string url, CancellationToken ct)
    {
        _lookupMiss = false;
        if (_mazeLeft <= 0)
        {
            _mazeCut |= _mazeLeft == 0;
            return null;
        }

        _mazeLeft--;

        // TVmaze: 10 saniyede 20 istek; araya pay bırak
        var wait = TimeSpan.FromMilliseconds(700) - (DateTime.UtcNow - _lastTvmaze);
        if (wait > TimeSpan.Zero)
        {
            await Task.Delay(wait, ct).ConfigureAwait(false);
        }

        _lastTvmaze = DateTime.UtcNow;
        try
        {
            var c = _http.CreateClient();
            c.Timeout = TimeSpan.FromSeconds(15);
            using var r = await c.GetAsync(url, ct).ConfigureAwait(false);
            if (r.StatusCode == HttpStatusCode.NotFound)
            {
                _lookupMiss = true;
                return null;
            }

            if (!r.IsSuccessStatusCode)
            {
                return null;
            }

            return JsonDocument.Parse(await r.Content.ReadAsStringAsync(ct).ConfigureAwait(false));
        }
        catch (Exception e) when (e is HttpRequestException or JsonException || (e is TaskCanceledException && !ct.IsCancellationRequested))
        {
            _mazeLeft = -1; // ulaşılamıyor: her dizi için 15 saniye bekleme, yarım saat sonra yeniden dene
            return null;
        }
    }

    /// <summary>Favoride ya da en az bir bölümü izlenmiş dizi = takip ediliyor.</summary>
    private bool Followed(Jellyfin.Database.Implementations.Entities.User user, Guid seriesId, Dictionary<Guid, bool> cache)
    {
        if (cache.TryGetValue(seriesId, out var ok))
        {
            return ok;
        }

        ok = false;
        var series = _library.GetItemById(seriesId);
        if (series != null)
        {
            var ud = _userData.GetUserData(user, series);
            ok = ud != null && (ud.IsFavorite || ud.Played || ud.PlaybackPositionTicks > 0);
            if (!ok)
            {
                ok = _library.GetItemList(new InternalItemsQuery(user)
                {
                    AncestorIds = new[] { seriesId },
                    IncludeItemTypes = new[] { BaseItemKind.Episode },
                    IsPlayed = true,
                    Recursive = true,
                    Limit = 1,
                }).Count > 0;
            }
        }

        cache[seriesId] = ok;
        return ok;
    }

    /// <summary>Yönetici sayfasındaki "Deneme bildirimi": bu kullanıcının bütün cihazlarına.</summary>
    public async Task<(int Devices, int Sent)> Test(Guid userId, CancellationToken ct)
    {
        var devices = Devices(userId);
        var sent = 0;
        foreach (var d in devices)
        {
            var x = Texts[d.Lang];
            var r = await Send(d.Cred, new Note(x["test"], x["testb"], "test"), ct).ConfigureAwait(false);
            if (r == HttpStatusCode.OK)
            {
                sent++;
            }
            else if (r is HttpStatusCode.Gone or HttpStatusCode.Unauthorized)
            {
                DropDevice(userId, d.Key);
            }
        }

        return (devices.Count, sent);
    }

    /// <summary>
    /// Bu kullanıcının bütün cihaz kayıtlarını sil (eski kurulumlardan kalanlar bildirimi iki kez getirebilir):
    /// geçitteki kayıtlar da silinir. Telefon, Poyraz Player bir kez açılınca kendiliğinden yeniden kaydolur.
    /// </summary>
    public async Task<int> Reset(Guid userId, CancellationToken ct)
    {
        var devices = Devices(userId);
        foreach (var d in devices)
        {
            try
            {
                using var req = new HttpRequestMessage(HttpMethod.Delete, GatewayUrl + "/v1/devices");
                req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", d.Cred);
                var c = _http.CreateClient();
                c.Timeout = TimeSpan.FromSeconds(10);
                using var r = await c.SendAsync(req, ct).ConfigureAwait(false);
            }
            catch (Exception e) when (e is HttpRequestException or TaskCanceledException or UriFormatException or FormatException)
            {
                // geçitte kalan kayıt kendiliğinden eskiyip silinir
            }
        }

        var cp = _prefs.ListCustomItemDisplayPreferences(userId, PrefsId, Client);
        foreach (var d in devices)
        {
            cp.Remove(d.Key);
        }

        _prefs.SetCustomItemDisplayPreferences(userId, PrefsId, Client, cp);
        _log.LogInformation(Dil.T("Poyraz Push: {N} cihaz kaydı sıfırlandı", "Poyraz Push: device records reset: {N}"), devices.Count);
        return devices.Count;
    }

    /// <summary>Kullanıcı başına kayıtlı cihaz sayısı (durum sayfası).</summary>
    public IEnumerable<object> Status()
    {
        return _users.GetUsers().Select(u => new { UserId = u.Id, User = u.Username, Devices = Devices(u.Id).Count }).Where(s => s.Devices > 0).ToList();
    }

    // ---------------- durum ----------------
    public sealed class PushState
    {
        public DateTime? Since { get; set; }

        public Dictionary<string, List<string>> Sent { get; set; } = new();

        /// <summary>Eklenmiş, henüz bildirilmemiş öğeler (sunucu yeniden başlarsa unutulmasın).</summary>
        public Dictionary<string, DateTime> Added { get; set; } = new();

        /// <summary>Geçide ulaşılamadığı için bekleyen bildirimler.</summary>
        public List<Pending> Outbox { get; set; } = new();

        /// <summary>Jellyfin dizi kimliği → TVmaze dizi kimliği.</summary>
        public Dictionary<string, int> Tvmaze { get; set; } = new();

        /// <summary>TVmaze'de bulunamayan diziler ve arandıkları zaman.</summary>
        public Dictionary<string, DateTime> TvmazeMiss { get; set; } = new();

        /// <summary>Kullanıcı başına son yaklaşan bölüm taraması.</summary>
        public Dictionary<string, DateTime> UpAt { get; set; } = new();

        /// <summary>Bildirilen yaklaşan bölümler: "kullanıcı:tvmazeBölüm".</summary>
        public List<string> UpSent { get; set; } = new();

        /// <summary>Haber verilmiş başka-cihaza-indirme istekleri (cihaz:öğe)</summary>
        public List<string> DqSent { get; set; } = new();
    }

    public sealed class Pending
    {
        public string User { get; set; } = string.Empty;

        /// <summary>Cihaz kaydının adı (g_…); anahtar burada tutulmaz.</summary>
        public string Key { get; set; } = string.Empty;

        public Note Note { get; set; } = new(string.Empty, string.Empty, string.Empty);

        public DateTime Until { get; set; }

        public DateTime Next { get; set; }

        public int Tries { get; set; }
    }

    private PushState LoadState()
    {
        var s = new PushState();
        try
        {
            if (File.Exists(StatePath))
            {
                s = JsonSerializer.Deserialize<PushState>(File.ReadAllText(StatePath)) ?? s;
            }
        }
        catch (Exception e) when (e is IOException or JsonException or UnauthorizedAccessException)
        {
            _log.LogWarning(Dil.T("Poyraz Push durumu okunamadı: {Msg}", "Poyraz Push: couldn't read its state: {Msg}"), e.Message);
        }

        // eski sürüm kimliği gelmemiş dizileri de "0: bulunamadı" diye kalıcı yazıyordu
        foreach (var k in s.Tvmaze.Where(kv => kv.Value == 0).Select(kv => kv.Key).ToList())
        {
            s.Tvmaze.Remove(k);
        }

        foreach (var (k, at) in s.Added)
        {
            _added.TryAdd(k, at);
        }

        return s;
    }

    private void SaveState(PushState s)
    {
        s.Added = _added.ToDictionary(kv => kv.Key, kv => kv.Value);
        Directory.CreateDirectory(Path.GetDirectoryName(StatePath)!);
        var tmp = StatePath + ".tmp";
        File.WriteAllText(tmp, JsonSerializer.Serialize(s, Relaxed));
        File.Move(tmp, StatePath, true);
    }

    /// <summary>Jellyfin'in DisplayPreferences kimliği: dizenin UTF-16 MD5'i (GetMD5 ile aynı).</summary>
    private static Guid Md5Guid(string s) => new(MD5.HashData(Encoding.Unicode.GetBytes(s)));
}
