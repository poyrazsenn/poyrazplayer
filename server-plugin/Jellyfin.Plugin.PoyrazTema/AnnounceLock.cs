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
/// oynatma). Duyuru günü (sunucu saatiyle 00:00) etiket kalkar ve eklenme tarihi o an olur: dosya günler önce
/// yüklenmiş olsa da kullanıcı onu o gün gördüğü için her yerde "yeni eklendi" sayılır. Duyuru silinirse etiket hemen kalkar.
/// Duyurular, yapım açıldıysa açıldığı günün ertesi, sunucuda yoksa tarihten 30 gün sonra kapanır.
/// </summary>
public sealed class AnnounceLock : BackgroundService
{
    public const string Tag = "PoyrazYakinda";

    private static readonly SemaphoreSlim Wake = new(0, 1);
    // TMDB film ve dizi numaralarını ayrı sayar: 1399 hem bir film hem bir dizi. Türüyle birlikte tutulur.
    private static volatile HashSet<(bool Tv, int Id)> _held = new();
    private static volatile HashSet<Guid> _heldItems = new();
    private static volatile HashSet<(bool Tv, int Id)> _due = new();
    private static volatile HashSet<Guid> _dueItems = new();
    private readonly ILibraryManager _library;
    private readonly IUserManager _users;
    private readonly IHttpClientFactory _http;
    private readonly ILogger<AnnounceLock> _log;
    private DateTime _infoNext = DateTime.MinValue;

    public AnnounceLock(ILibraryManager library, IUserManager users, IHttpClientFactory http, ILogger<AnnounceLock> log)
    {
        _library = library;
        _users = users;
        _http = http;
        _log = log;
    }

    /// <summary>Tarihi gelmemiş duyuruların TMDB kimlikleri (bildirimlerde "yeni eklendi" denmesin).</summary>
    public static bool IsHeld(BaseItem item) => Match(item, _held, _heldItems);

    /// <summary>Günü gelmiş duyurunun yapımı: bildirimi "Sunucuna eklendi" olarak duyuru tarafı gönderir, ayrıca
    /// "yeni film eklendi" denmesin.</summary>
    public static bool IsDue(BaseItem item) => Match(item, _due, _dueItems);

    private static bool Match(BaseItem item, HashSet<(bool Tv, int Id)> tmdb, HashSet<Guid> ids)
    {
        var top = item is MediaBrowser.Controller.Entities.TV.Episode e ? (BaseItem?)e.Series : item;
        if (ids.Contains(item.Id) || (top != null && ids.Contains(top.Id)))
        {
            return true;
        }

        return top != null
            && top.ProviderIds.TryGetValue("Tmdb", out var s)
            && int.TryParse(s, NumberStyles.Integer, CultureInfo.InvariantCulture, out var id)
            && tmdb.Contains((top is MediaBrowser.Controller.Entities.TV.Series, id));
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

                // Buradan sızan hata yalnızca bu hizmeti değil, bütün Jellyfin'i durdurur (.NET'in varsayılanı).
                catch (Exception e) when (!ct.IsCancellationRequested)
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
            // sunucu kapanıyor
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

        // özgün ad ve IMDb kimliği eklenirken alınamadıysa Seerr'den tamamla (ulaşılamazsa yarım saatte bir dene)
        foreach (var a in active.Where(a => !a.InfoFetched && DateTime.UtcNow >= _infoNext))
        {
            var info = await SeerrInfo.Fetch(_http, a.Kind, a.TmdbId, ct).ConfigureAwait(false);
            if (info == null)
            {
                _infoNext = DateTime.UtcNow.AddMinutes(30);
                break;
            }

            AnnouncementStore.Update(l =>
            {
                foreach (var x in l.Where(x => x.Id == a.Id))
                {
                    x.InfoFetched = true;
                    x.OriginalTitle = info.Original;
                    x.ImdbId = info.Imdb;
                    if (string.IsNullOrEmpty(x.TrailerUrl))
                    {
                        x.TrailerUrl = info.Trailer;
                    }
                }

                return 0;
            });
        }

        active = AnnouncementStore.All().Where(a => !a.Done).ToList();
        _held = active.Where(a => a.DateValue is DateTime d && today < d).Select(a => (a.Kind == "tv", a.TmdbId)).ToHashSet();
        _due = active.Where(a => a.DateValue is DateTime d && today >= d).Select(a => (a.Kind == "tv", a.TmdbId)).ToHashSet();

        var lockIds = new HashSet<Guid>();
        var close = new List<string>();
        var release = new List<(Announcement A, List<BaseItem> Items)>();
        var dueIds = new HashSet<Guid>();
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
            else if (date == null || (found.Count == 0 && date.Value.AddDays(30) < today))
            {
                close.Add(a.Id);
            }
            else if (found.Count > 0)
            {
                found.ForEach(i => dueIds.Add(i.Id));
                if (a.Released.Length == 0)
                {
                    release.Add((a, found));
                }
                else if (string.CompareOrdinal(a.Released, today.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)) < 0)
                {
                    close.Add(a.Id);
                }
                else
                {
                    // o sırada süren bir kütüphane taraması eski tarihi geri yazmış olabilir: gün boyunca düzelt
                    foreach (var it in found.Where(i => i.DateCreated.ToLocalTime().Date < today))
                    {
                        await MarkNew(_library.GetItemById(it.Id) ?? it, today, ct).ConfigureAwait(false);
                    }
                }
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
        _dueItems = dueIds;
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

        // günü gelenler: eklenme tarihi bugün olsun, sonra "yayında" say (bildirim ve uygulama bunu bekler)
        foreach (var (a, items) in release)
        {
            foreach (var it in items)
            {
                // güncel kopyayla çalış: baştaki kopyada kilit etiketi hâlâ duruyor, kaydedilirse geri gelir
                await MarkNew(_library.GetItemById(it.Id) ?? it, today, ct).ConfigureAwait(false);
            }

            var main = items[0].Id.ToString("N", CultureInfo.InvariantCulture);
            AnnouncementStore.Update(l =>
            {
                l.Where(x => x.Id == a.Id && !x.Done).ToList().ForEach(x =>
                {
                    x.ItemId = main;
                    x.Released = today.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
                });
                return true;
            });
            _log.LogInformation("Poyraz Tema: {Title} yayında", a.Title);
        }
    }

    /// <summary>Daha önce yüklenmiş yapımın (dizide bölümleriyle) eklenme tarihini şimdiye çeker.</summary>
    private static async Task MarkNew(BaseItem it, DateTime today, CancellationToken ct)
    {
        var now = DateTime.UtcNow;
        var all = new List<BaseItem>();
        if (it is Folder f)
        {
            f.DateLastMediaAdded = now;
            all.AddRange(f.GetRecursiveChildren());
        }

        all.Add(it);
        foreach (var x in all)
        {
            x.Tags = x.Tags.Where(t => !string.Equals(t, Tag, StringComparison.OrdinalIgnoreCase)).ToArray();
            if (x.DateCreated.ToLocalTime().Date >= today && x is not Folder)
            {
                continue; // zaten bugün eklenmiş
            }

            x.DateCreated = now;
            await x.UpdateToRepositoryAsync(ItemUpdateType.MetadataEdit, ct).ConfigureAwait(false);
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
                var nameHit = names.Contains(Norm(it.Name)) || names.Contains(Norm(it.OriginalTitle));
                var yearOk = a.Year == null || it.ProductionYear == null || Math.Abs(it.ProductionYear.Value - a.Year.Value) <= 1;
                if (!otherTmdb && nameHit && yearOk)
                {
                    found.Add(it);
                }
            }
        }

        return found.DistinctBy(i => i.Id).ToList();
    }

    /// <summary>Karşılaştırma için ad: küçük harf, aksansız, yalnızca harf ve rakam ("Rocky II" = "Rocky 2").</summary>
    private static string Norm(string? s) => Scoring.Norm(s ?? string.Empty).Replace(" ", string.Empty, StringComparison.Ordinal);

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
