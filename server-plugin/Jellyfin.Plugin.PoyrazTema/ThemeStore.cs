namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>Her yapım için son denemenin sonucu (durum sayfası ve yeniden deneme için).</summary>
public class ThemeRecord
{
    public string ItemId { get; set; } = string.Empty;

    public string Name { get; set; } = string.Empty;

    public string Type { get; set; } = string.Empty;

    public int? Year { get; set; }

    /// <summary>found, notfound, error, manual, existing</summary>
    public string Status { get; set; } = string.Empty;

    public string? Url { get; set; }

    public string? VideoTitle { get; set; }

    public string? Message { get; set; }

    public DateTime When { get; set; }
}

/// <summary>Tema müziği denemeleri (themes.json).</summary>
public static class ThemeStore
{
    private static readonly RecordStore Store = new("themes.json");

    public static Dictionary<string, ThemeRecord> Load() => Store.Load();

    public static void Put(ThemeRecord r) => Store.Put(r);

    public static void PutAll(IReadOnlyCollection<ThemeRecord> l) => Store.PutAll(l);

    public static void Remove(string itemId) => Store.Remove(itemId);
}

/// <summary>Fragman denemelerinin sonucu (trailers.json); bulunamayanlar her gün yeniden denenmesin.</summary>
public static class TrailerStore
{
    private static readonly RecordStore Store = new("trailers.json");

    public static Dictionary<string, ThemeRecord> Load() => Store.Load();

    public static void Put(ThemeRecord r) => Store.Put(r);

    public static void Remove(string itemId) => Store.Remove(itemId);
}

internal sealed class RecordStore
{
    private readonly JsonFile<Dictionary<string, ThemeRecord>> _file;

    public RecordStore(string name) => _file = new(() => Path.Combine(Plugin.Instance!.DataFolderPath, name));

    public Dictionary<string, ThemeRecord> Load()
    {
        try
        {
            return _file.Read();
        }
        catch (IOException)
        {
            return new(); // yalnızca deneme geçmişi: okunamazsa boş görünsün
        }
    }

    public void Put(ThemeRecord r) => PutAll(new[] { r });

    public void PutAll(IReadOnlyCollection<ThemeRecord> l)
    {
        if (l.Count > 0)
        {
            _file.Update(d =>
            {
                foreach (var r in l)
                {
                    d[r.ItemId] = r;
                }

                return 0;
            });
        }
    }

    public void Remove(string itemId) => _file.Update(d => d.Remove(itemId));
}
