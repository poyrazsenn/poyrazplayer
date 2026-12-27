using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;

namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>
/// Eklentinin veri klasöründeki küçük JSON dosyaları. Yazma bölünmez (yan dosyaya yaz, diske indir, yerine koy) ve önceki
/// hâl .bak olarak durur. Okunamayan dosya "boş" sayılmaz: öyle sayılınca duyurulan filmlerin kilidi açılıyor, bir sonraki
/// yazma da bütün kayıtları siliyordu.
/// </summary>
public sealed class JsonFile<T>
    where T : class, new()
{
    private static readonly JsonSerializerOptions Opts = new() { WriteIndented = true, Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };
    private readonly object _gate = new();
    private readonly Func<string> _path;
    private string? _good; // en son sağlam okunan ya da yazılan içerik

    public JsonFile(Func<string> path) => _path = path;

    /// <summary>Kopyası döner; değiştirmek dosyayı etkilemez.</summary>
    public T Read()
    {
        lock (_gate)
        {
            return Load();
        }
    }

    /// <summary>Okuyup değiştirip yazar (tek kilit altında).</summary>
    public TResult Update<TResult>(Func<T, TResult> change)
    {
        lock (_gate)
        {
            var v = Load();
            var before = _good;
            var r = change(v);
            var text = JsonSerializer.Serialize(v, Opts);
            if (text != before)
            {
                Save(text);
            }

            return r;
        }
    }

    private T Load()
    {
        var p = _path();
        if (!File.Exists(p))
        {
            _good = null; // ilk kullanım ya da yönetici bilerek sildi
            return new();
        }

        Exception? why = null;
        try
        {
            var text = File.ReadAllText(p);
            if (Parse(text) is T v)
            {
                _good = text;
                return v;
            }
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            why = e;
        }

        // yarım yazılmış ya da o an okunamayan dosya: bellekteki, yoksa bir önceki hâli
        if (_good != null && Parse(_good) is T mem)
        {
            Repair(p, why);
            return mem;
        }

        try
        {
            var bak = File.Exists(p + ".bak") ? File.ReadAllText(p + ".bak") : string.Empty;
            if (Parse(bak) is T old)
            {
                _good = bak;
                Repair(p, why);
                return old;
            }
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            why ??= e;
        }

        if (why != null)
        {
            throw new IOException(Path.GetFileName(p) + Dil.T(" okunamadı", " couldn't be read"), why);
        }

        // içeriği kurtarılamıyor: kenara koy, baştan başla
        File.Move(p, p + ".bozuk", true);
        return new();
    }

    /// <summary>Bozuk içeriği kenara koyup sağlam hâli yerine yazar (okuma hatasında dosyaya dokunmaz).</summary>
    private void Repair(string p, Exception? readError)
    {
        if (readError != null)
        {
            return;
        }

        try
        {
            File.Copy(p, p + ".bozuk", true);
            Write(p, _good!);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            // sonraki yazmada düzelir
        }
    }

    private static T? Parse(string text)
    {
        try
        {
            return string.IsNullOrWhiteSpace(text) ? null : JsonSerializer.Deserialize<T>(text, Opts);
        }
        catch (JsonException)
        {
            return null;
        }
    }

    private void Save(string text)
    {
        var p = _path();
        Directory.CreateDirectory(Path.GetDirectoryName(p)!);
        if (_good != null)
        {
            Write(p + ".bak", _good);
        }

        Write(p, text);
        _good = text;
    }

    private static void Write(string path, string text)
    {
        var tmp = path + ".tmp";
        using (var f = new FileStream(tmp, FileMode.Create, FileAccess.Write, FileShare.None))
        {
            f.Write(Encoding.UTF8.GetBytes(text));
            f.Flush(true);
        }

        File.Move(tmp, path, true);
    }
}
