namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>Yöneticinin yazdığı mesaj ("Mutlu yıllar!"): seçilen kullanıcıların telefonuna bildirim olarak gider.</summary>
public sealed class Message
{
    public string Id { get; set; } = Guid.NewGuid().ToString("N");

    public string Title { get; set; } = string.Empty;

    public string Body { get; set; } = string.Empty;

    /// <summary>Hedef kullanıcılar (Jellyfin kimliği, "N"); boş: herkes.</summary>
    public List<string> Users { get; set; } = new();

    /// <summary>Gönderim zamanı (UTC).</summary>
    public DateTime At { get; set; } = DateTime.UtcNow;

    public bool Sent { get; set; }

    /// <summary>Kaç cihaza gönderildi.</summary>
    public int Devices { get; set; }

    public bool VisibleTo(Guid user) => Users.Count == 0 || Users.Contains(user.ToString("N"));
}

/// <summary>Mesajların deposu: eklenti veri klasöründe messages.json.</summary>
public static class MessageStore
{
    private static readonly JsonFile<List<Message>> Db = new(() => Path.Combine(Plugin.Instance!.DataFolderPath, "messages.json"));

    public static List<Message> All() => Db.Read();

    /// <summary>Okuyup değiştirip yazar (tek kilit altında).</summary>
    public static T Update<T>(Func<List<Message>, T> f) => Db.Update(f);
}
