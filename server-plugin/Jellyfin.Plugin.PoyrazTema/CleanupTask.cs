using MediaBrowser.Controller.Library;
using MediaBrowser.Model.Tasks;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>
/// Pano → Zamanlanmış Görevler: "Sahipsiz fragmanları temizle" (her gece 05:00).
/// Film ya da dizi silinip klasöründe video kalmadıysa, eklentinin indirdiği theme.mp3 ve
/// trailers/trailer.mp4 dosyalarını siler. Başka hiçbir dosyaya dokunmaz; klasör tamamen boş kalırsa onu da kaldırır.
/// Emin olunamayan yerde (bağlantı, okunamayan klasör) hiçbir şey silinmez.
/// </summary>
public class CleanupTask : IScheduledTask
{
    /// <summary>Jellyfin'in video saydığı uzantılar (12.0 NamingOptions), DVD/Blu-ray dizinleri ve yer tutucu dosyalar.</summary>
    private static readonly HashSet<string> VideoExt = new(StringComparer.OrdinalIgnoreCase)
    {
        ".001", ".3g2", ".3gp", ".amv", ".asf", ".asx", ".avi", ".bdmv", ".bin", ".bivx", ".disc", ".divx", ".dv", ".dvr-ms", ".f4v", ".fli", ".flv",
        ".ifo", ".img", ".iso", ".m2t", ".m2ts", ".m2v", ".m4v", ".mk3d", ".mkv", ".mov", ".mp4", ".mpe", ".mpeg", ".mpg", ".mpls", ".mts", ".mxf", ".nrg",
        ".nsv", ".nuv", ".ogg", ".ogm", ".ogv", ".pva", ".qt", ".rec", ".rm", ".rmvb", ".strm", ".svq3", ".tp", ".ts", ".ty", ".viv", ".vob", ".vp3",
        ".webm", ".wmv", ".wtv", ".xvid",
    };

    /// <summary>Jellyfin'in "ekstra" klasörleri: buradaki theme.mp3 eklentinin değil, kullanıcının kendi dosyasıdır.</summary>
    private static readonly HashSet<string> Extras = new(StringComparer.OrdinalIgnoreCase)
    {
        "theme-music", "backdrops", "trailers", "extras", "extra", "other", "behind the scenes", "deleted scenes", "interviews", "scenes",
        "samples", "shorts", "featurettes", "clips",
    };

    private readonly ILibraryManager _library;
    private readonly ILogger<CleanupTask> _log;

    public CleanupTask(ILibraryManager library, ILogger<CleanupTask> log)
    {
        _library = library;
        _log = log;
    }

    public string Name => Dil.T("Sahipsiz fragmanları temizle", "Clean up leftover trailers");

    public string Key => "PoyrazTemaCleanup";

    public string Description => Dil.T(
        "Filmi ya da dizisi silinmiş klasörlerde kalan theme.mp3 ve trailers/trailer.mp4 dosyalarını siler. Başka dosyalara dokunmaz.",
        "Deletes theme.mp3 and trailers/trailer.mp4 left behind in folders whose movie or show is gone. Touches no other files.");

    public string Category => "Poyraz Tema";

    public IEnumerable<TaskTriggerInfo> GetDefaultTriggers()
    {
        return new[]
        {
            new TaskTriggerInfo { Type = TaskTriggerInfoType.DailyTrigger, TimeOfDayTicks = TimeSpan.FromHours(5).Ticks },
        };
    }

    public Task ExecuteAsync(IProgress<double> progress, CancellationToken cancellationToken)
    {
        // sadece film ve dizi kütüphanelerinin kök klasörleri
        var roots = _library.GetVirtualFolders()
            .Where(f =>
            {
                var t = (f.CollectionType?.ToString() ?? string.Empty).ToLowerInvariant();
                return t == "movies" || t == "tvshows";
            })
            .SelectMany(f => f.Locations ?? Array.Empty<string>())
            .Where(Directory.Exists)
            .Select(p => Path.GetFullPath(p).TrimEnd(Path.DirectorySeparatorChar))
            .Distinct()
            .ToList();

        // eklentinin dosyalarının bulunduğu yapım klasörleri
        var owners = new HashSet<string>(StringComparer.Ordinal);
        foreach (var root in roots)
        {
            cancellationToken.ThrowIfCancellationRequested();
            try
            {
                foreach (var f in Directory.EnumerateFiles(root, "theme.mp3", Opts()))
                {
                    owners.Add(Path.GetDirectoryName(f)!);
                }

                foreach (var f in Directory.EnumerateFiles(root, "trailer.mp4", Opts()))
                {
                    var tdir = Path.GetDirectoryName(f)!;
                    if (string.Equals(Path.GetFileName(tdir), "trailers", StringComparison.OrdinalIgnoreCase))
                    {
                        owners.Add(Path.GetDirectoryName(tdir)!);
                    }
                }
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException)
            {
                _log.LogWarning(Dil.T("Poyraz Tema temizlik: {Root} taranamadı: {Msg}", "Poyraz Tema cleanup: couldn't scan {Root}: {Msg}"), root, e.Message);
            }
        }

        var done = 0;
        var removed = 0;
        foreach (var dir in owners)
        {
            cancellationToken.ThrowIfCancellationRequested();
            progress.Report(owners.Count == 0 ? 100 : 100.0 * done++ / owners.Count);

            // kütüphanenin kök klasörüne asla dokunma
            var full = Path.GetFullPath(dir).TrimEnd(Path.DirectorySeparatorChar);
            if (Extras.Contains(Path.GetFileName(full)) || roots.Contains(full) || !roots.Any(r => full.StartsWith(r + Path.DirectorySeparatorChar, StringComparison.Ordinal)))
            {
                continue;
            }

            try
            {
                var ours = Path.Combine(dir, "trailers", "trailer.mp4");
                if (HasVideo(dir, Path.GetFullPath(ours)))
                {
                    continue; // yapım hâlâ duruyor
                }

                var theme = Path.Combine(dir, "theme.mp3");
                if (File.Exists(theme))
                {
                    File.Delete(theme);
                    removed++;
                }

                if (File.Exists(ours))
                {
                    File.Delete(ours);
                    removed++;
                }

                var tdir = Path.Combine(dir, "trailers");
                if (Directory.Exists(tdir) && !Directory.EnumerateFileSystemEntries(tdir).Any())
                {
                    Directory.Delete(tdir);
                }

                if (!Directory.EnumerateFileSystemEntries(dir).Any())
                {
                    Directory.Delete(dir);
                }

                _log.LogInformation(Dil.T("Poyraz Tema temizlik: sahipsiz dosyalar silindi: {Dir}", "Poyraz Tema cleanup: orphaned files deleted: {Dir}"), dir);
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException)
            {
                _log.LogWarning(Dil.T("Poyraz Tema temizlik: {Dir} temizlenemedi: {Msg}", "Poyraz Tema cleanup: couldn't clean {Dir}: {Msg}"), dir, e.Message);
            }
        }

        _log.LogInformation(Dil.T("Poyraz Tema temizlik bitti: {Count} dosya silindi", "Poyraz Tema cleanup finished, files deleted: {Count}"), removed);
        progress.Report(100);
        return Task.CompletedTask;
    }

    /// <summary>
    /// Klasörde (alt klasörleriyle) video var mı? Bağlantı (symlink) görülünce de "var" denir: önceden bağlantılar atlandığı
    /// için dosyaları bağlantı olan kütüphanede temalar her gece siliniyor, ertesi gece yeniden iniyordu.
    /// Okunamayan alt klasörde hata fırlatır; çağıran o yapıma dokunmaz.
    /// </summary>
    internal static bool HasVideo(string dir, string ours)
    {
        var all = new EnumerationOptions { AttributesToSkip = 0, IgnoreInaccessible = false, RecurseSubdirectories = false };
        var next = new Stack<DirectoryInfo>();
        next.Push(new DirectoryInfo(dir));
        while (next.TryPop(out var d))
        {
            foreach (var e in d.EnumerateFileSystemInfos("*", all))
            {
                if (e.LinkTarget != null)
                {
                    return true;
                }

                if (e is DirectoryInfo sub)
                {
                    next.Push(sub);
                }
                else if (VideoExt.Contains(e.Extension) && !string.Equals(e.FullName, ours, StringComparison.Ordinal))
                {
                    return true;
                }
            }
        }

        return false;
    }

    private static EnumerationOptions Opts() => new()
    {
        RecurseSubdirectories = true,
        IgnoreInaccessible = true,
        MatchCasing = MatchCasing.CaseInsensitive,
        AttributesToSkip = FileAttributes.ReparsePoint,
    };
}
