using System.Globalization;

namespace Jellyfin.Plugin.PoyrazTema;

/// <summary>
/// Panoda ve günlükte görünen yazılar: dil Türkçeyse Türkçe, değilse İngilizce. Jellyfin 12, istek sırasında tarayıcının,
/// arka planda sunucunun dilini CurrentUICulture'a koyuyor.
/// Ayar sayfasında görünen nedenler (BadRequest, kayıtlardaki Message…) Türkçe kalır, onları sayfa çevirir (configPage.html).
/// </summary>
internal static class Dil
{
    public static string T(string tr, string en) => CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "tr" ? tr : en;

    /// <summary>Günlüğe yazılan hata nedeni; kendi yazdıklarımız çevrilir, gerisi (yt-dlp, .NET) olduğu gibi kalır.</summary>
    public static string Neden(Exception e) => e.Message switch
    {
        "İndirilemedi." => T(e.Message, "The download failed."),
        "Klasör bulunamadı." => T(e.Message, "The folder wasn't found."),
        "Klasöre yazılamıyor (medya klasörü salt okunur bağlanmış olabilir)." => T(e.Message, "Can't write to the folder (the media folder may be mounted read-only)."),
        "yt-dlp başlatılamadı" => T(e.Message, "yt-dlp couldn't be started"),
        "yt-dlp hatası" => T(e.Message, "yt-dlp error"),
        var m => m,
    };
}
