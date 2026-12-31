using System.Globalization;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Providers;
using MediaBrowser.Model.Providers;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace Jellyfin.Plugin.PoyrazTema.Api;

/// <summary>Duyurular: yönetici ekler/siler; uygulama kendi kullanıcısına görünenleri okur.</summary>
[ApiController]
[Route("PoyrazTema/Announce")]
public class AnnounceController : ControllerBase
{
    private readonly IProviderManager _providers;
    private readonly IHttpClientFactory _http;
    private readonly ILibraryManager _library;
    private readonly IUserManager _users;
    private readonly IUserDataManager _userData;

    public AnnounceController(IProviderManager providers, IHttpClientFactory http, ILibraryManager library, IUserManager users, IUserDataManager userData)
    {
        _library = library;
        _users = users;
        _userData = userData;
        _providers = providers;
        _http = http;
    }

    public sealed class AnnounceBody
    {
        public int TmdbId { get; set; }

        public string? Kind { get; set; }

        public string? Title { get; set; }

        public int? Year { get; set; }

        public string? PosterPath { get; set; }

        public string? BackdropPath { get; set; }

        public string? Overview { get; set; }

        public string? Date { get; set; }

        public string? Note { get; set; }

        public List<string>? Users { get; set; }

        /// <summary>Dizi sunucudaysa, sonradan eklenecek bölümlerle birlikte gizlenecek sezonlar. Verilmezse duyurudan
        /// hemen önce yüklenmiş görünen yeni sezonlar.</summary>
        public List<int>? HideSeasons { get; set; }
    }

    /// <summary>TMDB'de ara (Jellyfin'in kendi TMDB sağlayıcısıyla).</summary>
    [HttpGet("Search")]
    [Authorize(Policy = "RequiresElevation")]
    public async Task<ActionResult> Search([FromQuery] string q, [FromQuery] string kind = "movie", CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(q) || q.Length > 100)
        {
            return Ok(Array.Empty<object>());
        }

        IEnumerable<RemoteSearchResult> res;
        if (kind == "tv")
        {
            res = await _providers.GetRemoteSearchResults<Series, SeriesInfo>(
                new RemoteSearchQuery<SeriesInfo> { SearchInfo = new SeriesInfo { Name = q }, SearchProviderName = "TheMovieDb" }, ct).ConfigureAwait(false);
        }
        else
        {
            res = await _providers.GetRemoteSearchResults<Movie, MovieInfo>(
                new RemoteSearchQuery<MovieInfo> { SearchInfo = new MovieInfo { Name = q }, SearchProviderName = "TheMovieDb" }, ct).ConfigureAwait(false);
        }

        var outp = res
            .Where(r => r.ProviderIds.ContainsKey("Tmdb"))
            .Take(12)
            .Select(r => new
            {
                TmdbId = int.TryParse(r.ProviderIds["Tmdb"], out var t) ? t : 0,
                Kind = kind == "tv" ? "tv" : "movie",
                Title = r.Name,
                Year = r.ProductionYear,
                Date = r.PremiereDate?.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
                PosterPath = AnnouncementStore.PathFromUrl(r.ImageUrl),
                Overview = r.Overview,
            })
            .Where(r => r.TmdbId > 0);
        return Ok(outp);
    }

    /// <summary>Seçilen dizi sunucuda varsa sezonları (form: hangileri de gizlensin); yoksa boş liste.</summary>
    [HttpGet("Seasons")]
    [Authorize(Policy = "RequiresElevation")]
    public ActionResult Seasons([FromQuery] int tmdbId, [FromQuery] string? title, [FromQuery] int? year)
    {
        var a = new Announcement { Kind = "tv", TmdbId = tmdbId, Title = (title ?? string.Empty).Trim(), Year = year };
        return Ok(Seasons(a, Present(a)));
    }

    private List<Episode> Present(Announcement a) => AnnounceLock.Find(_library, a).SelectMany(AnnounceScope.Episodes).ToList();

    private List<AnnounceScope.SeasonInfo> Seasons(Announcement a, List<Episode> episodes)
    {
        // Son bir haftada eklenmiş ve kimsenin izlemediği sezon, duyurudan önce yüklenmiş yeni sezon sayılır. Bu dizinin daha
        // önce duyurulup açılan bölümleri de o gün "eklenmiş" görünür: onlar yeni değil.
        var since = DateTime.UtcNow.AddDays(-7);
        foreach (var x in AnnouncementStore.All().Where(x => x.Kind == "tv" && x.TmdbId == a.TmdbId))
        {
            if (DateTime.TryParseExact(x.Released, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.AssumeLocal | DateTimeStyles.AdjustToUniversal, out var day)
                && day.AddDays(1) > since)
            {
                since = day.AddDays(1);
            }
        }

        var users = _users.GetUsers().ToList();
        return AnnounceScope.Seasons(episodes, since, e => users.Any(u => _userData.GetUserData(u, e) is { } d && (d.Played || d.PlaybackPositionTicks > 0)));
    }

    [HttpGet]
    [Authorize(Policy = "RequiresElevation")]
    public ActionResult List() => Ok(AnnouncementStore.All().OrderBy(a => a.Done).ThenBy(a => a.Date));

    [HttpPost]
    [Authorize(Policy = "RequiresElevation")]
    public async Task<ActionResult> Add([FromBody] AnnounceBody b, CancellationToken ct)
    {
        var a = new Announcement
        {
            TmdbId = b.TmdbId,
            Kind = b.Kind == "tv" ? "tv" : "movie",
            Title = (b.Title ?? string.Empty).Trim(),
            Year = b.Year,
            PosterPath = AnnouncementStore.CleanPath(b.PosterPath),
            BackdropPath = AnnouncementStore.CleanPath(b.BackdropPath),
            Overview = (b.Overview ?? string.Empty).Trim(),
            Date = (b.Date ?? string.Empty).Trim(),
            Note = (b.Note ?? string.Empty).Trim(),
            Users = (b.Users ?? new()).Where(u => Guid.TryParse(u, out _)).Select(u => Guid.Parse(u).ToString("N")).Distinct().ToList(),
        };
        if (a.TmdbId <= 0 || a.Title.Length is 0 or > 200 || a.DateValue == null || a.Note.Length > 120 || a.Overview.Length > 2000)
        {
            return BadRequest("Yapım, tarih ya da not geçersiz.");
        }

        if (a.DateValue < DateTime.UtcNow.Date.AddDays(-1))
        {
            return BadRequest("Tarih geçmişte.");
        }

        var info = await SeerrInfo.Fetch(_http, a.Kind, a.TmdbId, ct).ConfigureAwait(false);
        if (info != null)
        {
            a.TrailerUrl = info.Trailer;
            a.OriginalTitle = info.Original;
            a.ImdbId = info.Imdb;
            a.InfoFetched = true;
        }

        // Dizi zaten sunucudaysa izlenenler kapanmasın: şimdiki bölümler açık kalır, yalnızca yeni gelenler gizlenir
        var hidden = new List<int>();
        var present = a.Kind == "tv" ? Present(a) : new List<Episode>();
        if (present.Count > 0)
        {
            var seasons = Seasons(a, present);
            hidden = seasons.Where(s => b.HideSeasons?.Contains(s.Number) ?? s.Fresh).Select(s => s.Number).ToList();
            a.Open = present.Where(e => !hidden.Contains(e.ParentIndexNumber ?? -1)).Select(AnnounceScope.Key).Distinct().ToList();
        }

        var error = AnnouncementStore.Update(l =>
        {
            // Günü gelip açılmış dizi duyurusu ertesi güne kadar listede durur; yeni sezonun duyurusuna engel olmasın.
            // ("Bugün yayında" kapanmış duyuruyu da gösterir.)
            if (a.Kind == "tv")
            {
                l.Where(x => !x.Done && x.Kind == "tv" && x.TmdbId == a.TmdbId && x.Released.Length > 0).ToList().ForEach(x => x.Done = true);
            }

            // aynı yapımın iki tarihi olursa biri kilitler, öbürü açar
            if (l.Any(x => !x.Done && x.Kind == a.Kind && x.TmdbId == a.TmdbId))
            {
                return "Bu yapımın duyurusu zaten var. Tarihini aşağıdaki listeden değiştirebilirsin; yeni bir duyuru için önce onu sil.";
            }

            if (l.Count(x => !x.Done) >= 50)
            {
                return "En fazla 50 etkin duyuru olabilir.";
            }

            l.RemoveAll(x => x.Done && x.Created < DateTime.UtcNow.AddDays(-60));
            l.Add(a);
            return string.Empty;
        });
        if (error.Length > 0)
        {
            return BadRequest(error);
        }

        AnnounceTrailers.Kick();
        AnnounceLock.Kick();

        // yapım zaten sunucudaysa sayfa neyin gizleneceğini söyler
        var inLibrary = a.DateValue > DateTime.Now.Date && (present.Count > 0 || AnnounceLock.Find(_library, a).Count > 0);
        return Ok(new { a.Id, a.Title, a.Date, InLibrary = inLibrary, Open = a.Open.Count, HiddenSeasons = hidden });
    }

    public sealed class DateBody
    {
        public string? Date { get; set; }
    }

    /// <summary>Yönetici: duyurunun tarihini değiştir (erteleme ya da öne alma). Duyuru zaten gittiyse
    /// kullanıcılara "… tarihine ertelendi / öne alındı" bildirimi gider; "Sunucuna eklendi" yeni tarihte gider,
    /// kilit de yeni tarihe kadar sürer.</summary>
    [HttpPost("{id}/Date")]
    [Authorize(Policy = "RequiresElevation")]
    public ActionResult ChangeDate([FromRoute] string id, [FromBody] DateBody b)
    {
        if (!DateTime.TryParseExact(b.Date ?? string.Empty, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d))
        {
            return BadRequest("Tarih geçersiz.");
        }

        if (d < DateTime.Now.Date)
        {
            return BadRequest("Tarih geçmişte.");
        }

        var found = false;
        AnnouncementStore.Update(l =>
        {
            foreach (var x in l.Where(x => x.Id == id && !x.Done))
            {
                found = true;
                var nd = d.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
                if (x.Date == nd)
                {
                    continue;
                }

                x.PrevDate = x.Date;
                x.Date = nd;
                x.DateChanged = x.Announced;
                x.DaySent = new List<string>();
                x.ItemId = string.Empty;
                x.Released = string.Empty;
            }

            return 0;
        });
        AnnounceLock.Kick();
        return found ? Ok(new { Changed = true }) : NotFound();
    }

    [HttpDelete("{id}")]
    [Authorize(Policy = "RequiresElevation")]
    public ActionResult Delete([FromRoute] string id)
    {
        var n = AnnouncementStore.Update(l => l.RemoveAll(x => x.Id == id));
        AnnounceLock.Kick();
        AnnounceTrailers.Cleanup(AnnouncementStore.All().Where(x => !x.Done).Select(x => x.Id).ToHashSet());
        return n > 0 ? NoContent() : NotFound();
    }

    /// <summary>Uygulama: bu kullanıcıya görünen, henüz gelmemiş duyurular (ana sayfadaki "Yakında sunucunda").</summary>
    [HttpGet("Upcoming")]
    [Authorize]
    public ActionResult Upcoming()
    {
        if (!Guid.TryParse(User.FindFirst("Jellyfin-UserId")?.Value, out var uid))
        {
            return Ok(Array.Empty<object>());
        }

        // yalnızca yeni bölümleri duyurulan dizinin sunucudaki kaydı: uygulama "Diziyi aç" düğmesi koyar
        var user = _users.GetUserById(uid);
        string? Series(Announcement a) => user == null || a.Open.Count == 0 ? null
            : AnnounceLock.Find(_library, a).FirstOrDefault(i => i.IsVisibleStandalone(user))?.Id.ToString("N");

        var list = AnnouncementStore.All()
            .Where(a => !a.Done && a.ItemId.Length == 0 && a.VisibleTo(uid))
            .OrderBy(a => a.Date)
            .Select(a => new { a.Id, a.TmdbId, a.Kind, a.Title, a.Year, a.PosterPath, a.BackdropPath, a.Overview, a.Date, a.PrevDate, a.Note, a.TrailerUrl, a.HasTrailer, SeriesId = Series(a) })
            .ToList();
        return Ok(list);
    }

    /// <summary>Uygulama: bugün açılan duyurular (ana sayfadaki "Bugün yayında"); kullanıcının görebildiği Jellyfin öğeleri.</summary>
    [HttpGet("Today")]
    [Authorize]
    public ActionResult Today()
    {
        var user = Guid.TryParse(User.FindFirst("Jellyfin-UserId")?.Value, out var uid) ? _users.GetUserById(uid) : null;
        if (user == null)
        {
            return Ok(Array.Empty<object>());
        }

        var day = DateTime.Now.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
        var list = AnnouncementStore.All()
            .Where(a => a.Released == day && Guid.TryParse(a.ItemId, out var id) && _library.GetItemById(id)?.IsVisibleStandalone(user) == true)
            .Select(a => new { a.Id, a.ItemId, a.TmdbId, a.Kind, a.Title, a.Year, a.PosterPath, a.BackdropPath, a.Date, a.Note });
        return Ok(list);
    }

    /// <summary>Uygulama: duyurunun sunucuya indirilmiş fragmanı (mp4, aralıklı okuma).</summary>
    [HttpGet("{id}/Trailer")]
    [Authorize]
    public ActionResult Trailer([FromRoute] string id)
    {
        if (!Guid.TryParse(User.FindFirst("Jellyfin-UserId")?.Value, out var uid))
        {
            return NotFound();
        }

        var a = AnnouncementStore.All().FirstOrDefault(x => x.Id == id && !x.Done && x.VisibleTo(uid));
        var f = a == null ? null : AnnounceTrailers.FileFor(a.Id);
        return f == null ? NotFound() : PhysicalFile(f, "video/mp4", enableRangeProcessing: true);
    }
}
