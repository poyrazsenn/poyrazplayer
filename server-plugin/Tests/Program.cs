using System.Globalization;
using Jellyfin.Plugin.PoyrazTema;

var bad = 0;
void Check(string name, bool ok, object? info = null)
{
    Console.WriteLine((ok ? "✓ " : "✗ HATA: ") + name + (ok ? string.Empty : " — " + info));
    bad += ok ? 0 : 1;
}

Candidate C(string title, long views = 1_000_000, double sec = 130) => new("abcdefghijk", title, sec, views, "x");
double Tr(string title, string name, int? year = null, bool series = false, string? original = null, long views = 1_000_000) =>
    Scoring.ScoreTrailer(C(title, views), original == null ? new[] { name } : new[] { original, name }, year, series);
double Th(string title, string name, int? year = null, bool series = false, double sec = 90, long views = 100_000) =>
    Scoring.Score(C(title, views, sec), new[] { name }, year, 30, 360, series);
void Takes(string title, string name, int? year = null, bool series = false, string? original = null) =>
    Check($"fragman alınır: {name} ← {title}", Tr(title, name, year, series, original) >= 60, Tr(title, name, year, series, original));
void Refuses(string title, string name, int? year = null, bool series = false, string? original = null) =>
    Check($"fragman alınmaz: {name} ← {title}", Tr(title, name, year, series, original) < 60, Tr(title, name, year, series, original));

// sunucunun dili ne olursa olsun aynı sonuç
foreach (var culture in new[] { "", "tr-TR", "de-DE" })
{
    CultureInfo.CurrentCulture = CultureInfo.CurrentUICulture = new CultureInfo(culture);
    Check($"[{culture}] büyük harf, aksan, noktalama", Scoring.Norm("GECİKMİŞ: Bölüm II – Ocean's IŞIĞI") == " gecikmis bolum 2 oceans isigi ", Scoring.Norm("GECİKMİŞ: Bölüm II – Ocean's IŞIĞI"));
}

foreach (var (culture, want) in new[] { ("tr-TR", "tr"), ("tr", "tr"), ("en-US", "en"), ("de-DE", "en"), ("", "en") })
{
    CultureInfo.CurrentUICulture = new CultureInfo(culture);
    Check($"[{culture}] eklentinin dili: {want}", Dil.T("tr", "en") == want, Dil.T("tr", "en"));
}

Check("Japonca ad bozulmadan karşılaştırılır", Scoring.Norm("葬送のフリーレン") == Scoring.Norm("葬送のフリーレン 予告").Replace(" " + Scoring.Norm("予告").Trim() + " ", " "), Scoring.Norm("葬送のフリーレン 予告"));

// ---- fragman ----
Takes("Dune | Official Trailer", "Dune", 2021);
Takes("DUNE - OFFICIAL TRAILER (2021)", "Dune", 2021);
Takes("Ayla Fragman", "Ayla", 2017);
Takes("Kış Uykusu - Resmi Fragman", "Kış Uykusu", 2014, original: "Winter Sleep");
Takes("KIŞ UYKUSU FRAGMANI", "Kış Uykusu", 2014);
Takes("The Piano (1993) Official Trailer", "The Piano", 1993);
Takes("The Twilight Saga: Eclipse - Official Trailer", "The Twilight Saga: Eclipse", 2010);
Takes("The LEGO Movie - Official Trailer", "The Lego Movie", 2014);
Takes("Everything Everywhere All At Once | Official Trailer HD | A24", "Everything Everywhere All at Once", 2022);
Takes("1917 - Official Trailer [HD]", "1917", 2019);
Takes("Rocky II (1979) Official Trailer", "Rocky 2", 1979);
Takes("Dune: Part Two | Official Trailer", "Dune: Part Two", 2024);
Takes("Dark | Season 3 Trailer | Netflix", "Dark", 2017, series: true);
Takes("Breaking Bad Trailer (First Season)", "Breaking Bad", 2008, series: true);
Takes("葬送のフリーレン official trailer", "葬送のフリーレン", 2023, series: true);
Refuses("Moana 2 | Official Trailer", "Moana", 2016);
Refuses("Toy Story 4 | Official Trailer", "Toy Story 3", 2010);
Refuses("Dune: Part Two | Official Trailer 3", "Dune", 2021);
Refuses("Mulan (1998) Official Trailer", "Mulan", 2020);
Refuses("The Last Kingdom Official Trailer", "The Last of Us", 2023, series: true);
Refuses("The Last of Us Part II – Release Date Reveal Trailer | PS4", "The Last of Us", 2023, series: true);
Refuses("Avatar 3 - Concept Trailer (AI)", "Avatar 3", 2025);
Refuses("Dune Official Trailer REACTION", "Dune", 2021);
Refuses("WON'T YOU BE MY NEIGHBOR? - Official Trailer [HD] - In Select Theaters June 8", "You", 2018, series: true);
Refuses("Organize İşler Sazan Sarmalı - Fragman", "Organize İşler", 2005);
Refuses("Gibi 3. Sezon 3. Bölüm Fragmanı | EXXEN", "Gibi", 2021, series: true);
Refuses("Recep İvedik 8 | Resmi Fragman | Disney+", "Recep İvedik", 2008);
Refuses("Çığlık 6 | Scream 6 | Altyazılı Fragman 2", "Çığlık", 2022, original: "Scream");
Takes("JOKER | Official Trailer | Warner Bros. Middle East", "Joker", 2019);
Takes("Disney's Mulan (2020) Official Trailer Featuring Lea Salonga Singing Reflection", "Mulan", 2020);
Takes("DARK Season 1 Official Trailer # 2 (2017) Netflix Mystery TV Series HD", "Dark", 2017, series: true);
Takes("Mission: Impossible - Fallout (2018) - Official Trailer - Paramount Pictures", "Mission: Impossible - Fallout", 2018);
Check("dizinin filmi, dizinin fragmanından sonra gelir", Tr("El Camino: Bir Breaking Bad Filmi | Resmi Fragman | Netflix", "Breaking Bad", 2008, true, views: 5_000_000)
    < Tr("Breaking Bad Trailer (First Season)", "Breaking Bad", 2008, true));
Check("adı uzatan devam filmi, kendi fragmanından sonra gelir", Tr("Joker: Folie À Deux | Official Trailer", "Joker", 2019, views: 20_000_000) < Tr("JOKER - Final Trailer", "Joker", 2019));
Refuses("Dune full review", "Dune", 2021);
Check("çok uzun ya da çok kısa video fragman değil", Scoring.ScoreTrailer(C("Dune Official Trailer", sec: 1200), new[] { "Dune" }, 2021, false) < 0
    && Scoring.ScoreTrailer(C("Dune Official Trailer", sec: 12), new[] { "Dune" }, 2021, false) < 0);
Check("resmî fragman, hayran yapımından yüksek", Tr("Dune | Official Trailer", "Dune", 2021, views: 100_000) > Tr("Dune fan made trailer", "Dune", 2021, views: 50_000_000));
Check("kendi yılı, başka yılla birlikte yazılmışsa sorun değil", Tr("Mulan (2020) vs Mulan (1998) Official Trailer", "Mulan", 2020) >= 60);

// ---- tema müziği ----
Check("tema: doğru sonuç", Th("Game of Thrones Main Theme", "Game of Thrones", series: true) >= 75);
Check("tema: 'The' tek başına yapımın adı sayılmaz", Th("The Witcher Main Theme", "The Crown", series: true) == 0, Th("The Witcher Main Theme", "The Crown", series: true));
Check("tema: adında 'every' geçen film cezalanmaz", Th("Everything Everywhere All at Once Soundtrack - Main Title", "Everything Everywhere All at Once", 2022) >= 55);
Check("tema: 'The Hours' kendi adından ceza almaz", Th("The Hours Theme - Philip Glass", "The Hours", 2002) >= 55);
Check("tema: 'cover' reddedilir", Th("Game of Thrones Theme (Piano Cover)", "Game of Thrones", series: true) < 55);
Check("tema: 'Discovery' cover sayılmaz", Th("Star Trek Discovery Opening Theme", "Star Trek: Discovery", series: true) >= 75);
Check("tema: 'Lost' ile 'ost' karışmaz", Th("Lost OST", "Lost", series: true) - Th("Lost", "Lost", series: true) == 20, Th("Lost", "Lost", series: true));
Check("tema: Türkçe ekler tanınır", Th("Kurtlar Vadisi Jenerik Müziği", "Kurtlar Vadisi", series: true) >= 75);
Check("tema: yeniden basım yılı elemez", Th("Taxi Driver Main Theme (2016 Remaster)", "Taxi Driver", 1976) >= 55, Th("Taxi Driver Main Theme (2016 Remaster)", "Taxi Driver", 1976));
Check("tema: 10 saatlik sürüm reddedilir", Th("Dune Main Theme 10 Hours", "Dune", 2021, sec: 350) < 55);

// ---- bağlantı ----
foreach (var (url, id) in new (string, string?)[]
{
    ("https://www.youtube.com/watch?v=dQw4w9WgXcQ", "dQw4w9WgXcQ"),
    ("http://youtube.com/watch?feature=x&v=dQw4w9WgXcQ&t=3", "dQw4w9WgXcQ"),
    ("https://youtu.be/-Qw4w9WgXc_?si=abc", "-Qw4w9WgXc_"),
    ("https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ", "dQw4w9WgXcQ"),
    ("https://m.youtube.com/shorts/dQw4w9WgXcQ", "dQw4w9WgXcQ"),
    ("--exec=touch /tmp/x;youtube.com/watch?v=dQw4w9WgXcQ", null),
    ("--config-locations=/tmp/youtube.com", null),
    ("https://kotu.example/?u=youtube.com/watch?v=dQw4w9WgXcQ", null),
    ("https://www.youtube.com/watch?v=kisa", null),
    ("https://www.youtube.com/watch?v=dQw4w9WgXcQfazla", null),
    ("", null),
})
{
    Check($"YouTube kimliği: {url}", Scoring.VideoId(url) == id, Scoring.VideoId(url));
}

Check("elle bağlantı: yalnızca http(s)", Scoring.IsWebUrl(" https://vimeo.com/1 ") && !Scoring.IsWebUrl("--exec=id") && !Scoring.IsWebUrl("file:///etc/passwd")
    && !Scoring.IsWebUrl("ytsearch:x") && !Scoring.IsWebUrl(null));

// ---- kayıt dosyası ----
var dir = Directory.CreateTempSubdirectory("poyraz").FullName;
var path = Path.Combine(dir, "alt", "liste.json");
JsonFile<List<string>> Open() => new(() => path);
var f = Open();
Check("olmayan dosya boş liste", f.Read().Count == 0 && !File.Exists(path));
f.Update(l => { l.Add("bir"); return 0; });
f.Update(l => { l.Add("çğış"); return 0; });
Check("yazılan okunuyor, harfler okunur kalıyor", Open().Read().SequenceEqual(new[] { "bir", "çğış" }) && File.ReadAllText(path).Contains("çğış", StringComparison.Ordinal));
var stamp = File.GetLastWriteTimeUtc(path);
f.Update(l => l.Count);
Check("değişmeyen dosya yeniden yazılmıyor", File.GetLastWriteTimeUtc(path) == stamp);
File.WriteAllText(path, "[\"bir\", \"yar");
Check("yarım dosyada bellekteki sağlam hâl", f.Read().Count == 2);
Check("ve dosya onarılıyor", Open().Read().Count == 2 && File.Exists(path + ".bozuk"));
File.WriteAllText(path, string.Empty);
Check("yeniden başlayınca yarım dosya: bir önceki hâl (.bak)", Open().Read().SequenceEqual(new[] { "bir" }));
File.WriteAllText(path, "çöp");
File.WriteAllText(path + ".bak", "çöp");
Check("kurtarılamayan dosya kenara konur", Open().Read().Count == 0 && File.ReadAllText(path + ".bozuk") == "çöp" && !File.Exists(path));
f = Open();
f.Update(l => { l.Add("üç"); return 0; });
try
{
    f.Update<int>(l => { l.Clear(); throw new InvalidOperationException(); });
}
catch (InvalidOperationException)
{
}

Check("yarıda kalan değişiklik yazılmıyor", f.Read().Count == 1);
if (!OperatingSystem.IsWindows() && Environment.UserName != "root")
{
    File.SetUnixFileMode(path, UnixFileMode.None);
    Check("okunamayan dosyada bellekteki hâl", f.Read().Count == 1);
    File.Delete(path + ".bak");
    var threw = false;
    try
    {
        Open().Read();
    }
    catch (IOException)
    {
        threw = true;
    }

    Check("okunamıyor ve yedek yoksa 'boş' denmez, hata verilir", threw);
}

Directory.Delete(dir, true);
Console.WriteLine(bad == 0 ? "TAMAM" : $"{bad} HATA");
return bad == 0 ? 0 : 1;
