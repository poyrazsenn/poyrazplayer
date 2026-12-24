using System.Text.Json;
using System.Text.RegularExpressions;

namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>Seerr'den bir yapımın ek bilgileri: YouTube fragmanı, özgün adı, IMDb kimliği.</summary>
public sealed record SeerrInfo(string Trailer, string Original, string Imdb)
{
    private static readonly Regex Yt = new(@"^https://www\.youtube\.com/watch\?v=[A-Za-z0-9_-]{6,20}$", RegexOptions.Compiled);
    private static readonly Regex ImdbRe = new(@"^tt\d{5,10}$", RegexOptions.Compiled);

    /// <summary>Seerr bağlı değilse ya da ulaşılamazsa null; Seerr yapımı tanımıyorsa boş bilgi (bir daha sorulmasın).</summary>
    public static async Task<SeerrInfo?> Fetch(IHttpClientFactory http, string kind, int tmdb, CancellationToken ct)
    {
        var cfg = Plugin.Instance?.Configuration;
        var url = (cfg?.SeerrUrl ?? string.Empty).Trim().TrimEnd('/');
        var key = (cfg?.SeerrApiKey ?? string.Empty).Trim();
        if (!url.StartsWith("http", StringComparison.OrdinalIgnoreCase) || key.Length == 0)
        {
            return null;
        }

        try
        {
            var tv = kind == "tv";
            using var req = new HttpRequestMessage(HttpMethod.Get, $"{url}/api/v1/{(tv ? "tv" : "movie")}/{tmdb}");
            req.Headers.Add("X-Api-Key", key);
            var c = http.CreateClient();
            c.Timeout = TimeSpan.FromSeconds(10);
            using var r = await c.SendAsync(req, ct).ConfigureAwait(false);
            if (r.StatusCode == System.Net.HttpStatusCode.NotFound)
            {
                return new SeerrInfo(string.Empty, string.Empty, string.Empty);
            }

            if (!r.IsSuccessStatusCode)
            {
                return null;
            }

            using var doc = JsonDocument.Parse(await r.Content.ReadAsStringAsync(ct).ConfigureAwait(false));
            var root = doc.RootElement;
            string S(JsonElement e, string name) => e.ValueKind == JsonValueKind.Object && e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() ?? string.Empty : string.Empty;

            var trailer = string.Empty;
            if (root.TryGetProperty("relatedVideos", out var vids) && vids.ValueKind == JsonValueKind.Array)
            {
                foreach (var v in vids.EnumerateArray())
                {
                    var u = S(v, "url");
                    if (S(v, "type") == "Trailer" && Yt.IsMatch(u))
                    {
                        trailer = u;
                        break;
                    }
                }
            }

            var original = S(root, tv ? "originalName" : "originalTitle");
            var imdb = S(root, "imdbId");
            if (imdb.Length == 0 && root.TryGetProperty("externalIds", out var ext))
            {
                imdb = S(ext, "imdbId");
            }

            return new SeerrInfo(trailer, original.Length > 200 ? string.Empty : original, ImdbRe.IsMatch(imdb) ? imdb : string.Empty);
        }
        catch (Exception e) when (e is HttpRequestException or JsonException or UriFormatException or InvalidOperationException or NotSupportedException
            || (e is TaskCanceledException && !ct.IsCancellationRequested))
        {
            return null;
        }
    }
}
