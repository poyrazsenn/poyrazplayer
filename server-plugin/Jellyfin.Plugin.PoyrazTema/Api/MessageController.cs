using MediaBrowser.Controller.Library;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace Jellyfin.Plugin.PoyrazTema.Api;

/// <summary>Kullanıcılara mesaj: yönetici yazar, PushService zamanı gelince gönderir.</summary>
[ApiController]
[Route("PoyrazTema/Message")]
public class MessageController : ControllerBase
{
    private readonly PushService _push;
    private readonly IUserManager _users;

    public MessageController(PushService push, IUserManager users)
    {
        _push = push;
        _users = users;
    }

    public sealed class MessageBody
    {
        public string? Title { get; set; }

        public string? Body { get; set; }

        public List<string>? Users { get; set; }

        /// <summary>Gönderim zamanı; verilmezse hemen.</summary>
        public DateTimeOffset? At { get; set; }
    }

    [HttpGet]
    [Authorize(Policy = "RequiresElevation")]
    public ActionResult List() => Ok(MessageStore.All().OrderBy(m => m.Sent).ThenByDescending(m => m.At));

    [HttpPost]
    [Authorize(Policy = "RequiresElevation")]
    public ActionResult Add([FromBody] MessageBody b)
    {
        var now = DateTime.UtcNow;
        var m = new Message
        {
            Title = (b.Title ?? string.Empty).Trim(),
            Body = (b.Body ?? string.Empty).Trim(),
            Users = (b.Users ?? new()).Where(u => Guid.TryParse(u, out _)).Select(u => Guid.Parse(u).ToString("N")).Distinct().ToList(),
            At = b.At?.UtcDateTime ?? now,
        };
        if (m.Title.Length is 0 or > 60 || m.Body.Length > 200)
        {
            return BadRequest("Mesajın başlığı boş ya da mesaj çok uzun.");
        }

        // seçilen kullanıcı tanınmadıysa boş liste "herkes" sayılmasın
        if (b.Users is { Count: > 0 } && m.Users.Count == 0)
        {
            return BadRequest("Kullanıcı bulunamadı.");
        }

        if (m.At < now.AddMinutes(-5) || m.At > now.AddDays(366))
        {
            return BadRequest("Gönderim zamanı geçmişte ya da bir yıldan uzak.");
        }

        if (!(Plugin.Instance?.Configuration.Push ?? true))
        {
            return BadRequest("Bildirimler kapalı. Önce bu sayfadaki bildirim ayarını açıp kaydet.");
        }

        var error = MessageStore.Update(l =>
        {
            if (l.Count(x => !x.Sent) >= 20)
            {
                return "En fazla 20 mesaj sırada bekleyebilir.";
            }

            l.RemoveAll(x => x.Sent && x.At < now.AddDays(-90));
            l.Add(m);
            return string.Empty;
        });
        if (error.Length > 0)
        {
            return BadRequest(error);
        }

        var devices = _users.GetUsers().Where(u => m.VisibleTo(u.Id)).Sum(u => _push.Devices(u.Id).Count);
        return Ok(new { m.Id, m.At, Devices = devices });
    }

    /// <summary>Bekleyen mesaj gönderilmez; gönderilmiş mesaj uygulamadaki listeden de kalkar.</summary>
    [HttpDelete("{id}")]
    [Authorize(Policy = "RequiresElevation")]
    public ActionResult Remove([FromRoute] string id) => MessageStore.Update(l => l.RemoveAll(m => m.Id == id)) > 0 ? NoContent() : NotFound();

    /// <summary>Uygulama: bu kullanıcıya son 14 günde gelen mesajlar.</summary>
    [HttpGet("Mine")]
    [Authorize]
    public ActionResult Mine()
    {
        if (!Guid.TryParse(User.FindFirst("Jellyfin-UserId")?.Value, out var uid))
        {
            return Ok(Array.Empty<object>());
        }

        var since = DateTime.UtcNow.AddDays(-14);
        return Ok(MessageStore.All().Where(m => m.Sent && m.At > since && m.VisibleTo(uid)).OrderByDescending(m => m.At)
            .Select(m => new { m.Id, m.Title, m.Body, m.At }));
    }
}
