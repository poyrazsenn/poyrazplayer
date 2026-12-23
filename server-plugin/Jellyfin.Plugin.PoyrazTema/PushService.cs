using System.Net;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text;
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
/// Kilit ekranı bildirimleri. Her dakika yeni eklenen film ve bölümlere bakar; her kullanıcı için
/// yalnızca erişebildiği öğeleri ve takip ettiği dizileri (favori ya da en az bir bölümü izlenmiş)
/// Poyraz Push geçidine yollar. Geçit Apple'a iletir.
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
        catch (Exception e) when (e is HttpRequestException or JsonException or TaskCanceledException)
        {
            _log.LogDebug("Poyraz Push: uzaktan ayar okunamadı: {Msg}", e.Message);
        }
    }

    private static bool Enabled => (Plugin.Instance?.Configuration.Push ?? true) && GatewayUrl.Length > 0;

    private static string StatePath => Path.Combine(Plugin.Instance!.DataFolderPath, "push-state.json");

    protected override async Task ExecuteAsync(CancellationToken stop)
    {
        try
        {
            await Task.Delay(TimeSpan.FromSeconds(60), stop).ConfigureAwait(false);
        }
        catch (OperationCanceledException)
        {
            return;
        }

        var state = LoadState();
        while (!stop.IsCancellationRequested)
        {
            await RefreshRemote(stop).ConfigureAwait(false);
            if (Enabled)
            {
                try
                {
                    await Tick(state, stop).ConfigureAwait(false);
                    SaveState(state);
                }
                catch (Exception e) when (e is not OperationCanceledException)
                {
                    _log.LogWarning("Poyraz Push: {Msg}", e.Message);
                }
            }

            try
            {
                await Task.Delay(TimeSpan.FromSeconds(60), stop).ConfigureAwait(false);
            }
            catch (OperationCanceledException)
            {
                return;
            }
        }
    }

    // ---------------- döngü ----------------
    private async Task Tick(PushState state, CancellationToken ct)
    {
        var now = DateTime.UtcNow;
        if (state.Since == null)
        {
            // ilk çalışma: geçmişi bildirme
            state.Since = now;
            _log.LogInformation("Poyraz Push açık; bundan sonra eklenenler bildirilecek");
            return;
        }

        // tarama bir dakikaya yayılabilir: 10 dk geriye bak, gönderilenleri hatırla
        var start = state.Since.Value < now.AddMinutes(-10) ? state.Since.Value : now.AddMinutes(-10);
        foreach (var user in _users.GetUsers().ToList())
        {
            ct.ThrowIfCancellationRequested();
            if (user.HasPermission(PermissionKind.IsDisabled))
            {
                continue;
            }

            var devices = Devices(user.Id);
            if (devices.Count == 0)
            {
                continue;
            }

            // kullanıcının erişebildiği yeni öğeler
            var items = _library.GetItemList(new InternalItemsQuery(user)
            {
                IncludeItemTypes = new[] { BaseItemKind.Movie, BaseItemKind.Episode },
                MinDateCreated = start,
                Recursive = true,
                IsVirtualItem = false,
                Limit = 300,
            });

            state.Sent.TryGetValue(user.Id.ToString("N"), out var doneList);
            var done = new HashSet<string>(doneList ?? new List<string>());
            // duyuru gününe kadar kilitli yapım: kilit oturmadan önceki birkaç saniyede bile "eklendi" denmesin
            var fresh = items.Where(i => !done.Contains(i.Id.ToString("N")) && !AnnounceLock.IsHeld(i) && !AnnounceLock.IsDue(i)).OrderBy(i => i.DateCreated).ToList();
            await Upcoming(user, devices, state, ct).ConfigureAwait(false);
            await DownloadRequests(user, devices, state, ct).ConfigureAwait(false);
            if (fresh.Count == 0)
            {
                continue;
            }

            var cp = _prefs.ListCustomItemDisplayPreferences(user.Id, PrefsId, Client);
            var followCache = new Dictionary<Guid, bool>();
            foreach (var lang in devices.Select(d => d.Lang).Distinct())
            {
                foreach (var n in Build(user, fresh, cp, lang, followCache))
                {
                    foreach (var d in devices.Where(d => d.Lang == lang).ToList())
                    {
                        var res = await Send(d.Cred, n, ct).ConfigureAwait(false);
                        if (res is HttpStatusCode.Gone or HttpStatusCode.Unauthorized)
                        {
                            DropDevice(user.Id, d.Key);
                            devices.Remove(d);
                        }
                        else if (res != HttpStatusCode.OK)
                        {
                            _log.LogWarning("Poyraz Push: {User} → {Code}", user.Username, (int)res);
                        }
                    }
                }
            }

            state.Sent[user.Id.ToString("N")] = done.Concat(fresh.Select(i => i.Id.ToString("N"))).TakeLast(2000).ToList();
            _log.LogInformation("Poyraz Push: {User} için {N} yeni öğe işlendi", user.Username, fresh.Count);
        }

        await Announce(state, ct).ConfigureAwait(false);
        state.Since = now;
    }

    // ---------------- başka cihazdan gönderilen indirmeler ----------------

    /// <summary>
    /// Uygulama bir öğeyi başka cihaza indirmek için onun dq_&lt;cihaz&gt; sırasına yazar; o cihaza
    /// "indirme isteği" bildirimi gider. Cihaz uygulama açılınca sırayı alır ve indirir.
    /// </summary>
    private async Task DownloadRequests(Jellyfin.Database.Implementations.Entities.User user, List<Device> devices, PushState state, CancellationToken ct)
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
            var res = await Send(d.Cred, new Note(x["dq"], body + " · " + x["dqopen"], "dq" + dev), ct).ConfigureAwait(false);
            if (res is HttpStatusCode.Gone or HttpStatusCode.Unauthorized)
            {
                DropDevice(user.Id, d.Key);
                continue;
            }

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

    private async Task Announce(PushState state, CancellationToken ct)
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
            ct.ThrowIfCancellationRequested();
            var date = a.DateValue;

            // kapatma (yapım geldi / süresi geçti) ve kilit: AnnounceLock
            if (date == null)
            {
                continue;
            }

            var announced = a.Announced;
            var daySent = new HashSet<string>(a.DaySent);

            // yapım sunucuda ve günü geldi: "Sunucuna eklendi". Dosya henüz yoksa o gün bildirim gitmez, eklenince gider.
            var item = a.ItemId.Length > 0 && Guid.TryParse(a.ItemId, out var gid) ? _library.GetItemById(gid) : null;

            // artık herkesin kütüphanesinde: seçili kullanıcılara yapılan duyuruda da herkese haber ver
            foreach (var u in users.Where(u => item != null || a.VisibleTo(u.Id)))
            {
                var uid = u.Id.ToString("N");
                var dayHit = false;
                var add = item != null && !daySent.Contains(uid) && CanSee(u, item) && (a.VisibleTo(u.Id) || Wants(u, item));
                if (add && state.Sent.TryGetValue(uid, out var got) && got.Contains(a.ItemId))
                {
                    daySent.Add(uid); // eklendiği an normal bildirimi gitmiş
                    continue;
                }

                foreach (var d in Devices(u.Id))
                {
                    var x = Texts[d.Lang];
                    var localNow = nowUtc.ToOffset(TimeSpan.FromMinutes(d.Tz));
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
                        dayHit = true;
                    }

                    if (n == null)
                    {
                        continue;
                    }

                    n = n with { Image = AnnouncementStore.Image(a, "w500"), Tmdb = a.TmdbId, Mt = a.Kind };
                    var res = await Send(d.Cred, n, ct).ConfigureAwait(false);
                    if (res is HttpStatusCode.Gone or HttpStatusCode.Unauthorized)
                    {
                        DropDevice(u.Id, d.Key);
                    }
                }

                if (dayHit)
                {
                    daySent.Add(uid);

                    // sunucu gün boyu kapalı kalıp sonra açılırsa aynı yapım bir de "yeni eklendi" diye gitmesin
                    var ids = new List<string> { a.ItemId };
                    if (item is Series s)
                    {
                        ids.AddRange(s.GetRecursiveChildren(c => c is Episode).Select(c => c.Id.ToString("N")));
                    }

                    state.Sent.TryGetValue(uid, out var old);
                    state.Sent[uid] = (old ?? new List<string>()).Concat(ids).TakeLast(2000).ToList();
                }
            }

            announced = true;
            AnnouncementStore.Update(l =>
            {
                l.Where(x => x.Id == a.Id).ToList().ForEach(x =>
                {
                    x.Announced = announced;
                    x.DateChanged = false;
                    x.DaySent = daySent.ToList();
                });
                return true;
            });
        }

    }

    /// <summary>Kullanıcı bu yapımı kütüphanesinde görebiliyor mu (kütüphane izni, yaş sınırı, engellenen etiket).</summary>
    private bool CanSee(Jellyfin.Database.Implementations.Entities.User u, BaseItem item) =>
        _library.GetItemList(new InternalItemsQuery(u) { ItemIds = new[] { item.Id }, Recursive = true, Limit = 1 }).Count > 0;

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
            _log.LogInformation("Poyraz Push: geçersiz cihaz kaydı silindi");
        }
    }

    // ---------------- geçit ----------------
    public sealed record Note(string Title, string Body, string Thread, string? Item = null, string? Type = null, int? Season = null,
        string? Image = null, int? Tmdb = null, string? Mt = null);

    public async Task<HttpStatusCode> Send(string cred, Note n, CancellationToken ct)
    {
        using var req = new HttpRequestMessage(HttpMethod.Post, GatewayUrl + "/v1/send");
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", cred);
        // Content-Length'li gövde (geçit parça parça gelen gövdeyi kabul etmez)
        var json = JsonSerializer.Serialize(new Dictionary<string, object?>
        {
            ["title"] = n.Title,
            ["body"] = n.Body,
            ["thread"] = n.Thread,
            ["item"] = n.Item,
            ["type"] = n.Type,
            ["season"] = n.Season,
            ["image"] = n.Image,
            ["tmdb"] = n.Tmdb,
            ["mt"] = n.Mt,
        });
        req.Content = new StringContent(json, Encoding.UTF8, "application/json");
        try
        {
            var c = _http.CreateClient();
            c.Timeout = TimeSpan.FromSeconds(20);
            using var r = await c.SendAsync(req, ct).ConfigureAwait(false);
            if (r.StatusCode != HttpStatusCode.OK)
            {
                _log.LogWarning("Poyraz Push: geçit {Code} döndü", (int)r.StatusCode);
            }

            return r.StatusCode;
        }
        catch (HttpRequestException e)
        {
            _log.LogWarning("Poyraz Push: geçide ulaşılamadı: {Msg}", e.Message);
            return HttpStatusCode.BadGateway;
        }
        catch (TaskCanceledException) when (!ct.IsCancellationRequested)
        {
            return HttpStatusCode.GatewayTimeout;
        }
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

            foreach (var d in devices.ToList())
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
                var res = await Send(d.Cred, note, ct).ConfigureAwait(false);
                if (res is HttpStatusCode.Gone or HttpStatusCode.Unauthorized)
                {
                    DropDevice(user.Id, d.Key);
                    devices.Remove(d);
                }
            }

            _log.LogInformation("Poyraz Push: {User} için yaklaşan bölüm bildirildi", user.Username);
        }
    }

    /// <summary>TVmaze'den dizinin sıradaki bölümü (6 saat önbellek; TVmaze sınırı için istekler arası bekleme).</summary>
    private async Task<NextEp?> NextEpisode(string sid, string? tvdb, string? imdb, PushState state, CancellationToken ct)
    {
        if (!state.Tvmaze.TryGetValue(sid, out var tv))
        {
            tv = 0;
            string? q = null;
            if (!string.IsNullOrEmpty(tvdb))
            {
                q = "thetvdb=" + Uri.EscapeDataString(tvdb);
            }
            else if (!string.IsNullOrEmpty(imdb))
            {
                q = "imdb=" + Uri.EscapeDataString(imdb);
            }

            if (q != null)
            {
                using var doc = await Tvmaze("https://api.tvmaze.com/lookup/shows?" + q, ct).ConfigureAwait(false);
                if (doc != null && doc.RootElement.TryGetProperty("id", out var id) && id.TryGetInt32(out var v))
                {
                    tv = v;
                }
                else if (doc == null && !_lookupMiss)
                {
                    return null; // ağ hatası: bulunamadı diye kaydetme, sonra yeniden dene
                }
            }

            state.Tvmaze[sid] = tv;
        }

        if (tv == 0)
        {
            return null;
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

    private async Task<JsonDocument?> Seerr(string path, CancellationToken ct)
    {
        try
        {
            using var req = new HttpRequestMessage(HttpMethod.Get, SeerrUrl + path);
            req.Headers.Add("X-Api-Key", SeerrKey);
            var c = _http.CreateClient();
            c.Timeout = TimeSpan.FromSeconds(15);
            using var r = await c.SendAsync(req, ct).ConfigureAwait(false);
            if (!r.IsSuccessStatusCode)
            {
                _log.LogWarning("Poyraz Push: Seerr {Code} döndü ({Path})", (int)r.StatusCode, path.Split('?')[0]);
                return null;
            }

            return JsonDocument.Parse(await r.Content.ReadAsStringAsync(ct).ConfigureAwait(false));
        }
        catch (Exception e) when (e is HttpRequestException or JsonException or TaskCanceledException or UriFormatException or InvalidOperationException)
        {
            _log.LogWarning("Poyraz Push: Seerr'e ulaşılamadı: {Msg}", e.Message);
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
                // istekte TVDB yoksa dizinin kendi sayfasından al
                using var d = await Seerr($"/api/v1/tv/{tmdb}", ct).ConfigureAwait(false);
                if (d != null && d.RootElement.TryGetProperty("externalIds", out var ex))
                {
                    tvdb = ex.TryGetProperty("tvdbId", out var a) && a.ValueKind == JsonValueKind.Number ? a.GetInt32().ToString(System.Globalization.CultureInfo.InvariantCulture) : null;
                    imdb = ex.TryGetProperty("imdbId", out var b) && b.ValueKind == JsonValueKind.String ? b.GetString() : null;
                }
            }

            outp.Add(new Cand(key, null, tvdb, imdb, null));
        }

        return outp;
    }

    private bool _lookupMiss;

    /// <summary>TVmaze isteği: 404 → null ve _lookupMiss=true; ağ hatası → null ve _lookupMiss=false.</summary>
    private async Task<JsonDocument?> Tvmaze(string url, CancellationToken ct)
    {
        // TVmaze: 10 saniyede 20 istek; araya pay bırak
        var wait = TimeSpan.FromMilliseconds(700) - (DateTime.UtcNow - _lastTvmaze);
        if (wait > TimeSpan.Zero)
        {
            await Task.Delay(wait, ct).ConfigureAwait(false);
        }

        _lastTvmaze = DateTime.UtcNow;
        _lookupMiss = false;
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
        catch (Exception e) when (e is HttpRequestException or JsonException or TaskCanceledException)
        {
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
            catch (Exception e) when (e is HttpRequestException or TaskCanceledException or UriFormatException)
            {
            }
        }

        var cp = _prefs.ListCustomItemDisplayPreferences(userId, PrefsId, Client);
        foreach (var d in devices)
        {
            cp.Remove(d.Key);
        }

        _prefs.SetCustomItemDisplayPreferences(userId, PrefsId, Client, cp);
        _log.LogInformation("Poyraz Push: {N} cihaz kaydı sıfırlandı", devices.Count);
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

        /// <summary>Jellyfin dizi kimliği → TVmaze dizi kimliği (0: bulunamadı).</summary>
        public Dictionary<string, int> Tvmaze { get; set; } = new();

        /// <summary>Kullanıcı başına son yaklaşan bölüm taraması.</summary>
        public Dictionary<string, DateTime> UpAt { get; set; } = new();

        /// <summary>Bildirilen yaklaşan bölümler: "kullanıcı:tvmazeBölüm".</summary>
        public List<string> UpSent { get; set; } = new();

        /// <summary>Haber verilmiş başka-cihaza-indirme istekleri (cihaz:öğe)</summary>
        public List<string> DqSent { get; set; } = new();
    }

    private PushState LoadState()
    {
        try
        {
            if (File.Exists(StatePath))
            {
                return JsonSerializer.Deserialize<PushState>(File.ReadAllText(StatePath)) ?? new PushState();
            }
        }
        catch (Exception e) when (e is IOException or JsonException)
        {
            _log.LogWarning("Poyraz Push durumu okunamadı: {Msg}", e.Message);
        }

        return new PushState();
    }

    private void SaveState(PushState s)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(StatePath)!);
        var tmp = StatePath + ".tmp";
        File.WriteAllText(tmp, JsonSerializer.Serialize(s));
        File.Move(tmp, StatePath, true);
    }

    /// <summary>Jellyfin'in DisplayPreferences kimliği: dizenin UTF-16 MD5'i (GetMD5 ile aynı).</summary>
    private static Guid Md5Guid(string s) => new(MD5.HashData(Encoding.Unicode.GetBytes(s)));
}
