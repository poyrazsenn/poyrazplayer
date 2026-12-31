using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>
/// Duyurulan yapımların fragmanını sunucuya indirir (kütüphanedeki fragmanlarla aynı yol: yt-dlp, trailer.mp4).
/// Dosyalar eklenti veri klasöründe announce-trailers/&lt;duyuru&gt;/trailers/trailer.mp4; uygulama
/// PoyrazTema/Announce/{id}/Trailer'dan kendi oynatıcısında oynatır. Duyuru silinince ya da yapım
/// kütüphaneye eklenince dosya da silinir (kütüphanedeki yapımın fragmanını Fragmanları bul görevi indirir).
/// </summary>
public sealed class AnnounceTrailers : BackgroundService
{
    private static readonly SemaphoreSlim Wake = new(0, 1);
    private readonly ThemeFinder _finder;
    private readonly ILogger<AnnounceTrailers> _log;

    public AnnounceTrailers(ThemeFinder finder, ILogger<AnnounceTrailers> log)
    {
        _finder = finder;
        _log = log;
    }

    public static string Root => Path.Combine(Plugin.Instance!.DataFolderPath, "announce-trailers");

    /// <summary>Duyurunun indirilmiş fragmanı; yoksa null.</summary>
    public static string? FileFor(string id)
    {
        if (string.IsNullOrEmpty(id) || id.Any(c => !char.IsAsciiLetterOrDigit(c)))
        {
            return null;
        }

        var f = Path.Combine(Root, id, "trailers", "trailer.mp4");
        return File.Exists(f) ? f : null;
    }

    /// <summary>Yeni duyuru eklendi: beklemeden bak.</summary>
    public static void Kick()
    {
        try
        {
            Wake.Release();
        }
        catch (SemaphoreFullException)
        {
        }
    }

    protected override async Task ExecuteAsync(CancellationToken ct)
    {
        await Task.Delay(TimeSpan.FromSeconds(30), ct).ConfigureAwait(false);
        while (!ct.IsCancellationRequested)
        {
            try
            {
                await Run(ct).ConfigureAwait(false);
            }

            // Buradan sızan hata yalnızca bu hizmeti değil, bütün Jellyfin'i durdurur (.NET'in varsayılanı).
            catch (Exception e) when (!ct.IsCancellationRequested)
            {
                _log.LogWarning(e, Dil.T("Poyraz Tema: duyuru fragmanları", "Poyraz Tema: announcement trailers"));
            }

            await Wake.WaitAsync(TimeSpan.FromMinutes(10), ct).ConfigureAwait(false);
        }
    }

    private async Task Run(CancellationToken ct)
    {
        var all = AnnouncementStore.All();
        Cleanup(all.Where(a => !a.Done).Select(a => a.Id).ToHashSet());
        if (Plugin.Instance?.Configuration.AnnounceTrailers == false)
        {
            return;
        }

        // 1.13 ve öncesi hemen hiçbir arama sonucunu kabul etmiyordu: orada vazgeçilenlere bir hak daha (TrailerNext boş)
        foreach (var a in all.Where(a => !a.Done && FileFor(a.Id) == null && a.TrailerNext <= DateTime.UtcNow
                     && (a.TrailerTries < 3 || (a.TrailerTries == 3 && a.TrailerNext == default))))
        {
            ct.ThrowIfCancellationRequested();
            var error = string.Empty;
            try
            {
                await _finder.EnsureToolAsync(ct).ConfigureAwait(false);
                var url = a.TrailerUrl;
                if (string.IsNullOrEmpty(url))
                {
                    url = await Pick(a, ct).ConfigureAwait(false) ?? string.Empty;
                }

                if (string.IsNullOrEmpty(url))
                {
                    error = "Fragman bulunamadı";
                }
                else
                {
                    // bulunan bağlantı indirme başarısız olsa da kalsın: uygulama YouTube'dan oynatır
                    if (string.IsNullOrEmpty(a.TrailerUrl))
                    {
                        a.TrailerUrl = url;
                    }

                    var dir = Path.Combine(Root, a.Id);
                    Directory.CreateDirectory(dir);
                    await _finder.DownloadTrailerAsync(url, dir, Plugin.Instance!.Configuration.TrailerHeight, ct).ConfigureAwait(false);
                    _log.LogInformation(Dil.T("Poyraz Tema: duyuru fragmanı indirildi: {Title}", "Poyraz Tema: announcement trailer downloaded: {Title}"), a.Title);
                }
            }
            catch (Exception e) when (!ct.IsCancellationRequested)
            {
                // YouTube, veri merkezi IP'lerinden indirmeyi "bot değilim" doğrulamasıyla durdurabiliyor
                error = ThemeFinder.IsBlocked(e)
                    ? "YouTube bu sunucudan indirmeyi engelledi; uygulama fragmanı YouTube'dan oynatır"
                    : e.Message;
                _log.LogInformation(Dil.T("Poyraz Tema: duyuru fragmanı indirilemedi ({Title}): {Msg}", "Poyraz Tema: couldn't download the announcement trailer ({Title}): {Msg}"), a.Title, Dil.Neden(e));
            }

            // silinmiş olabilir: yalnızca hâlâ duruyorsa güncelle
            AnnouncementStore.Update(l =>
            {
                foreach (var x in l.Where(x => x.Id == a.Id))
                {
                    if (error.Length > 0)
                    {
                        // üç deneme yarım saatte tükenmesin (o sırada internet kesik olabilir)
                        x.TrailerNext = DateTime.UtcNow.AddHours(x.TrailerTries == 0 ? 1 : 12);
                        x.TrailerTries++;
                    }

                    x.TrailerError = error.Length > 160 ? error[..160] : error;
                    if (string.IsNullOrEmpty(x.TrailerUrl))
                    {
                        x.TrailerUrl = a.TrailerUrl;
                    }
                }

                return 0;
            });

            // duyuru bu arada silindiyse dosyası kalmasın
            if (!AnnouncementStore.All().Any(x => x.Id == a.Id))
            {
                Cleanup(AnnouncementStore.All().Where(x => !x.Done).Select(x => x.Id).ToHashSet());
            }
        }
    }

    /// <summary>YouTube araması; kütüphane fragmanlarıyla aynı puanlama.</summary>
    private async Task<string?> Pick(Announcement a, CancellationToken ct)
    {
        var names = new[] { a.OriginalTitle, a.Title }.Where(n => n.Length > 0).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        return (await FindTrailersTask.SearchAsync(_finder, names, a.Title, a.Year, a.Kind == "tv", ct).ConfigureAwait(false))?.Url;
    }

    /// <summary>Etkin bir duyuruya ait olmayan fragman klasörlerini siler.</summary>
    public static void Cleanup(HashSet<string> keep)
    {
        if (!Directory.Exists(Root))
        {
            return;
        }

        foreach (var d in Directory.EnumerateDirectories(Root))
        {
            if (!keep.Contains(Path.GetFileName(d)))
            {
                try
                {
                    Directory.Delete(d, true);
                }
                catch (IOException)
                {
                    // oynatılıyor olabilir; sonraki turda
                }
                catch (UnauthorizedAccessException)
                {
                }
            }
        }
    }
}
