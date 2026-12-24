using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.TV;

namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>
/// Duyurunun sunucudaki hangi öğeleri kapsadığı. Film ve duyurulduğunda sunucuda olmayan dizi: tamamı. Duyurulduğunda
/// sunucuda olan dizi: yalnızca yeni bölümler, yani o an açık bırakılanlar (<see cref="Announcement.Open"/>) dışında kalanlar.
/// İzlenmekte olan dizi, yeni sezonu duyuruldu diye herkesten gizlenmesin.
/// </summary>
public static class AnnounceScope
{
    /// <summary>Sunucudaki bir sezon. Fresh: son günlerde eklenmiş ve kimsenin izlemediği sezon; duyurudan önce
    /// yüklenmiş yeni sezon sayılır, formda "gizlensin" işaretli gelir.</summary>
    public sealed record SeasonInfo(int Number, int Episodes, bool Fresh);

    /// <summary>Bölümün, dosyası değişse de aynı kalan adı: "3x5". Numarası okunamayan bölümde Jellyfin kimliği.</summary>
    public static string Key(Episode e) => e.IndexNumber is int n ? $"{Season(e)}x{n}" : e.Id.ToString("N");

    private static int Season(Episode e) => e.ParentIndexNumber ?? -1;

    /// <summary>Dizinin dosyası olan bölümleri ("yayınlanmadı" diye listelenen boş kayıtlar değil).</summary>
    public static List<Episode> Episodes(BaseItem top) =>
        top is Series s ? s.GetRecursiveChildren(c => c is Episode && !c.IsVirtualItem).OfType<Episode>().ToList() : new();

    /// <summary>Kapsanan öğeler: günü gelene kadar kilitlenir, o gün "yeni eklendi" sayılır.</summary>
    public static List<BaseItem> Covered(Announcement a, BaseItem top)
    {
        if (top is not Series s)
        {
            return new() { top };
        }

        if (a.Open.Count == 0)
        {
            return s.GetRecursiveChildren().Append(s).ToList();
        }

        var open = a.Open.ToHashSet(StringComparer.Ordinal);
        var all = Episodes(s);
        var fresh = all.Where(e => !open.Contains(Key(e))).ToList();

        // içinde açık bölüm kalmayan sezonun kendisi de görünmesin
        var seasons = fresh.Select(Season).Except(all.Where(e => open.Contains(Key(e))).Select(Season)).ToHashSet();
        return fresh.Concat<BaseItem>(s.GetRecursiveChildren(c => c is Season && seasons.Contains(c.IndexNumber ?? -1))).ToList();
    }

    /// <summary>Kapsananlardan dosyası olanlar (film ya da bölüm). Boşsa duyurulan şey daha sunucuya gelmemiş demektir.</summary>
    public static List<BaseItem> Files(IEnumerable<BaseItem> covered) => covered.Where(i => i is not Folder && !i.IsVirtualItem).ToList();

    public static List<SeasonInfo> Seasons(IEnumerable<Episode> episodes, DateTime since, Func<Episode, bool> watched) =>
        episodes.GroupBy(Season).OrderBy(g => g.Key == 0 ? int.MaxValue : g.Key) // özel bölümler sonda
            .Select(g => new SeasonInfo(g.Key, g.Select(Key).Distinct().Count(), g.All(e => e.DateCreated >= since) && !g.Any(watched)))
            .ToList();
}
