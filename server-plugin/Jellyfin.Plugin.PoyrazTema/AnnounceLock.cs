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
/// tüm sezon ve bölümlerine, sunucuda zaten olan dizide yalnızca yeni bölümlerine) "PoyrazYakinda" etiketi konur ve
/// bu etiket yönetici olmayan herkesin engellenen etiketlerinde durur. Jellyfin bu yüzden yapımı hiçbir uygulamaya vermez (liste, arama,
/// oynatma). Duyuru günü (sunucu saatiyle 00:00) etiket kalkar ve eklenme tarihi o an olur: dosya günler önce
/// yüklenmiş olsa da kullanıcı onu o gün gördüğü için her yerde "yeni eklendi" sayılır. Duyuru silinirse etiket hemen kalkar.
/// Duyurular, yapım açıldıysa açıldığı günün ertesi, sunucuda yoksa tarihten 30 gün sonra kapanır.
/// </summary>
public sealed class AnnounceLock : BackgroundService
{
    public const string Tag = "PoyrazYakinda";

    private static readonly SemaphoreSlim Wake = new(0, 1);
    private static volatile List<Announcement> _held = new();
    private static volatile HashSet<Guid> _heldItems = new();
    private static volatile List<Announcement> _due = new();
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

    /// <summary>Kilitli öğe mi (kimlik "N" biçiminde).</summary>
    public static bool IsHeldId(string id) => Guid.TryParse(id, out var g) && _heldItems.Contains(g);

    private static bool Match(BaseItem item, List<Announcement> list, HashSet<Guid> ids)
    {
        var ep = item as MediaBrowser.Controller.Entities.TV.Episode;
        var top = ep != null ? (BaseItem?)ep.Series : item;
        if (ids.Contains(item.Id) || (top != null && ids.Contains(top.Id)))
        {
            return true;
        }

        // Kilit turu daha geçmemiş olabilir: kimlikten bak. TMDB film ve dizi numaralarını ayrı sayar (1399 hem bir film hem
        // bir dizi); sunucuda zaten olan dizide yalnızca yeni bölümler duyuruya girer.
        return top != null
            && top.ProviderIds.TryGetValue("Tmdb", out var s)
            && int.TryParse(s, NumberStyles.Integer, CultureInfo.InvariantCulture, out var id)
            && list.Any(a => a.TmdbId == id && (a.Kind == "tv") == (top is MediaBrowser.Controller.Entities.TV.Series)
                && (ep == null || !a.Open.Contains(AnnounceScope.Key(ep))));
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
                    _log.LogWarning(e, Dil.T("Poyraz Tema: duyuru kilidi", "Poyraz Tema: announcement lock"));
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
        _held = active.Where(a => a.DateValue is DateTime d && today < d).ToList();
        _due = active.Where(a => a.DateValue is DateTime d && today >= d).ToList();

        var lockIds = new HashSet<Guid>();
        var close = new List<string>();
        var release = new List<(Announcement A, List<BaseItem> Tops)>();
        var dueIds = new HashSet<Guid>();
        foreach (var a in active)
        {
            ct.ThrowIfCancellationRequested();
            var date = a.DateValue;
            var covered = Find(_library, a).Select(t => (Top: t, Items: AnnounceScope.Covered(a, t))).ToList();

            // sunucuda zaten olan dizinin günü gelse de yeni bölümü daha eklenmemişse beklenir
            var arrived = covered.Where(c => AnnounceScope.Files(c.Items).Count > 0).ToList();
            if (date is DateTime d1 && today < d1)
            {
                lockIds.UnionWith(covered.SelectMany(c => c.Items).Select(i => i.Id));
            }
            else if (date == null || (arrived.Count == 0 && date.Value.AddDays(30) < today))
            {
                close.Add(a.Id);
            }
            else if (arrived.Count > 0)
            {
                dueIds.UnionWith(arrived.SelectMany(c => c.Items).Select(i => i.Id));
                if (a.Released.Length == 0)
                {
                    release.Add((a, arrived.Select(c => c.Top).ToList()));
                }
                else if (string.CompareOrdinal(a.Released, today.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)) < 0)
                {
                    close.Add(a.Id);
                }
                else
                {
                    // o sırada süren bir kütüphane taraması eski tarihi geri yazmış olabilir: gün boyunca düzelt
                    foreach (var c in arrived.Where(c => AnnounceScope.Files(c.Items).Any(i => i.DateCreated.ToLocalTime().Date < today)))
                    {
                        await MarkNew(a, c.Top, today, ct).ConfigureAwait(false);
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
                if (Label(it, lockIds) is string name)
                {
                    _log.LogInformation(Dil.T("Poyraz Tema: {Name} duyuru gününe kadar kilitlendi", "Poyraz Tema: {Name} is locked until its announcement day"), name);
                }
            }
        }

        // artık kilitli olmaması gerekenlerin (günü geldi, duyuru silindi) etiketini kaldır
        var tagged = _library.GetItemList(new InternalItemsQuery
        {
            Tags = new[] { Tag },
            Recursive = true,
        });
        var opened = tagged.Where(i => !lockIds.Contains(i.Id)).ToList();
        var openedIds = opened.Select(i => i.Id).ToHashSet();
        foreach (var it in opened)
        {
            it.Tags = it.Tags.Where(t => !string.Equals(t, Tag, StringComparison.OrdinalIgnoreCase)).ToArray();
            await it.UpdateToRepositoryAsync(ItemUpdateType.MetadataEdit, ct).ConfigureAwait(false);
            if (Label(it, openedIds) is string name)
            {
                _log.LogInformation(Dil.T("Poyraz Tema: {Name} erişime açıldı", "Poyraz Tema: {Name} is now available"), name);
            }
        }

        // günü gelenler: eklenme tarihi bugün olsun, sonra "yayında" say (bildirim ve uygulama bunu bekler)
        foreach (var (a, tops) in release)
        {
            foreach (var t in tops)
            {
                await MarkNew(a, t, today, ct).ConfigureAwait(false);
            }

            var main = tops[0].Id.ToString("N", CultureInfo.InvariantCulture);
            AnnouncementStore.Update(l =>
            {
                l.Where(x => x.Id == a.Id && !x.Done).ToList().ForEach(x =>
                {
                    x.ItemId = main;
                    x.Released = today.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
                });
                return true;
            });
            _log.LogInformation(Dil.T("Poyraz Tema: {Title} yayında", "Poyraz Tema: {Title} is out"), a.Title);
        }
    }

    /// <summary>Günlükteki ad: film ya da dizi; dizinin yalnızca bir kısmıysa "Dizi 3x5". Üstü zaten yazılanlar için null.</summary>
    private static string? Label(BaseItem it, HashSet<Guid> all) => it switch
    {
        MediaBrowser.Controller.Entities.TV.Season => null,
        MediaBrowser.Controller.Entities.TV.Episode e => all.Contains(e.SeriesId) ? null : $"{e.SeriesName} {AnnounceScope.Key(e)}",
        _ => it.Name,
    };

    /// <summary>
    /// Günü gelen yapımın eklenme tarihini şimdiye çeker: dosyası günler önce yüklenmiş olsa da kullanıcı onu bugün görüyor.
    /// Sunucuda zaten olan dizide yalnızca yeni bölümlere dokunur, eskiler "yeni eklendi" diye çıkmaz.
    /// </summary>
    private async Task MarkNew(Announcement a, BaseItem top, DateTime today, CancellationToken ct)
    {
        // güncel kopyayla çalış: baştaki kopyada kilit etiketi hâlâ duruyor, kaydedilirse geri gelir
        top = _library.GetItemById(top.Id) ?? top;
        var now = DateTime.UtcNow;
        var items = AnnounceScope.Covered(a, top);
        foreach (var x in items)
        {
            x.Tags = x.Tags.Where(t => !string.Equals(t, Tag, StringComparison.OrdinalIgnoreCase)).ToArray();
            if (x is Folder f)
            {
                f.DateLastMediaAdded = now;
            }
            else if (x.DateCreated.ToLocalTime().Date >= today)
            {
                continue; // zaten bugün eklenmiş
            }

            x.DateCreated = now;
            await x.UpdateToRepositoryAsync(ItemUpdateType.MetadataEdit, ct).ConfigureAwait(false);
        }

        if (top is Folder series && !items.Any(i => i.Id == top.Id))
        {
            series.DateLastMediaAdded = now;
            await series.UpdateToRepositoryAsync(ItemUpdateType.MetadataEdit, ct).ConfigureAwait(false);
        }
    }

    /// <summary>
    /// Duyurunun sunucudaki karşılığı: TMDB kimliği, yoksa IMDb kimliği, yoksa adı (ya da özgün adı) ve yılı tutan,
    /// başka bir TMDB kimliği taşımayan yapım (dosya TMDB'yle tanımlanmamış olsa da kilitlensin).
    /// </summary>
    public static List<BaseItem> Find(ILibraryManager library, Announcement a)
    {
        var kind = new[] { a.Kind == "tv" ? BaseItemKind.Series : BaseItemKind.Movie };
        var tmdb = a.TmdbId.ToString(CultureInfo.InvariantCulture);
        var found = library.GetItemList(new InternalItemsQuery
        {
            IncludeItemTypes = kind,
            HasAnyProviderId = new Dictionary<string, string> { ["Tmdb"] = tmdb },
            Recursive = true,
        }).ToList();

        if (a.ImdbId.Length > 0)
        {
            found.AddRange(library.GetItemList(new InternalItemsQuery
            {
                IncludeItemTypes = kind,
                HasAnyProviderId = new Dictionary<string, string> { ["Imdb"] = a.ImdbId },
                Recursive = true,
            }));
        }

        var names = new[] { a.Title, a.OriginalTitle }.Select(Norm).Where(n => n.Length > 0).Distinct().ToList();
        foreach (var n in new[] { a.Title, a.OriginalTitle }.Where(t => t.Length > 0).Distinct())
        {
            foreach (var it in library.GetItemList(new InternalItemsQuery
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
