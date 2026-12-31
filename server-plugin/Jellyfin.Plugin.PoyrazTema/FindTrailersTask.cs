using Jellyfin.Data.Enums;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Library;
using MediaBrowser.Model.Tasks;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>Pano → Zamanlanmış Görevler: "Eksik fragmanları indir" (her gece 04:00, ayarlarda açıksa).</summary>
public class FindTrailersTask : IScheduledTask
{
    private readonly ILibraryManager _library;
    private readonly ThemeFinder _finder;
    private readonly ILogger<FindTrailersTask> _log;

    public FindTrailersTask(ILibraryManager library, ThemeFinder finder, ILogger<FindTrailersTask> log)
    {
        _library = library;
        _finder = finder;
        _log = log;
    }

    public string Name => Dil.T("Eksik fragmanları indir", "Download missing trailers");

    public string Key => "PoyrazTemaTrailers";

    public string Description => Dil.T(
        "Fragmanı olmayan film ve dizilerin fragmanını trailers/ klasörüne indirir (Poyraz Player detay sayfasında oynatır).",
        "Downloads trailers for movies and shows that don't have one into their trailers/ folder (Poyraz Player plays them on the title's page).");

    public string Category => "Poyraz Tema";

    public IEnumerable<TaskTriggerInfo> GetDefaultTriggers()
    {
        return new[]
        {
            new TaskTriggerInfo { Type = TaskTriggerInfoType.DailyTrigger, TimeOfDayTicks = TimeSpan.FromHours(4).Ticks },
        };
    }

    public static bool HasTrailer(string dir)
    {
        try
        {
            var t = Path.Combine(dir, "trailers");
            if (Directory.Exists(t) && Directory.EnumerateFiles(t).Any(f => !ThemeFinder.IsLeftover(f)))
            {
                return true; // eski sürümlerin yarım bıraktığı dosya fragman sayılmaz
            }

            return Directory.EnumerateFiles(dir).Any(f =>
            {
                var n = Path.GetFileNameWithoutExtension(f).ToLowerInvariant();
                return n == "trailer" || n.EndsWith("-trailer", StringComparison.Ordinal) || n.EndsWith(".trailer", StringComparison.Ordinal);
            });
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            return true; // okunamıyorsa oraya bir şey de indirme
        }
    }

    /// <summary>Fragmanı olmayan yapımlar (kendi klasöründe olmayan filmler de "atlandı" olarak).</summary>
    public static List<BaseItem> Missing(ILibraryManager library, Configuration.PluginConfiguration cfg)
    {
        var kinds = new List<BaseItemKind>();
        if (cfg.Movies)
        {
            kinds.Add(BaseItemKind.Movie);
        }

        if (cfg.Series)
        {
            kinds.Add(BaseItemKind.Series);
        }

        if (kinds.Count == 0)
        {
            return new();
        }

        return library.GetItemList(new InternalItemsQuery { IncludeItemTypes = kinds.ToArray(), IsVirtualItem = false, Recursive = true })
            .Where(i =>
            {
                var d = FindThemesTask.FolderFor(i, out var why);
                return (d != null && !HasTrailer(d)) || (d == null && why != null);
            })
            .ToList();
    }

    public async Task ExecuteAsync(IProgress<double> progress, CancellationToken cancellationToken)
    {
        var cfg = Plugin.Instance!.Configuration;
        if (!cfg.Trailers)
        {
            _log.LogInformation(Dil.T("Poyraz Tema: fragman indirme kapalı (eklenti ayarlarından açılabilir)", "Poyraz Tema: trailer downloads are off (you can turn them on in the plugin settings)"));
            return;
        }

        var kinds = new List<BaseItemKind>();
        if (cfg.Movies)
        {
            kinds.Add(BaseItemKind.Movie);
        }

        if (cfg.Series)
        {
            kinds.Add(BaseItemKind.Series);
        }

        if (kinds.Count == 0)
        {
            return;
        }

        await _finder.EnsureToolAsync(cancellationToken).ConfigureAwait(false);
        var store = TrailerStore.Load();
        var todo = new List<(BaseItem Item, string Dir)>();
        foreach (var item in _library.GetItemList(new InternalItemsQuery { IncludeItemTypes = kinds.ToArray(), IsVirtualItem = false, Recursive = true }))
        {
            var dir = FindThemesTask.FolderFor(item, out _);
            if (dir == null || HasTrailer(dir))
            {
                continue;
            }

            if (store.TryGetValue(item.Id.ToString("N"), out var r) && r.Status != "found"
                && DateTime.UtcNow - r.When < TimeSpan.FromDays(Math.Max(1, cfg.RetryDays)))
            {
                continue;
            }

            todo.Add((item, dir));
        }

        todo = todo.OrderByDescending(t => t.Item.DateCreated).Take(Math.Max(1, cfg.TrailerMaxPerRun)).ToList();
        _log.LogInformation(Dil.T("Poyraz Tema: {Count} yapım için fragman aranacak", "Poyraz Tema: titles to search trailers for: {Count}"), todo.Count);
        var got = 0;
        for (var i = 0; i < todo.Count; i++)
        {
            cancellationToken.ThrowIfCancellationRequested();
            var (item, dir) = todo[i];
            try
            {
                var hit = await FetchAsync(_finder, item, dir, cfg.TrailerHeight, cancellationToken).ConfigureAwait(false);
                if (hit == null)
                {
                    TrailerStore.Put(FindThemesTask.Rec(item, "notfound", null, null, "Uygun fragman bulunamadı."));
                }
                else
                {
                    TrailerStore.Put(FindThemesTask.Rec(item, "found", hit.Value.Url, hit.Value.Title, null));
                    got++;
                    _log.LogInformation(Dil.T("Poyraz Tema: {Name} fragmanı indirildi", "Poyraz Tema: trailer downloaded for {Name}"), item.Name);
                }
            }
            catch (Exception e) when (!cancellationToken.IsCancellationRequested)
            {
                _log.LogWarning(Dil.T("Poyraz Tema: {Name} fragmanı alınamadı: {Msg}", "Poyraz Tema: couldn't get a trailer for {Name}: {Msg}"), item.Name, Dil.Neden(e));
                TrailerStore.Put(FindThemesTask.Rec(item, "error", null, null, e.Message));
                if (ThemeFinder.IsBlocked(e))
                {
                    _log.LogWarning(Dil.T("Poyraz Tema: YouTube bu sunucuya şimdilik video vermiyor; kalanlar yarın denenecek", "Poyraz Tema: YouTube isn't serving videos to this server for now; the rest will be tried tomorrow"));
                    break;
                }
            }

            progress.Report((i + 1) * 100.0 / todo.Count);
            await Task.Delay(TimeSpan.FromSeconds(3), cancellationToken).ConfigureAwait(false);
        }

        if (got > 0)
        {
            _library.QueueLibraryScan();
        }
    }

    /// <summary>
    /// Fragmanı bulup indirir: önce yapım bilgisindeki (TMDB) YouTube videoları, inmezse (silinmiş, bölgeye kapalı) YouTube
    /// araması. Uygun video yoksa null.
    /// </summary>
    public static async Task<(string Url, string? Title)?> FetchAsync(ThemeFinder finder, BaseItem item, string dir, int height, CancellationToken ct)
    {
        ThemeFinder.EnsureWritable(Path.Combine(dir, "trailers", "trailer.mp4"));
        Exception? failed = null;
        foreach (var id in (item.RemoteTrailers ?? Array.Empty<MediaBrowser.Model.Entities.MediaUrl>()).Select(t => Scoring.VideoId(t.Url)).OfType<string>().Distinct().Take(2))
        {
            try
            {
                await finder.DownloadTrailerAsync(Scoring.YouTube(id), dir, height, ct).ConfigureAwait(false);
                return (Scoring.YouTube(id), "TMDB fragmanı");
            }
            catch (Exception e) when (!ct.IsCancellationRequested && !ThemeFinder.IsBlocked(e))
            {
                failed = e;
            }
        }

        var names = new List<string> { item.Name };
        if (!string.IsNullOrWhiteSpace(item.OriginalTitle) && !string.Equals(item.OriginalTitle, item.Name, StringComparison.OrdinalIgnoreCase))
        {
            names.Insert(0, item.OriginalTitle);
        }

        var best = await SearchAsync(finder, names, item.Name, item.ProductionYear, item is MediaBrowser.Controller.Entities.TV.Series, ct).ConfigureAwait(false);
        if (best == null)
        {
            return failed == null ? null : throw new InvalidOperationException(failed.Message, failed);
        }

        await finder.DownloadTrailerAsync(best.Url, dir, height, ct).ConfigureAwait(false);
        return (best.Url, best.Title);
    }

    /// <summary>YouTube'da "Ad Yıl official trailer", sonra yerel adıyla "fragman" araması. Duyurular da bunu kullanır.</summary>
    public static async Task<Candidate?> SearchAsync(ThemeFinder finder, IReadOnlyList<string> names, string local, int? year, bool series, CancellationToken ct)
    {
        Candidate? best = null;
        double bestScore = 0;
        foreach (var q in new[] { $"{names[0]} {year} official trailer", $"{local} {(series ? "dizi" : "film")} fragman" })
        {
            foreach (var c in await finder.SearchAsync(q, 6, ct).ConfigureAwait(false))
            {
                var s = Scoring.ScoreTrailer(c, names, year, series);
                if (s > bestScore)
                {
                    bestScore = s;
                    best = c;
                }
            }

            if (bestScore >= 75)
            {
                break;
            }
        }

        return bestScore >= 60 ? best : null;
    }
}
