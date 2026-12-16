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
            var fresh = items.Where(i => !done.Contains(i.Id.ToString("N"))).OrderBy(i => i.DateCreated).ToList();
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

        state.Since = now;
    }

    // ---------------- cihazlar ----------------
    public sealed record Device(string Key, string Cred, string Lang);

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
            list.Add(new Device(k, p[0], lang));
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
    public sealed record Note(string Title, string Body, string Thread, string? Item = null, string? Type = null, int? Season = null);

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
        },
        ["en"] = new()
        {
            ["movie"] = "New movie added. Tap to watch.", ["movies"] = "{n} new movies added", ["more"] = "{names} and more",
            ["ep"] = "New episode: {code} · {name}", ["ep0"] = "New episode: {name}", ["season"] = "{n} new episodes from season {s}",
            ["eps"] = "{n} new episodes added", ["code"] = "S{s}:E{e}", ["show"] = "Show", ["newmovie"] = "New movie",
            ["test"] = "Poyraz Push is working", ["testb"] = "New movies and episodes will now appear on your lock screen.",
        },
        ["de"] = new()
        {
            ["movie"] = "Neuer Film hinzugefügt. Zum Ansehen tippen.", ["movies"] = "{n} neue Filme hinzugefügt", ["more"] = "{names} und mehr",
            ["ep"] = "Neue Folge: {code} · {name}", ["ep0"] = "Neue Folge: {name}", ["season"] = "{n} neue Folgen aus Staffel {s}",
            ["eps"] = "{n} neue Folgen hinzugefügt", ["code"] = "S{s}:F{e}", ["show"] = "Serie", ["newmovie"] = "Neuer Film",
            ["test"] = "Poyraz Push funktioniert", ["testb"] = "Neue Filme und Folgen erscheinen jetzt im Sperrbildschirm.",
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
                    var y = m.ProductionYear is int yr ? $" ({yr})" : string.Empty;
                    outp.Add(new Note((m.Name ?? x["newmovie"]) + y, x["movie"], "movies", m.Id.ToString("N"), "Movie"));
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

    /// <summary>Kullanıcı başına kayıtlı cihaz sayısı (durum sayfası).</summary>
    public IEnumerable<object> Status()
    {
        return _users.GetUsers().Select(u => new { User = u.Username, Devices = Devices(u.Id).Count }).Where(s => s.Devices > 0).ToList();
    }

    // ---------------- durum ----------------
    public sealed class PushState
    {
        public DateTime? Since { get; set; }

        public Dictionary<string, List<string>> Sent { get; set; } = new();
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
