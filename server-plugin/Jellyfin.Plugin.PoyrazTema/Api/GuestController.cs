using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace Jellyfin.Plugin.PoyrazTema.Api;

/// <summary>Yönetici: misafir hesapları (Poyraz Player → Birlikte izle → Misafir hesabı).</summary>
[ApiController]
[Route("PoyrazTema/Guest")]
[Authorize(Policy = "RequiresElevation")]
public class GuestController : ControllerBase
{
    private readonly GuestService _guests;

    public GuestController(GuestService guests)
    {
        _guests = guests;
    }

    public sealed class GuestBody
    {
        public int Hours { get; set; } = 24;
    }

    [HttpGet]
    public ActionResult List() => Ok(GuestStore.All().Select(g => new { g.UserId, g.Name, g.Created, g.Expires }));

    [HttpPost]
    public async Task<ActionResult> Create([FromBody] GuestBody b)
    {
        if (b.Hours is < 1 or > 24 * 30)
        {
            return BadRequest("Süre 1 saat ile 30 gün arasında olmalı.");
        }

        if (GuestStore.All().Count >= 10)
        {
            return BadRequest("En fazla 10 misafir hesabı olabilir.");
        }

        var (g, pw) = await _guests.Create(b.Hours).ConfigureAwait(false);
        return Ok(new { g.UserId, g.Name, Password = pw, g.Expires });
    }

    [HttpDelete("{id}")]
    public async Task<ActionResult> Delete([FromRoute] Guid id)
        => await _guests.Remove(id).ConfigureAwait(false) ? NoContent() : NotFound();
}
