using System.Globalization;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Entities.TV;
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

    public AnnounceController(IProviderManager providers, IHttpClientFactory http)
    {
        _providers = providers;
        _http = http;
    }

    /// <summary>Seerr bağlıysa yapımın YouTube fragmanı (ilk "Trailer"); yoksa boş.</summary>
    private async Task<string> Trailer(string kind, int tmdb, CancellationToken ct)
    {
        var cfg = Plugin.Instance?.Configuration;
        var url = (cfg?.SeerrUrl ?? string.Empty).Trim().TrimEnd('/');
        var key = (cfg?.SeerrApiKey ?? string.Empty).Trim();
        if (!url.StartsWith("http", StringComparison.OrdinalIgnoreCase) || key.Length == 0)
        {
            return string.Empty;
        }

        try
        {
            using var req = new HttpRequestMessage(HttpMethod.Get, $"{url}/api/v1/{(kind == "tv" ? "tv" : "movie")}/{tmdb}");
            req.Headers.Add("X-Api-Key", key);
            var c = _http.CreateClient();
            c.Timeout = TimeSpan.FromSeconds(10);
            using var r = await c.SendAsync(req, ct).ConfigureAwait(false);
            if (!r.IsSuccessStatusCode)
            {
                return string.Empty;
            }

            using var doc = System.Text.Json.JsonDocument.Parse(await r.Content.ReadAsStringAsync(ct).ConfigureAwait(false));
            if (doc.RootElement.TryGetProperty("relatedVideos", out var vids) && vids.ValueKind == System.Text.Json.JsonValueKind.Array)
            {
                foreach (var v in vids.EnumerateArray())
                {
                    var u = v.TryGetProperty("url", out var uu) ? uu.GetString() ?? string.Empty : string.Empty;
                    var t = v.TryGetProperty("type", out var tt) ? tt.GetString() : null;
                    if (t == "Trailer" && System.Text.RegularExpressions.Regex.IsMatch(u, @"^https://www\.youtube\.com/watch\?v=[A-Za-z0-9_-]{6,20}$"))
                    {
                        return u;
                    }
                }
            }
        }
        catch (Exception e) when (e is HttpRequestException or System.Text.Json.JsonException or TaskCanceledException or UriFormatException)
        {
        }

        return string.Empty;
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

        a.TrailerUrl = await Trailer(a.Kind, a.TmdbId, ct).ConfigureAwait(false);
        var added = AnnouncementStore.Update(l =>
        {
            if (l.Count(x => !x.Done) >= 50)
            {
                return false;
            }

            l.RemoveAll(x => x.Done && x.Created < DateTime.UtcNow.AddDays(-60));
            l.Add(a);
            return true;
        });
        if (!added)
        {
            return BadRequest("En fazla 50 etkin duyuru olabilir.");
        }

        AnnounceTrailers.Kick();
        AnnounceLock.Kick();
        return Ok(a);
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

        var list = AnnouncementStore.All()
            .Where(a => !a.Done && a.VisibleTo(uid))
            .OrderBy(a => a.Date)
            .Select(a => new { a.Id, a.TmdbId, a.Kind, a.Title, a.Year, a.PosterPath, a.BackdropPath, a.Overview, a.Date, a.Note, a.TrailerUrl, a.HasTrailer });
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
