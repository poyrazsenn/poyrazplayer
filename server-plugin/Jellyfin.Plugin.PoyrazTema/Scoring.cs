using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace Jellyfin.Plugin.PoyrazTema;

public record Candidate(string Id, string Title, double Duration, long Views, string Channel)
{
    public string Url => Scoring.YouTube(Id);
}

/// <summary>
/// YouTube sonuçlarının uygunluğu ve bağlantı denetimi. Jellyfin'e bağlı değildir: server-plugin/Tests tek başına dener.
/// </summary>
public static class Scoring
{
    // ilk sırada durmalı: aşağıdaki kelime listeleri kurulurken kullanılıyor
    private static readonly Dictionary<string, string> Numbers = new(StringComparer.Ordinal)
    {
        ["ii"] = "2", ["iii"] = "3", ["iv"] = "4", ["vi"] = "6", ["vii"] = "7", ["viii"] = "8", ["ix"] = "9",
        ["one"] = "1", ["two"] = "2", ["three"] = "3", ["four"] = "4", ["five"] = "5",
    };

    // Tam kelime aranır ("ost", "lost"a uymaz); sonunda * olanda kelimenin başı yeter ("müzi*": müziği, müzikleri).
    private static readonly Word[] Good = Words("theme*", "main title*", "opening*", "intro", "jeneri*", "soundtrack*", "ost", "score*", "music*", "müzi*");

    private static readonly Word[] Bad = Words(
        "trailer*", "fragman*", "teaser*", "review*", "reaction*", "explained", "full movie*", "full film*", "scene*", "behind the",
        "interview*", "cover*", "piano", "guitar*", "violin", "remix*", "1 hour*", "10 hour*", "hours", "extended", "karaoke",
        "tiktok*", "shorts", "analysis", "fan made", "fanmade", "parody", "8 bit", "lofi", "lo fi", "slowed", "reverb",
        "nightcore", "tutorial*", "how to", "compilation*", "every", "ranking*", "ranked", "top 10");

    private static readonly Word[] TrailerWords = Words("trailer*", "fragman*", "teaser*");

    private static readonly Word[] TrailerBad = Words(
        "reaction*", "review*", "explained", "breakdown*", "fan", "fanmade", "unofficial", "parody", "honest", "concept*", "recap*",
        "behind the", "interview*", "full movie*", "full film*", "scene*", "clip*", "music video*", "8 bit", "lego", "ai",
        "gameplay", "ps4", "ps5", "xbox", "nintendo");

    /// <summary>Başka yapımların adında da geçen kelimeler: "The Crown" ile "The Witcher" yarı yarıya aynı sayılmasın.</summary>
    private static readonly HashSet<string> Stop = new(StringComparer.Ordinal)
    {
        "the", "a", "an", "of", "and", "in", "on", "to", "for", "ve", "bir", "le", "la", "les", "de", "der", "die", "das", "und", "el", "los", "il",
    };

    /// <summary>Fragman ve müzik başlıklarında adın yanında sık geçen, yapımı ayırt etmeyen kelimeler.</summary>
    private static readonly HashSet<string> Common = new(StringComparer.Ordinal)
    {
        "official", "resmi", "trailer", "trailers", "teaser", "fragman", "fragmani", "tanitim", "final", "first", "ilk", "son", "yeni", "new", "main", "ana",
        "international", "us", "uk", "hd", "uhd", "4k", "1080p", "720p", "imax", "movie", "film", "filmi", "sinemalarda", "video", "tv", "spot", "series", "serie",
        "show", "dizi", "dizisi", "season", "sezon", "staffel", "red", "band", "turkce", "altyazili", "dublajli", "english", "german", "deutsch", "eng", "sub",
        "subtitled", "original", "orijinal", "remastered", "restored", "theatrical", "theaters", "cinemas", "coming", "soon", "now", "playing", "streaming",
        "disney", "disneys", "pixar", "pixars", "marvel", "marvels", "netflix", "netflixs", "hbo", "max", "amazon", "prime", "apple", "a24", "dc",
        "theme", "title", "titles", "opening", "intro", "credits", "soundtrack", "ost", "score", "music", "song", "motion", "picture", "from", "by", "full",
        "sequence", "jenerik", "jenerigi", "muzigi", "muzikleri", "muzik", "tema", "version", "hq", "trailer1", "trailer2", "is", "at", "with",
    };

    private static readonly Regex Separator = new(@"[|()\[\]/•·–—,;""“”]|\s-+\s|\s-|-\s", RegexOptions.Compiled);

    private static readonly Regex EpisodePromo = new(@" (\d+ bolum\w*|episode \d+|bolum \d+) ", RegexOptions.Compiled);

    private static readonly HashSet<string> PartWords = new(StringComparer.Ordinal) { "part", "chapter", "vol", "volume", "bolum", "teil" };

    private static readonly Regex YtId = new(
        @"^(?:https?://)?(?:(?:www\.|m\.|music\.)?youtube(?:-nocookie)?\.com/(?:watch\?(?:[^#]*&)?v=|embed/|shorts/|live/|v/)|youtu\.be/)([A-Za-z0-9_-]{11})(?![A-Za-z0-9_-])",
        RegexOptions.IgnoreCase | RegexOptions.Compiled);

    private readonly record struct Word(string Text, bool Prefix)
    {
        public bool In(string t) => t.Contains(Prefix ? " " + Text : " " + Text + " ", StringComparison.Ordinal);
    }

    private static Word[] Words(params string[] l) => l.Select(w => new Word(Norm(w.TrimEnd('*')).Trim(), w.EndsWith('*'))).ToArray();

    public static string YouTube(string id) => "https://www.youtube.com/watch?v=" + id;

    /// <summary>
    /// Bağlantı bir YouTube videosuysa kimliği, değilse null. Yapım bilgisinden gelen bağlantı
    /// olduğu gibi yt-dlp'ye verilmez; adres bu kimlikten yeniden kurulur.
    /// </summary>
    public static string? VideoId(string? url)
    {
        var m = YtId.Match((url ?? string.Empty).Trim());
        return m.Success ? m.Groups[1].Value : null;
    }

    /// <summary>Yöneticinin elle yazdığı bağlantı: yalnızca http(s) adresi.</summary>
    public static bool IsWebUrl(string? url) =>
        Uri.TryCreate((url ?? string.Empty).Trim(), UriKind.Absolute, out var u) && (u.Scheme == Uri.UriSchemeHttp || u.Scheme == Uri.UriSchemeHttps);

    /// <summary>Karşılaştırma biçimi: küçük harf, aksansız, noktalama yerine boşluk, iki yanında boşluk.
    /// "GECİKMİŞ: Bölüm II" → " gecikmis bolum 2 "</summary>
    public static string Norm(string s)
    {
        var sb = new StringBuilder(s.Length + 2);

        // önce aksanlar ayrılır, sonra küçültülür: "İ" ancak böyle "i" olur
        foreach (var ch in s.Normalize(NormalizationForm.FormD))
        {
            if (ch is '\'' or '’' || CharUnicodeInfo.GetUnicodeCategory(ch) == UnicodeCategory.NonSpacingMark)
            {
                continue;
            }

            var c = char.ToLowerInvariant(ch);
            sb.Append(c == 'ı' ? 'i' : char.IsLetterOrDigit(c) ? c : ' ');
        }

        var words = sb.ToString().Normalize(NormalizationForm.FormC).Split(' ', StringSplitOptions.RemoveEmptyEntries)
            .Select(w => Numbers.TryGetValue(w, out var n) ? n : w);
        return " " + string.Join(' ', words) + " ";
    }

    private static bool IsNumber(string w) => w.All(char.IsAsciiDigit);

    /// <summary>Başlık yapımın adını ne kadar içeriyor (0–1). Addaki sayı (devam filmi, "1917") başlıkta yoksa 0.</summary>
    private static double NameHit(string title, string name)
    {
        var all = Norm(name).Split(' ', StringSplitOptions.RemoveEmptyEntries);
        var words = all.Where(w => !Stop.Contains(w) && (w.Length > 1 || IsNumber(w))).ToList();
        if (words.Count == 0)
        {
            words = all.ToList();
        }

        if (words.Count == 0 || words.Any(w => IsNumber(w) && !title.Contains(" " + w + " ", StringComparison.Ordinal)))
        {
            return 0;
        }

        return (double)words.Count(w => title.Contains(" " + w + " ", StringComparison.Ordinal)) / words.Count;
    }

    /// <summary>Başlıkta adın hemen ardından, adda olmayan bir sıra numarası geliyor: devam filmi ("Moana" ararken "Moana 2").</summary>
    private static bool Sequel(string title, string name)
    {
        var n = Norm(name);
        var at = title.IndexOf(n, StringComparison.Ordinal);
        if (at < 0)
        {
            return false;
        }

        var next = title[(at + n.Length)..].Split(' ', StringSplitOptions.RemoveEmptyEntries);
        var i = next.Length > 1 && PartWords.Contains(next[0]) ? 1 : 0;
        return next.Length > i && IsNumber(next[i]) && next[i].Length <= 2 && int.Parse(next[i], CultureInfo.InvariantCulture) is >= 2 and <= 20;
    }

    /// <summary>Başlıkta yapımınkinden başka bir yıl var, kendi yılı yok ("Mulan (1998)" ile "Mulan (2020)").</summary>
    private static bool OtherYear(string title, IEnumerable<string> names, int? year)
    {
        if (year == null)
        {
            return false;
        }

        var inName = string.Concat(names.Select(Norm));
        var years = title.Split(' ', StringSplitOptions.RemoveEmptyEntries)
            .Where(w => w.Length == 4 && IsNumber(w) && !inName.Contains(" " + w + " ", StringComparison.Ordinal))
            .Select(w => int.Parse(w, CultureInfo.InvariantCulture))
            .Where(y => y is >= 1900 and <= 2100)
            .ToList();
        return years.Count > 0 && !years.Any(y => Math.Abs(y - year.Value) <= 1);
    }

    /// <summary>
    /// Adın geçtiği bölümde ada ait olmayan kelime sayısı: "Joker: Folie à Deux", "Joker"in değil devamının fragmanıdır;
    /// "Won't You Be My Neighbor?" da "You" dizisinin değil. "Joker - Final Trailer"da ise fazla kelime yoktur.
    /// </summary>
    private static int Extra(string rawTitle, string title, IEnumerable<string> names)
    {
        var best = 3;
        var parts = Separator.Split(rawTitle).Select(Norm).ToList();
        foreach (var n in names.Select(Norm).Where(n => n.Trim().Length > 0))
        {
            if (!title.Contains(n, StringComparison.Ordinal))
            {
                continue;
            }

            var own = n.Split(' ', StringSplitOptions.RemoveEmptyEntries).ToHashSet(StringComparer.Ordinal);
            var hits = parts.Where(p => p.Contains(n, StringComparison.Ordinal)).ToList();
            best = Math.Min(best, hits.Count == 0 ? 0 : hits.Min(p => p.Split(' ', StringSplitOptions.RemoveEmptyEntries)
                .Count(w => !own.Contains(w) && !Common.Contains(w) && !Stop.Contains(w) && !IsNumber(w))));
        }

        return best;
    }

    /// <summary>İki puanlamada ortak: istenmeyen kelimeler (yapımın kendi adında geçenler sayılmaz: "The Piano", "Eclipse"),
    /// filmde devam filmi ve başka yıl.</summary>
    private static double Penalty(string t, IReadOnlyCollection<string> names, int? year, bool series, Word[] bad, int wrongYear)
    {
        var own = names.Select(Norm).ToList();
        double p = bad.Count(b => b.In(t) && !own.Any(b.In)) * 40;
        if (!series)
        {
            // iki addan birine (özgün ya da yerel) göre devam filmi değilse sorun yok
            p += names.Any(n => Sequel(t, n)) && !names.Any(n => Norm(n).Trim().Length > 0 && t.Contains(Norm(n), StringComparison.Ordinal) && !Sequel(t, n)) ? 40 : 0;
            p += OtherYear(t, names, year) ? wrongYear : 0;
        }

        return p;
    }

    /// <summary>Tema müziği için 0–100 arası uygunluk; süre aralık dışındaysa -1.</summary>
    public static double Score(Candidate c, IReadOnlyCollection<string> names, int? year, int minSec, int maxSec, bool series)
    {
        if (c.Duration > 0 && (c.Duration < minSec || c.Duration > maxSec))
        {
            return -1;
        }

        var t = Norm(c.Title);
        var best = names.Select(n => NameHit(t, n)).DefaultIfEmpty(0).Max();
        if (best < 0.5)
        {
            return 0; // başlık yapımın adını içermiyorsa alma
        }

        var s = best * 50;
        if (Good.Any(g => g.In(t)))
        {
            s += 20;
        }

        s -= Penalty(t, names, year, series, Bad, 20); // müzikte başka yıl "2009 Remaster" da olabilir
        s -= Extra(c.Title, t, names) * 5; // bestecinin adı da olabilir: yalnızca sırayı etkilesin
        if (year.HasValue && t.Contains(" " + year.Value.ToString(CultureInfo.InvariantCulture) + " ", StringComparison.Ordinal))
        {
            s += 5;
        }

        if (c.Duration >= 45 && c.Duration <= 240)
        {
            s += 8;
        }

        s += Math.Min(17, Math.Log10(c.Views + 1) * 2.5);
        return Math.Max(0, s);
    }

    /// <summary>Fragman için 0–100 uygunluk; ad eşleşmesi ve "trailer/fragman" şart.</summary>
    public static double ScoreTrailer(Candidate c, IReadOnlyCollection<string> names, int? year, bool series)
    {
        if (c.Duration > 0 && (c.Duration < 40 || c.Duration > 300))
        {
            return -1;
        }

        var t = Norm(c.Title);
        var best = names.Select(n => NameHit(t, n)).DefaultIfEmpty(0).Max();
        if (best < 0.6 || !TrailerWords.Any(w => w.In(t)))
        {
            return 0;
        }

        var s = (best * 50) + 20;
        if (t.Contains(" official ", StringComparison.Ordinal) || t.Contains(" resmi ", StringComparison.Ordinal))
        {
            s += 10;
        }

        s -= Penalty(t, names, year, series, TrailerBad, 40);
        s -= Extra(c.Title, t, names) * 15;
        if (series && EpisodePromo.IsMatch(t))
        {
            s -= 20; // tek bir bölümün tanıtımı
        }

        if (year.HasValue && t.Contains(" " + year.Value.ToString(CultureInfo.InvariantCulture) + " ", StringComparison.Ordinal))
        {
            s += 5;
        }

        s += Math.Min(15, Math.Log10(c.Views + 1) * 2.2);
        return Math.Max(0, s);
    }
}
