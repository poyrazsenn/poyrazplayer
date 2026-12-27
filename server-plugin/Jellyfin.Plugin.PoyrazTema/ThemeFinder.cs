using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using MediaBrowser.Controller.MediaEncoding;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>yt-dlp ile YouTube'da arar, en uygun sonucu seçer, theme.mp3 olarak indirir.</summary>
public class ThemeFinder
{
    private readonly ILogger<ThemeFinder> _log;
    private readonly IHttpClientFactory _http;
    private readonly IMediaEncoder _encoder;
    private readonly SemaphoreSlim _toolLock = new(1, 1);
    private DateTime _toolRetry = DateTime.MinValue; // güncellenemediyse yeniden denenecek zaman

    public ThemeFinder(ILogger<ThemeFinder> log, IHttpClientFactory http, IMediaEncoder encoder)
    {
        _log = log;
        _http = http;
        _encoder = encoder;
    }

    private static string ToolPath => Path.Combine(
        Plugin.Instance!.DataFolderPath,
        "bin",
        RuntimeInformation.IsOSPlatform(OSPlatform.Windows) ? "yt-dlp.exe" : "yt-dlp");

    /// <summary>yt-dlp'yi eklentinin klasörüne indirir; haftada bir yeniler (YouTube değiştikçe güncellenmesi gerekir).</summary>
    public async Task<string> EnsureToolAsync(CancellationToken ct)
    {
        await _toolLock.WaitAsync(ct).ConfigureAwait(false);
        try
        {
            var p = ToolPath;
            if (File.Exists(p) && (DateTime.UtcNow - File.GetLastWriteTimeUtc(p) < TimeSpan.FromDays(7) || DateTime.UtcNow < _toolRetry))
            {
                return p;
            }

            string asset;
            if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows))
            {
                asset = "yt-dlp.exe";
            }
            else if (RuntimeInformation.IsOSPlatform(OSPlatform.OSX))
            {
                asset = "yt-dlp_macos";
            }
            else
            {
                asset = RuntimeInformation.OSArchitecture == Architecture.Arm64 ? "yt-dlp_linux_aarch64" : "yt-dlp_linux";
            }

            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(p)!);
                using var client = _http.CreateClient();
                client.Timeout = TimeSpan.FromMinutes(3);
                var bytes = await client.GetByteArrayAsync($"https://github.com/yt-dlp/yt-dlp/releases/latest/download/{asset}", ct).ConfigureAwait(false);
                var tmp = p + ".new";
                await File.WriteAllBytesAsync(tmp, bytes, ct).ConfigureAwait(false);
                if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows))
                {
                    File.SetUnixFileMode(tmp, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute | UnixFileMode.GroupRead | UnixFileMode.GroupExecute | UnixFileMode.OtherRead | UnixFileMode.OtherExecute);
                }

                File.Move(tmp, p, true);
                _log.LogInformation(Dil.T("Poyraz Tema: yt-dlp indirildi ({Asset})", "Poyraz Tema: yt-dlp downloaded ({Asset})"), asset);
            }
            catch (Exception e) when (!ct.IsCancellationRequested)
            {
                if (!File.Exists(p))
                {
                    throw new InvalidOperationException("yt-dlp indirilemedi: " + e.Message, e);
                }

                // her aramada 3 dakika beklenmesin; yarın yeniden dene
                _toolRetry = DateTime.UtcNow.AddDays(1);
                _log.LogWarning(Dil.T("Poyraz Tema: yt-dlp güncellenemedi, eldeki sürüm kullanılacak: {Msg}", "Poyraz Tema: couldn't update yt-dlp, using the current version: {Msg}"), e.Message);
            }

            return p;
        }
        finally
        {
            _toolLock.Release();
        }
    }

    /// <summary>[target] (adres ya da arama) "--" işaretinden sonra verilir: ne yazarsa yazsın seçenek sayılamaz.</summary>
    private async Task<(int Code, string Out, string Err)> RunAsync(IEnumerable<string> args, string target, TimeSpan timeout, CancellationToken ct)
    {
        var tool = await EnsureToolAsync(ct).ConfigureAwait(false);
        var psi = new ProcessStartInfo(tool)
        {
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            UseShellExecute = false,
            CreateNoWindow = true,
            StandardOutputEncoding = Encoding.UTF8,
            StandardErrorEncoding = Encoding.UTF8,
        };
        foreach (var a in args.Append("--").Append(target))
        {
            psi.ArgumentList.Add(a);
        }

        using var proc = Process.Start(psi) ?? throw new InvalidOperationException("yt-dlp başlatılamadı");
        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(timeout);
        var outTask = proc.StandardOutput.ReadToEndAsync(cts.Token);
        var errTask = proc.StandardError.ReadToEndAsync(cts.Token);
        try
        {
            await proc.WaitForExitAsync(cts.Token).ConfigureAwait(false);
            return (proc.ExitCode, await outTask.ConfigureAwait(false), await errTask.ConfigureAwait(false));
        }
        catch (OperationCanceledException)
        {
            try
            {
                proc.Kill(true);
            }
            catch
            {
                // zaten kapanmış
            }

            if (ct.IsCancellationRequested)
            {
                throw;
            }

            // yalnızca bu yapım başarısız sayılsın: iptal gibi görününce gece görevi tümden duruyor, ertesi gece aynı yerde takılıyordu
            throw new TimeoutException($"yt-dlp {timeout.TotalMinutes:0} dakikada bitiremedi.");
        }
    }

    public async Task<List<Candidate>> SearchAsync(string query, int n, CancellationToken ct)
    {
        var (code, output, err) = await RunAsync(
            new[] { "--dump-json", "--flat-playlist", "--no-warnings", "--skip-download" },
            $"ytsearch{n}:{query}",
            TimeSpan.FromMinutes(2),
            ct).ConfigureAwait(false);
        if (code != 0 && string.IsNullOrWhiteSpace(output))
        {
            throw new InvalidOperationException(err.Trim().Split('\n').LastOrDefault() ?? "yt-dlp hatası");
        }

        var list = new List<Candidate>();
        foreach (var line in output.Split('\n', StringSplitOptions.RemoveEmptyEntries))
        {
            try
            {
                using var doc = JsonDocument.Parse(line);
                var r = doc.RootElement;
                var id = r.TryGetProperty("id", out var i) ? i.GetString() : null;
                if (string.IsNullOrEmpty(id))
                {
                    continue;
                }

                list.Add(new Candidate(
                    id,
                    r.TryGetProperty("title", out var t) ? t.GetString() ?? string.Empty : string.Empty,
                    r.TryGetProperty("duration", out var d) && d.ValueKind == JsonValueKind.Number ? d.GetDouble() : 0,
                    r.TryGetProperty("view_count", out var v) && v.ValueKind == JsonValueKind.Number ? v.GetInt64() : 0,
                    r.TryGetProperty("channel", out var c) ? c.GetString() ?? string.Empty : string.Empty));
            }
            catch (JsonException)
            {
                // bozuk satır: atla
            }
        }

        return list;
    }

    /// <summary>Fragmanı klasörün trailers/ alt klasörüne trailer.mp4 olarak indirir (Jellyfin yerel fragman olarak tanır).</summary>
    public Task DownloadTrailerAsync(string url, string dir, int height, CancellationToken ct)
    {
        var h = height is >= 360 and <= 2160 ? height : 720;
        return DownloadToAsync(
            url,
            Path.Combine(dir, "trailers", "trailer.mp4"),
            new List<string>
            {
                "--match-filter", "duration < 400",
                "-f", $"bv*[height<={h}][vcodec^=avc1]+ba[ext=m4a]/bv*[height<={h}][ext=mp4]+ba[ext=m4a]/b[height<={h}][ext=mp4]/b[height<={h}]",
                "--merge-output-format", "mp4",
            },
            TimeSpan.FromMinutes(10),
            ct);
    }

    /// <summary>URL'deki sesi klasöre theme.mp3 olarak indirir.</summary>
    public Task DownloadAsync(string url, string dir, CancellationToken ct) => DownloadToAsync(
        url,
        Path.Combine(dir, "theme.mp3"),
        new List<string> { "-x", "--audio-format", "mp3", "--audio-quality", "4" },
        TimeSpan.FromMinutes(5),
        ct);

    /// <summary>YouTube bu sunucuya video vermiyor ("bot değilim" doğrulaması ya da hız sınırı): sıradakileri denemek boşuna.</summary>
    public static bool IsBlocked(Exception e) =>
        e.Message.Contains("not a bot", StringComparison.OrdinalIgnoreCase) || e.Message.Contains("HTTP Error 429", StringComparison.OrdinalIgnoreCase);

    /// <summary>
    /// Eklentinin geçici klasörüne indirir, biten dosyayı yerine koyar. Doğrudan film klasörüne indirince yarıda kalan
    /// indirmenin parçaları orada kalıyor, yarım fragman "var" sayılıyordu; adında % olan klasörlerde de yt-dlp şaşırıyordu.
    /// Eski dosya ancak yenisi hazır olunca değişir.
    /// </summary>
    private async Task DownloadToAsync(string url, string target, List<string> args, TimeSpan timeout, CancellationToken ct)
    {
        EnsureWritable(target);
        var root = Path.Combine(Plugin.Instance!.DataFolderPath, "tmp");
        SweepTemp(root);
        var tmp = Path.Combine(root, Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(tmp);
        try
        {
            var ffmpegDir = Path.GetDirectoryName(_encoder.EncoderPath);
            if (!string.IsNullOrEmpty(ffmpegDir))
            {
                args.Add("--ffmpeg-location");
                args.Add(ffmpegDir);
            }

            args.AddRange(new[] { "--no-playlist", "--no-warnings", "-o", Path.Combine(tmp, "dosya.%(ext)s") });
            var (code, _, err) = await RunAsync(args, url, timeout, ct).ConfigureAwait(false);
            var file = Path.Combine(tmp, "dosya" + Path.GetExtension(target));
            if (code != 0 || !File.Exists(file))
            {
                var last = err.Trim().Split('\n').LastOrDefault() ?? string.Empty;
                throw new InvalidOperationException(string.IsNullOrEmpty(last) ? "İndirilemedi." : last);
            }

            Place(file, target);
        }
        finally
        {
            TryDelete(tmp);
        }
    }

    /// <summary>Klasöre yazılabiliyor mu: aramadan ve onlarca MB indirdikten sonra değil, baştan anlaşılsın.</summary>
    public static void EnsureWritable(string target)
    {
        var dir = Path.GetDirectoryName(target)!;
        while (!Directory.Exists(dir))
        {
            dir = Path.GetDirectoryName(dir) ?? throw new InvalidOperationException("Klasör bulunamadı.");
        }

        try
        {
            using var f = new FileStream(Hidden(dir), FileMode.CreateNew, FileAccess.Write, FileShare.None, 1, FileOptions.DeleteOnClose);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            throw new InvalidOperationException("Klasöre yazılamıyor (medya klasörü salt okunur bağlanmış olabilir).", e);
        }
    }

    /// <summary>Noktayla başlayan geçici ad: Jellyfin böyle dosyaları taramaz.</summary>
    private static string Hidden(string dir) => Path.Combine(dir, ".poyraz-" + Guid.NewGuid().ToString("N")[..12] + ".tmp");

    private static void Place(string file, string target)
    {
        var dir = Path.GetDirectoryName(target)!;
        var made = !Directory.Exists(dir);
        Directory.CreateDirectory(dir);
        var part = Hidden(dir);
        try
        {
            File.Copy(file, part);
            File.Move(part, target, true);
        }
        catch (Exception)
        {
            TryDelete(part);
            if (made && !Directory.EnumerateFileSystemEntries(dir).Any())
            {
                TryDelete(dir);
            }

            throw;
        }

        // eski sürümlerin burada bıraktığı yarım dosyalar
        foreach (var f in Directory.EnumerateFiles(dir).Where(IsLeftover).ToList())
        {
            TryDelete(f);
        }
    }

    private static readonly Regex Leftover = new(
        @"^(trailer|theme)\.((.+\.)?(part(-Frag\d+)?(\.part)?|ytdl)|(f\d+(-\w+)?|temp)\.\w+)$",
        RegexOptions.IgnoreCase | RegexOptions.Compiled);

    /// <summary>yt-dlp'nin yarım bıraktığı dosya mı (trailer.f137.mp4.part, theme.webm.part, trailer.temp.mp4…).</summary>
    public static bool IsLeftover(string path) => Leftover.IsMatch(Path.GetFileName(path));

    /// <summary>Sunucu indirme sırasında kapandıysa kalan geçici klasörler.</summary>
    private static void SweepTemp(string root)
    {
        try
        {
            if (Directory.Exists(root))
            {
                foreach (var d in Directory.EnumerateDirectories(root).Where(d => DateTime.UtcNow - Directory.GetCreationTimeUtc(d) > TimeSpan.FromHours(6)).ToList())
                {
                    TryDelete(d);
                }
            }
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            // sonraki sefere
        }
    }

    private static void TryDelete(string path)
    {
        try
        {
            if (Directory.Exists(path))
            {
                Directory.Delete(path, true);
            }
            else
            {
                File.Delete(path);
            }
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            // kalan dosya zararsız
        }
    }
}
