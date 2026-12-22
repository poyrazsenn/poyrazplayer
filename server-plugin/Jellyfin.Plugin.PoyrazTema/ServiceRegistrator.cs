using MediaBrowser.Controller;
using MediaBrowser.Controller.Plugins;
using Microsoft.Extensions.DependencyInjection;

namespace Jellyfin.Plugin.PoyrazTema;

public class ServiceRegistrator : IPluginServiceRegistrator
{
    public void RegisterServices(IServiceCollection serviceCollection, IServerApplicationHost applicationHost)
    {
        serviceCollection.AddSingleton<ThemeFinder>();
        serviceCollection.AddSingleton<PushService>();
        serviceCollection.AddHostedService(sp => sp.GetRequiredService<PushService>());
        serviceCollection.AddHostedService<AnnounceTrailers>();
        serviceCollection.AddHostedService<AnnounceLock>();
        serviceCollection.AddSingleton<GuestService>();
        serviceCollection.AddHostedService(sp => sp.GetRequiredService<GuestService>());
    }
}
