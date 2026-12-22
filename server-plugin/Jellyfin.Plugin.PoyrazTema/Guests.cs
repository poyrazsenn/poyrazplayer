using System.Security.Cryptography;
using System.Text.Json;
using Jellyfin.Data;
using Jellyfin.Database.Implementations.Enums;
using MediaBrowser.Controller.Library;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>Geçici misafir hesabı: süresi dolunca kendiliğinden silinir.</summary>
public sealed class Guest
{
    public Guid UserId { get; set; }

    public string Name { get; set; } = string.Empty;

    public DateTime Expires { get; set; }

    public DateTime Created { get; set; }
}

public static class GuestStore
{
    private static readonly object Lock = new();

    private static string Path => System.IO.Path.Combine(Plugin.Instance!.DataFolderPath, "guests.json");

    public static List<Guest> All()
    {
        lock (Lock)
        {
            return Read();
        }
    }

    private static List<Guest> Read()
    {
        try
        {
            return File.Exists(Path) ? JsonSerializer.Deserialize<List<Guest>>(File.ReadAllText(Path)) ?? new() : new();
        }
        catch (Exception e) when (e is IOException or JsonException)
        {
            return new();
        }
    }

    public static T Update<T>(Func<List<Guest>, T> f)
    {
        lock (Lock)
        {
            var list = Read();
            var r = f(list);
            Directory.CreateDirectory(System.IO.Path.GetDirectoryName(Path)!);
            var tmp = Path + ".tmp";
            File.WriteAllText(tmp, JsonSerializer.Serialize(list));
            File.Move(tmp, Path, true);
            return r;
        }
    }
}

/// <summary>Misafir hesaplarını açar ve süresi dolanları siler.</summary>
public sealed class GuestService : BackgroundService
{
    private const string Letters = "abcdefghjkmnpqrstuvwxyz";
    private const string Chars = "abcdefghjkmnpqrstuvwxyz23456789";
    private readonly IUserManager _users;
    private readonly ILogger<GuestService> _log;

    public GuestService(IUserManager users, ILogger<GuestService> log)
    {
        _users = users;
        _log = log;
    }

    private static string Random(string set, int n) => new(Enumerable.Range(0, n).Select(_ => set[RandomNumberGenerator.GetInt32(set.Length)]).ToArray());

    /// <summary>Yalnızca izleyebilen geçici hesap: gizli, indirme/silme/yönetim yok.</summary>
    public async Task<(Guest Guest, string Password)> Create(int hours)
    {
        string name;
        do
        {
            name = "misafir-" + Random(Letters, 4);
        }
        while (_users.GetUserByName(name) != null);

        var pw = Random(Chars, 4) + "-" + Random(Chars, 4);
        var u = await _users.CreateUserAsync(name).ConfigureAwait(false);
        await _users.ChangePassword(u.Id, pw).ConfigureAwait(false);
        u.SetPermission(PermissionKind.IsAdministrator, false);
        u.SetPermission(PermissionKind.IsHidden, true);
        u.SetPermission(PermissionKind.EnableContentDeletion, false);
        u.SetPermission(PermissionKind.EnableContentDownloading, false);
        u.SetPermission(PermissionKind.EnableSharedDeviceControl, false);
        u.SetPermission(PermissionKind.EnableRemoteControlOfOtherUsers, false);
        u.SetPermission(PermissionKind.EnableLiveTvManagement, false);
        u.SetPermission(PermissionKind.EnableCollectionManagement, false);
        u.SetPermission(PermissionKind.EnableSubtitleManagement, false);
        u.SetPermission(PermissionKind.EnablePublicSharing, false);
        u.MaxActiveSessions = 2;
        await _users.UpdateUserAsync(u).ConfigureAwait(false);

        var g = new Guest { UserId = u.Id, Name = name, Created = DateTime.UtcNow, Expires = DateTime.UtcNow.AddHours(hours) };
        GuestStore.Update(l =>
        {
            l.Add(g);
            return 0;
        });
        _log.LogInformation("Poyraz Tema: misafir hesabı açıldı: {Name} ({Hours} saat)", name, hours);
        return (g, pw);
    }

    public async Task<bool> Remove(Guid id)
    {
        var known = GuestStore.All().Any(g => g.UserId == id);
        if (!known)
        {
            return false;
        }

        try
        {
            if (_users.GetUserById(id) != null)
            {
                await _users.DeleteUserAsync(id).ConfigureAwait(false);
            }
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            _log.LogInformation("Poyraz Tema: misafir silinemedi: {Msg}", e.Message);
        }

        GuestStore.Update(l => l.RemoveAll(g => g.UserId == id));
        return true;
    }

    protected override async Task ExecuteAsync(CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            try
            {
                foreach (var g in GuestStore.All().Where(g => g.Expires <= DateTime.UtcNow).ToList())
                {
                    await Remove(g.UserId).ConfigureAwait(false);
                    _log.LogInformation("Poyraz Tema: süresi dolan misafir silindi: {Name}", g.Name);
                }
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                _log.LogWarning(e, "Poyraz Tema: misafir temizliği");
            }

            await Task.Delay(TimeSpan.FromMinutes(5), ct).ConfigureAwait(false);
        }
    }
}
