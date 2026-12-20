using System.Globalization;
using Jellyfin.Data;
using Jellyfin.Data.Enums;
using Jellyfin.Database.Implementations.Enums;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Library;
using MediaBrowser.Model.Entities;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>
/// Duyurulan yapım tarihinden önce sunucuya eklenirse, o gün gelene kadar kilitli tutar: yapıma (dizide
/// tüm sezon ve bölümlerine) "PoyrazYakinda" etiketi konur ve bu etiket yönetici olmayan herkesin
/// engellenen etiketlerinde durur. Jellyfin bu yüzden yapımı hiçbir uygulamaya vermez (liste, arama,
/// oynatma). Duyuru günü (sunucu saatiyle 00:00) etiket kalkar; duyuru silinirse hemen kalkar.
/// Duyurular, yapım kütüphanedeyse günün ertesi, değilse tarihten 30 gün sonra kapanır.
/// </summary>
public sealed class AnnounceLock : BackgroundService
{
    public const string Tag = "PoyrazYakinda";

    private static readonly SemaphoreSlim Wake = new(0, 1);
    private static volatile HashSet<int> _held = new();
    private static volatile HashSet<Guid> _heldItems = new();
    private readonly ILibraryManager _library;
    private readonly IUserManager _users;
    private readonly IHttpClientFactory _http;
    private readonly ILogger<AnnounceLock> _log;

    public AnnounceLock(ILibraryManager library, IUserManager users, IHttpClientFactory http, ILogger<AnnounceLock> log)
    {
        _library = library;
        _users = users;
        _http = http;
        _log = log;
    }

    /// <summary>Tarihi gelmemiş duyuruların TMDB kimlikleri (bildirimlerde "yeni eklendi" denmesin).</summary>
    public static bool IsHeld(BaseItem item)
    {
        var top = item is MediaBrowser.Controller.Entities.TV.Episode e ? (BaseItem?)e.Series : item;
        if (_heldItems.Contains(item.Id) || (top != null && _heldItems.Contains(top.Id)))
        {
            return true;
        }

        return top != null
            && top.ProviderIds.TryGetValue("Tmdb", out var s)
            && int.TryParse(s, NumberStyles.Integer, CultureInfo.InvariantCulture, out var id)
            && _held.Contains(id);
    }

    public static void Kick()
    {
        try
        {
            Wake.Release();
        }
        catch (SemaphoreFullException)
        {
        }
    }

    protected override async Task ExecuteAsync(CancellationToken ct)
    {
        // eklenen/güncellenen öğe (TMDB kimliği genelde güncellemede gelir): hemen bak
        void OnItem(object? s, ItemChangeEventArgs e) => Kick();
        _library.ItemAdded += OnItem;
        _library.ItemUpdated += OnItem;
        try
        {
            while (!ct.IsCancellationRequested)
            {
                try
                {
                    await Run(ct).ConfigureAwait(false);
                }
                catch (Exception e) when (e is not OperationCanceledException)
                {
                    _log.LogWarning(e, "Poyraz Tema: duyuru kilidi");
                }

                await Wake.WaitAsync(TimeSpan.FromSeconds(60), ct).ConfigureAwait(false);

                // tarama sırasında art arda gelen olayları topla
                await Task.Delay(TimeSpan.FromSeconds(3), ct).ConfigureAwait(false);
            }
        }
        catch (OperationCanceledException)
        {
        }
        finally
        {
            _library.ItemAdded -= OnItem;
            _library.ItemUpdated -= OnItem;
        }
    }

    private async Task Run(CancellationToken ct)
    {
        var today = DateTime.Now.Date;
        var active = AnnouncementStore.All().Where(a => !a.Done).ToList();

        // eski duyurular: özgün ad ve IMDb kimliğini Seerr'den bir kez tamamla
        foreach (var a in active.Where(a => !a.InfoFetched))
        {
            var info = await SeerrInfo.Fetch(_http, a.Kind, a.TmdbId, ct).ConfigureAwait(false);
            AnnouncementStore.Update(l =>
            {
                foreach (var x in l.Where(x => x.Id == a.Id))
                {
                    x.InfoFetched = true;
                    if (info != null)
                    {
                        x.OriginalTitle = info.Original;
                        x.ImdbId = info.Imdb;
                        if (string.IsNullOrEmpty(x.TrailerUrl))
                        {
                            x.TrailerUrl = info.Trailer;
                        }
                    }
                }

                return 0;
            });
        }

        active = AnnouncementStore.All().Where(a => !a.Done).ToList();
        _held = active.Where(a => a.DateValue is DateTime d && today < d).Select(a => a.TmdbId).ToHashSet();

        var lockIds = new HashSet<Guid>();
        var close = new List<string>();
        foreach (var a in active)
        {
            ct.ThrowIfCancellationRequested();
            var date = a.DateValue;
            var found = Find(a);

            if (found.Count > 0 && date is DateTime d1 && today < d1)
            {
                foreach (var it in found)
                {
                    lockIds.Add(it.Id);
                    if (it is Folder f)
                    {
                        foreach (var c in f.GetRecursiveChildren())
                        {
                            lockIds.Add(c.Id);
                        }
                    }
                }
            }
            else if (found.Count > 0 ? date == null || today > date.Value : date == null || date.Value.AddDays(30) < today)
            {
                close.Add(a.Id);
            }
        }

        if (close.Count > 0)
        {
            AnnouncementStore.Update(l =>
            {
                l.Where(x => close.Contains(x.Id)).ToList().ForEach(x => x.Done = true);
                return true;
            });
        }

        _heldItems = lockIds;
        if (lockIds.Count > 0)
        {
            await EnsureBlocked().ConfigureAwait(false);
        }

        // kilitlenecekleri etiketle
        foreach (var id in lockIds)
        {
            var it = _library.GetItemById(id);
            if (it != null && !it.Tags.Contains(Tag, StringComparer.OrdinalIgnoreCase))
            {
                it.Tags = it.Tags.Append(Tag).ToArray();
                await it.UpdateToRepositoryAsync(ItemUpdateType.MetadataEdit, ct).ConfigureAwait(false);
                if (it is not MediaBrowser.Controller.Entities.TV.Episode and not MediaBrowser.Controller.Entities.TV.Season)
                {
                    _log.LogInformation("Poyraz Tema: {Name} duyuru gününe kadar kilitlendi", it.Name);
                }
            }
        }

        // artık kilitli olmaması gerekenlerin (günü geldi, duyuru silindi) etiketini kaldır
        var tagged = _library.GetItemList(new InternalItemsQuery
        {
            Tags = new[] { Tag },
            Recursive = true,
        });
        foreach (var it in tagged.Where(i => !lockIds.Contains(i.Id)))
        {
            it.Tags = it.Tags.Where(t => !string.Equals(t, Tag, StringComparison.OrdinalIgnoreCase)).ToArray();
            await it.UpdateToRepositoryAsync(ItemUpdateType.MetadataEdit, ct).ConfigureAwait(false);
            if (it is not MediaBrowser.Controller.Entities.TV.Episode and not MediaBrowser.Controller.Entities.TV.Season)
            {
                _log.LogInformation("Poyraz Tema: {Name} erişime açıldı", it.Name);
            }
        }
    }

    /// <summary>
    /// Duyurunun sunucudaki karşılığı: TMDB kimliği, yoksa IMDb kimliği, yoksa adı (ya da özgün adı) ve yılı tutan,
    /// başka bir TMDB kimliği taşımayan yapım (dosya TMDB'yle tanımlanmamış olsa da kilitlensin).
    /// </summary>
    private List<BaseItem> Find(Announcement a)
    {
        var kind = new[] { a.Kind == "tv" ? BaseItemKind.Series : BaseItemKind.Movie };
        var tmdb = a.TmdbId.ToString(CultureInfo.InvariantCulture);
        var found = _library.GetItemList(new InternalItemsQuery
        {
            IncludeItemTypes = kind,
            HasAnyProviderId = new Dictionary<string, string> { ["Tmdb"] = tmdb },
            Recursive = true,
        }).ToList();

        if (a.ImdbId.Length > 0)
        {
            found.AddRange(_library.GetItemList(new InternalItemsQuery
            {
                IncludeItemTypes = kind,
                HasAnyProviderId = new Dictionary<string, string> { ["Imdb"] = a.ImdbId },
                Recursive = true,
            }));
        }

        var names = new[] { a.Title, a.OriginalTitle }.Select(Norm).Where(n => n.Length > 0).Distinct().ToList();
        foreach (var n in new[] { a.Title, a.OriginalTitle }.Where(t => t.Length > 0).Distinct())
        {
            foreach (var it in _library.GetItemList(new InternalItemsQuery
            {
                IncludeItemTypes = kind,
                SearchTerm = n,
                Recursive = true,
                Limit = 30,
            }))
            {
                var otherTmdb = it.ProviderIds.TryGetValue("Tmdb", out var t) && !string.IsNullOrEmpty(t) && t != tmdb;
                var nameHit = names.Contains(Norm(it.Name)) || names.Contains(Norm(it.OriginalTitle ?? string.Empty));
                var yearOk = a.Year == null || it.ProductionYear == null || Math.Abs(it.ProductionYear.Value - a.Year.Value) <= 1;
                if (!otherTmdb && nameHit && yearOk)
                {
                    found.Add(it);
                }
            }
        }

        return found.DistinctBy(i => i.Id).ToList();
    }

    /// <summary>Karşılaştırma için ad: küçük harf, aksansız, yalnızca harf ve rakam.</summary>
    private static string Norm(string s)
    {
        var d = (s ?? string.Empty).ToLowerInvariant().Replace('ı', 'i').Normalize(System.Text.NormalizationForm.FormD);
        return new string(d.Where(char.IsLetterOrDigit).ToArray());
    }

    /// <summary>Yönetici olmayan her kullanıcının engellenen etiketlerinde kilit etiketi olsun.</summary>
    private async Task EnsureBlocked()
    {
        foreach (var u in _users.GetUsers().ToList())
        {
            if (u.HasPermission(PermissionKind.IsAdministrator))
            {
                continue;
            }

            var blocked = u.GetPreference(PreferenceKind.BlockedTags);
            if (!blocked.Contains(Tag, StringComparer.OrdinalIgnoreCase))
            {
                u.SetPreference(PreferenceKind.BlockedTags, blocked.Append(Tag).ToArray());
                await _users.UpdateUserAsync(u).ConfigureAwait(false);
            }
        }
    }
}
