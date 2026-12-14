using MediaBrowser.Controller.Library;
using MediaBrowser.Model.Tasks;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>
/// Pano → Zamanlanmış Görevler: "Sahipsiz fragmanları temizle" (her gece 05:00).
/// Film ya da dizi silinip klasöründe video kalmadıysa, eklentinin indirdiği theme.mp3 ve
/// trailers/trailer.mp4 dosyalarını siler. Başka hiçbir dosyaya dokunmaz; klasör tamamen boş kalırsa onu da kaldırır.
/// </summary>
public class CleanupTask : IScheduledTask
{
    private static readonly string[] VideoExt = { ".mkv", ".mp4", ".m4v", ".avi", ".mov", ".ts", ".webm", ".wmv", ".mpg", ".mpeg", ".iso", ".m2ts" };

    private readonly ILibraryManager _library;
    private readonly ILogger<CleanupTask> _log;

    public CleanupTask(ILibraryManager library, ILogger<CleanupTask> log)
    {
        _library = library;
        _log = log;
    }

    public string Name => "Sahipsiz fragmanları temizle";

    public string Key => "PoyrazTemaCleanup";

    public string Description => "Filmi ya da dizisi silinmiş klasörlerde kalan theme.mp3 ve trailers/trailer.mp4 dosyalarını siler. Başka dosyalara dokunmaz.";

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
                _log.LogWarning("Poyraz Tema temizlik: {Root} taranamadı: {Msg}", root, e.Message);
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
            if (roots.Contains(full) || !roots.Any(r => full.StartsWith(r + Path.DirectorySeparatorChar, StringComparison.Ordinal)))
            {
                continue;
            }

            try
            {
                var ours = Path.Combine(dir, "trailers", "trailer.mp4");
                var hasVideo = Directory.EnumerateFiles(dir, "*", Opts())
                    .Any(f => VideoExt.Contains(Path.GetExtension(f).ToLowerInvariant())
                              && !string.Equals(Path.GetFullPath(f), Path.GetFullPath(ours), StringComparison.Ordinal));
                if (hasVideo)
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

                _log.LogInformation("Poyraz Tema temizlik: sahipsiz dosyalar silindi: {Dir}", dir);
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException)
            {
                _log.LogWarning("Poyraz Tema temizlik: {Dir} temizlenemedi: {Msg}", dir, e.Message);
            }
        }

        _log.LogInformation("Poyraz Tema temizlik bitti: {Count} dosya silindi", removed);
        progress.Report(100);
        return Task.CompletedTask;
    }

    private static EnumerationOptions Opts() => new()
    {
        RecurseSubdirectories = true,
        IgnoreInaccessible = true,
        MatchCasing = MatchCasing.CaseInsensitive,
        AttributesToSkip = FileAttributes.ReparsePoint,
    };
}
