using System.Security.Cryptography;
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
    private static readonly JsonFile<List<Guest>> Db = new(() => Path.Combine(Plugin.Instance!.DataFolderPath, "guests.json"));

    /// <summary>Dosya okunamazsa IOException: boş liste dönse açık hesaplar unutulur, hiç silinmezdi.</summary>
    public static List<Guest> All() => Db.Read();

    public static T Update<T>(Func<List<Guest>, T> f) => Db.Update(f);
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
        var g = new Guest { UserId = u.Id, Name = name, Created = DateTime.UtcNow, Expires = DateTime.UtcNow.AddHours(hours) };

        // önce listeye: gerisi yarıda kalsa da hesap unutulmaz, süresi dolunca silinir
        GuestStore.Update(l =>
        {
            l.Add(g);
            return 0;
        });
        try
        {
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
            u.SetPreference(PreferenceKind.BlockedTags, new[] { AnnounceLock.Tag }); // duyurulan yapım misafire de o gün açılsın
            u.MaxActiveSessions = 2;
            await _users.UpdateUserAsync(u).ConfigureAwait(false);

            // Şifre en son: Jellyfin 12'de şifre ayrı bir kopyaya yazılıyor, ardından bu eski nesneyi kaydetmek onu siliyordu.
            await _users.ChangePassword(u.Id, pw).ConfigureAwait(false);
        }
        catch (Exception)
        {
            await Remove(u.Id).ConfigureAwait(false);
            throw;
        }

        _log.LogInformation(Dil.T("Poyraz Tema: misafir hesabı açıldı: {Name} ({Hours} saat)", "Poyraz Tema: guest account created: {Name} ({Hours} h)"), name, hours);
        return (g, pw);
    }

    /// <summary>Hesabı siler. Silinemezse listede kalır (beş dakikada bir yeniden denenir) ve o arada devre dışı bırakılır.</summary>
    public async Task<bool> Remove(Guid id)
    {
        if (!GuestStore.All().Any(g => g.UserId == id))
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
        catch (Exception e)
        {
            _log.LogWarning(Dil.T("Poyraz Tema: misafir silinemedi, yeniden denenecek: {Msg}", "Poyraz Tema: couldn't delete a guest account, will try again: {Msg}"), e.Message);
            var u = _users.GetUserById(id);
            if (u != null)
            {
                u.SetPermission(PermissionKind.IsDisabled, true);
                await _users.UpdateUserAsync(u).ConfigureAwait(false);
                return false;
            }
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
                foreach (var g in GuestStore.All())
                {
                    // 1.12 ve 1.13 misafirin şifresini kaydedemiyordu: verilen şifreyle girilemiyor, adını bilen şifresiz girebiliyordu
                    var open = _users.GetUserById(g.UserId) is { } u && string.IsNullOrEmpty(u.Password) && DateTime.UtcNow - g.Created > TimeSpan.FromMinutes(1);
                    if ((open || g.Expires <= DateTime.UtcNow) && await Remove(g.UserId).ConfigureAwait(false))
                    {
                        _log.LogInformation(Dil.T("Poyraz Tema: {Why} misafir silindi: {Name}", "Poyraz Tema: {Why} guest account deleted: {Name}"), open ? Dil.T("şifresiz kalmış", "passwordless") : Dil.T("süresi dolan", "expired"), g.Name);
                    }
                }
            }

            // Buradan sızan hata yalnızca bu hizmeti değil, bütün Jellyfin'i durdurur (.NET'in varsayılanı).
            catch (Exception e) when (!ct.IsCancellationRequested)
            {
                _log.LogWarning(e, Dil.T("Poyraz Tema: misafir temizliği", "Poyraz Tema: guest cleanup"));
            }

            await Task.Delay(TimeSpan.FromMinutes(5), ct).ConfigureAwait(false);
        }
    }
}
