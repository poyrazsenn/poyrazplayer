using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace Jellyfin.Plugin.PoyrazTema.Api;

/// <summary>Bildirim durumu ve deneme bildirimi (yalnızca yönetici).</summary>
[ApiController]
[Route("PoyrazTema/Push")]
[Authorize(Policy = "RequiresElevation")]
public class PushController : ControllerBase
{
    private readonly PushService _push;

    public PushController(PushService push)
    {
        _push = push;
    }

    [HttpGet("Status")]
    public ActionResult Status()
    {
        return Ok(new
        {
            Enabled = Plugin.Instance?.Configuration.Push ?? true,
            Gateway = PushService.GatewayUrl,
            Users = _push.Status(),
        });
    }

    /// <summary>Bu sayfayı açan yöneticinin cihaz kayıtlarını sıfırla (bildirim iki kez geliyorsa).</summary>
    [HttpPost("Reset")]
    public async Task<ActionResult> Reset(CancellationToken ct)
    {
        if (!Guid.TryParse(User.FindFirst("Jellyfin-UserId")?.Value, out var uid))
        {
            return BadRequest("Kullanıcı bulunamadı.");
        }

        return Ok(new { Removed = await _push.Reset(uid, ct).ConfigureAwait(false) });
    }

    /// <summary>Bu sayfayı açan yöneticinin bütün cihazlarına deneme bildirimi.</summary>
    [HttpPost("Test")]
    public async Task<ActionResult> Test(CancellationToken ct)
    {
        var claim = User.FindFirst("Jellyfin-UserId")?.Value;
        if (!Guid.TryParse(claim, out var uid))
        {
            return BadRequest("Kullanıcı bulunamadı.");
        }

        if (PushService.GatewayUrl.Length == 0)
        {
            return BadRequest("Bildirim geçidi ayarlı değil.");
        }

        var (devices, sent) = await _push.Test(uid, ct).ConfigureAwait(false);
        return Ok(new { Devices = devices, Sent = sent });
    }
}
