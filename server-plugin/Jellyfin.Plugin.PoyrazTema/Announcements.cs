using System.Globalization;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>Yönetici duyurusu: "21 Aralık günü yayında" (yapım henüz sunucuda olmasa da).</summary>
public sealed class Announcement
{
    public string Id { get; set; } = Guid.NewGuid().ToString("N");

    public int TmdbId { get; set; }

    /// <summary>movie | tv</summary>
    public string Kind { get; set; } = "movie";

    public string Title { get; set; } = string.Empty;

    public int? Year { get; set; }

    /// <summary>Özgün adı ve IMDb kimliği (Seerr'den): sunucudaki dosya TMDB'yle tanımlanmamışsa eşleşme için.</summary>
    public string OriginalTitle { get; set; } = string.Empty;

    public string ImdbId { get; set; } = string.Empty;

    /// <summary>Seerr'den bilgiler alındı (eski duyurular için kilit servisi bir kez tamamlar).</summary>
    public bool InfoFetched { get; set; }

    /// <summary>TMDB görsel yolu (/abc.jpg)</summary>
    public string PosterPath { get; set; } = string.Empty;

    public string BackdropPath { get; set; } = string.Empty;

    public string Overview { get; set; } = string.Empty;

    /// <summary>yyyy-MM-dd</summary>
    public string Date { get; set; } = string.Empty;

    public string Note { get; set; } = string.Empty;

    /// <summary>YouTube fragmanı (eklenirken Seerr'den; yoksa boş)</summary>
    public string TrailerUrl { get; set; } = string.Empty;

    /// <summary>Fragman indirme denemeleri (3'te vazgeçer) ve son hata</summary>
    public int TrailerTries { get; set; }

    public string TrailerError { get; set; } = string.Empty;

    /// <summary>Fragman sunucuya indirildi (uygulama kendi oynatıcısında oynatır).</summary>
    public bool HasTrailer => AnnounceTrailers.FileFor(Id) != null;

    /// <summary>Hedef kullanıcılar (Jellyfin kimliği, "N"); boş: herkes.</summary>
    public List<string> Users { get; set; } = new();

    public bool Announced { get; set; }

    /// <summary>Tarih değiştiyse önceki tarih (uygulama "Ertelendi" gösterebilsin) ve gönderilecek değişiklik bildirimi.</summary>
    public string PrevDate { get; set; } = string.Empty;

    public bool DateChanged { get; set; }

    /// <summary>O gün sabah hatırlatması gönderilen kullanıcılar.</summary>
    public List<string> DaySent { get; set; } = new();

    /// <summary>Günü gelmiş ve sunucuda bulunan yapımın Jellyfin kimliği ("N") ile açıldığı gün (yyyy-MM-dd, sunucu saati).
    /// Dolunca "Yakında sunucunda"dan çıkar, "Bugün yayında"ya geçer ve "Sunucuna eklendi" bildirimi gider.</summary>
    public string ItemId { get; set; } = string.Empty;

    public string Released { get; set; } = string.Empty;

    /// <summary>Yapım sunucuya eklendi ya da süresi doldu.</summary>
    public bool Done { get; set; }

    public DateTime Created { get; set; } = DateTime.UtcNow;

    public DateTime? DateValue => DateTime.TryParseExact(Date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d) ? d : null;

    public bool VisibleTo(Guid user) => Users.Count == 0 || Users.Contains(user.ToString("N"));
}

/// <summary>Duyuruların deposu: eklenti veri klasöründe announcements.json (ayarlardan ayrı).</summary>
public static class AnnouncementStore
{
    private static readonly object Lock = new();
    private static readonly Regex TmdbPath = new(@"^/[A-Za-z0-9_-]{5,64}\.(jpg|jpeg|png)$", RegexOptions.Compiled);

    private static string Path => System.IO.Path.Combine(Plugin.Instance!.DataFolderPath, "announcements.json");

    public static List<Announcement> All()
    {
        lock (Lock)
        {
            try
            {
                if (File.Exists(Path))
                {
                    return JsonSerializer.Deserialize<List<Announcement>>(File.ReadAllText(Path)) ?? new();
                }
            }
            catch (Exception e) when (e is IOException or JsonException)
            {
            }

            return new();
        }
    }

    /// <summary>Okuyup değiştirip yazar (tek kilit altında).</summary>
    public static T Update<T>(Func<List<Announcement>, T> f)
    {
        lock (Lock)
        {
            List<Announcement> list;
            try
            {
                list = File.Exists(Path) ? JsonSerializer.Deserialize<List<Announcement>>(File.ReadAllText(Path)) ?? new() : new();
            }
            catch (Exception e) when (e is IOException or JsonException)
            {
                list = new();
            }

            var r = f(list);
            Directory.CreateDirectory(System.IO.Path.GetDirectoryName(Path)!);
            var tmp = Path + ".tmp";
            File.WriteAllText(tmp, JsonSerializer.Serialize(list));
            File.Move(tmp, Path, true);
            return r;
        }
    }

    /// <summary>Yalnızca TMDB görsel yolu kabul edilir (bildirimde ve uygulamada gösterilecek).</summary>
    public static string CleanPath(string? p) => p != null && TmdbPath.IsMatch(p) ? p : string.Empty;

    /// <summary>"https://image.tmdb.org/t/p/original/abc.jpg" → "/abc.jpg"</summary>
    public static string PathFromUrl(string? url)
    {
        if (string.IsNullOrEmpty(url))
        {
            return string.Empty;
        }

        var i = url.LastIndexOf('/');
        return i < 0 ? string.Empty : CleanPath(url[i..]);
    }

    public static string Image(Announcement a, string size = "w780")
    {
        var p = !string.IsNullOrEmpty(a.BackdropPath) ? a.BackdropPath : a.PosterPath;
        return string.IsNullOrEmpty(p) ? string.Empty : $"https://image.tmdb.org/t/p/{size}{p}";
    }
}
