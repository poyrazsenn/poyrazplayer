<h1>
  <img src="docs/logo.png" alt="Poyraz Player logo" height="28" style="vertical-align: middle;" />
  Poyraz Player
</h1>

English · [Türkçe](README.md)

Watch your own Jellyfin library on iPhone and iPad, and request what's missing without leaving the app. A clean iOS interface, a player that opens almost any file, and downloads for watching offline.

<p>
  <a href="https://apps.apple.com/app/id6846407249">App Store</a> ·
  <a href="#getting-started">Getting started</a> ·
  <a href="#features">Features</a> ·
  <a href="#add-poyraz-tema-to-your-server">Server plugin</a> ·
  <a href="#faq">FAQ</a>
</p>

<p align="center">
  <img src="docs/screens-en.png" alt="Poyraz Player: Home, Discover, Top 10 Today and the profile screen" width="900" />
</p>

## Getting started

<a href="https://apps.apple.com/app/id6846407249"><img height="60" alt="Download on the App Store" src="docs/app-store-badge.png"/></a>

1. Get Poyraz Player from the App Store.
2. Enter your server's address: something like `https://jellyfin.example.com` when you're away, or `http://192.168.1.10:8096` on your home network.
3. Sign in with your Jellyfin user name and password. That's it.

| What you need | |
| --- | --- |
| Device | iPhone or iPad with iOS / iPadOS 15 or later |
| Server | A [Jellyfin](https://jellyfin.org) server you have an account on |
| Optional | [Seerr](https://github.com/seerr-team/seerr) for requests, Discover and Top 10 Today |
| Price | Free, no ads |

If it isn't your server, ask the person who runs it for the address and an account. If they use Seerr, you can connect it under Profile → Seerr.

> Poyraz Player is not a content service. It contains no movies or shows and only plays what is on your server. It is an independent project and is not affiliated with the Jellyfin team.

## Features

### <img src="docs/readme_icons/home.svg" height="20" alt="" align="center" /> Home and discovery
- A large showcase, Continue Watching, My List, and what's new in each library
- Top 10 Today: the 10 movies and 10 shows the world is talking about, including ones you don't have[^seerr]
- Coming Soon: a calendar of new episodes for the shows you follow
- Coming to your server: titles your server's admin has announced, with their date and trailer[^tema]
- Collections in release order, with a "Watch in order" button
- Theme music and a background trailer on movie and show pages; trailers play without leaving the app[^tema]
- Similar titles, cast pages and filmographies; press and hold a card for a preview
- Filters and sorting in the library

### <img src="docs/readme_icons/requests.svg" height="20" alt="" align="center" /> Search and requests
- Search for movies, shows and people
- Titles that aren't on your server show up too; request them with one tap[^seerr]
- Discover: trending titles, popular movies and shows, and what's coming soon[^seerr]
- My Requests: the status of everything you asked for[^seerr]

### <img src="docs/readme_icons/playback.svg" height="20" alt="" align="center" /> Player
- MKV, HEVC, 4K, HDR and multichannel audio usually play as they are, so your server doesn't have to transcode
- HDR brightness on iPhones and iPads with an HDR screen; turn it on in Settings → Playback (iOS 16 or later)
- Audio language, playback speed, and a night mode that turns down loud sounds and brings dialogue forward
- Audio channels: pick stereo if dialogue is too quiet on headphones
- Subtitle language, timing adjustment and online subtitle search
- Subtitle style: size, color, background and position, including the black bar in widescreen movies
- Picture settings: brightness, contrast and saturation
- Change season or episode without leaving the player
- Skip intros and credits[^segment], move on to the next episode, resume where you left off
- Preview images on the timeline[^trickplay]

### <img src="docs/readme_icons/downloads.svg" height="20" alt="" align="center" /> Downloads and offline viewing
- An episode, a movie or a whole season, in original quality or 720p
- Downloads continue while your phone is locked and pick up where they stopped
- Switches to your downloads when you're offline; your progress goes to the server when you're back
- Send a movie to your iPad or other iPhone, too
- Delete after watching, and retry failed downloads with one tap

### <img src="docs/readme_icons/notifications.svg" height="20" alt="" align="center" /> Notifications
- When a new movie, or a new episode of a show you follow, is added to the server[^push]
- A reminder when a new episode of a show you follow airs within 24 hours[^push]
- Announcements from your server: "Coming December 25", "Postponed to January 15" and "Out today"[^push]
- A notification center in the app; choose what you hear about under Profile → Notifications

### <img src="docs/readme_icons/together.svg" height="20" alt="" align="center" /> Together
- Watch together: open a room and let a friend join from their own device. Play, pause and seeking happen for both of you at once
- Guest account: if it's your server, give a friend a temporary, watch-only account[^push]
- Remote control: control Jellyfin on your TV or computer from your phone

### <img src="docs/readme_icons/devices.svg" height="20" alt="" align="center" /> iPhone and iPad
- An interface made for iOS, with a wide, two-column layout on iPad
- Home Screen widget: Continue Watching
- Quick switching between servers and users, with profile photos
- Your preferences are kept in your Jellyfin account and come back when you sign in on a new device
- English, German and Turkish

### Supporter Pack
Poyraz Player is free and will stay free. If you'd like to support the project, there is a small one-time payment under Profile → Support the developer. It unlocks alternate app icons, color themes, home screens (Showcase, Today, Feed) and launch animations. No feature is locked behind it.

[^seerr]: If your server has Seerr.
[^tema]: More complete with the [Poyraz Tema](#add-poyraz-tema-to-your-server) plugin on the server.
[^push]: Needs the [Poyraz Tema](#add-poyraz-tema-to-your-server) plugin on the server.
[^segment]: Needs a plugin such as Intro Skipper on the server.
[^trickplay]: If preview images (trickplay) are enabled in the server's library settings.

## Add Poyraz Tema to your server

Poyraz Player works with a plain Jellyfin server. If you run the server, the free **Poyraz Tema** plugin (Jellyfin 12) adds:

- **Theme music and trailers:** Finds the missing ones and adds them to your server, so movie and show pages come alive.
- **Lock screen notifications:** What's been added, new episodes of the shows people follow, and episodes airing tomorrow. No Apple account, key or extra setup needed.
- **Coming to your server:** Pick a movie or show in the Dashboard and announce it as "on the server on December 25". Everyone sees it on Home, can watch its trailer, and gets a notification on the day. If you move the date, everyone is told it was postponed.
- **Locked until the day:** You can put an announced movie on the server early. Nobody but administrators can see or play it, and it unlocks by itself on the day.

**Install:** In Jellyfin, go to Dashboard → Plugins → Manage Repositories and add this address. Then install **Poyraz Tema** from the plugin list and restart Jellyfin:

```
https://raw.githubusercontent.com/poyrazsenn/poyrazplayer/plugin-repo/manifest.json
```

Its settings are under Dashboard → Plugins → Poyraz Tema: turn notifications on or off, send yourself a test notification, connect Seerr and manage announcements. The page follows your Jellyfin language: Turkish if Jellyfin is in Turkish, English otherwise.

<details>
<summary>How are notifications delivered, and is it safe?</summary>

They reach the phone through the Poyraz Push gateway, which holds Poyraz Player's Apple key:

```
Jellyfin + Poyraz Tema ──▶ Poyraz Push gateway ──▶ Apple ──▶ iPhone
```

- The phone's Apple push token is never written to Jellyfin; the server only keeps a key made for that device.
- The gateway does not store or log the text of notifications, and it has hourly and daily limits per device.
- Turning notifications off in the app deletes the device's record from the gateway.

Each user only hears about libraries they have access to.

</details>

## FAQ

<details>
<summary>There are no movies in the app. Where do I watch from?</summary>

Poyraz Player doesn't come with any content; it plays the movies and shows on your Jellyfin server. You can install Jellyfin on your own computer or server for free: [jellyfin.org](https://jellyfin.org).

</details>

<details>
<summary>A video won't open, or it stutters</summary>

First look at **File info** in the player's menu: it shows whether the file plays directly or is being transcoded on the server. If you're connecting from outside your home, the server's upload speed may not be enough; downloading the movie or lowering the quality to 720p usually fixes it. If the problem continues, let us know below.

</details>

<details>
<summary>Does it work with Plex or Emby?</summary>

No, only Jellyfin. Emby support may come later; Plex isn't planned.

</details>

<details>
<summary>I installed it from SideStore</summary>

SideStore distribution ended with 3.0.2; new versions come only from the App Store. Install the App Store version and sign in, and your settings come back from your Jellyfin account. Only your downloads need to be downloaded again.

</details>

## What's next

| Version | What's planned |
| --- | --- |
| 4.1 · Seerr and AirPlay | Signing in to Seerr with your own account, requesting single seasons, AirPlay and Picture in Picture |
| 5.0 · Smart discovery | Suggestions based on your taste, forgotten titles in your library, discovery from your watch history |
| 5.1 · Viewing experience | Subtitle translation, dual subtitles, a sleep timer and more |
| 5.2 · Server control panel | Manage your server from the app: users, library scans, server health |

What changed in each version: [Release notes](RELEASE_NOTES.en.md)

## Bug reports and suggestions

Use the [Issues](https://github.com/poyrazsenn/poyrazplayer/issues) page. Include the app version (at the very bottom of Profile), your iPhone or iPad model and your iOS version. **Don't share your server address, password or API key**, and hide them in screenshots too.

## Privacy

There is no analytics, advertising or tracking code, and your account and watch history stay on your own server. The app talks to your Jellyfin and Seerr servers, TVmaze for the episode calendar, TMDB for posters, YouTube when you open a trailer, and GitHub for its configuration file. If you turn on notifications, your phone's Apple push token is stored on the notification gateway; the content of notifications is not. Details: [Privacy policy](docs/gizlilik.md#english)

## For developers

Poyraz Player is open source. You need macOS, Xcode, [Flutter](https://flutter.dev) 3 and Python 3. The iOS project isn't kept in the repository; `flutter create` generates it:

```bash
git clone https://github.com/poyrazsenn/poyrazplayer.git
cd poyrazplayer
flutter create --platforms=ios --org com.jellyplus --project-name jellyplus .
flutter pub get
python3 tool/gen_whats_new.py   # builds the What's New screen from the release notes
flutter run
```

Branches, automated builds and translations are described in [docs/GELISTIRME.md](docs/GELISTIRME.md) (in Turkish).

## License

[GNU AGPL-3.0](LICENSE)

## Thanks

[Jellyfin](https://jellyfin.org) · [Seerr](https://github.com/seerr-team/seerr) · [mpv](https://mpv.io) · [media_kit](https://github.com/media-kit/media-kit) · [background_downloader](https://pub.dev/packages/background_downloader) · [TVmaze](https://www.tvmaze.com) · [TMDB](https://www.themoviedb.org)

This product uses the TMDB API but is not endorsed or certified by TMDB.
