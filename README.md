# WatchTV

Complete native Android live TV streaming app.

## Key Features
- **OTT Home Experience**: Auto-sliding featured hero carousel, Continue Watching rail, genre + country region filters, Grid/List toggle, and pull-to-refresh GitHub playlist sync.
- **Native ExoPlayer HLS Player**: Plays `.m3u8` / HTTP / HTTPS streams directly with browser-compatible `User-Agent`, `Referer`, and `Origin` headers (zero CORS proxy needed!).
- **Advanced Player Controls**:
  - Vertical swipe on left side = screen brightness dimmer HUD; right side = volume HUD.
  - Double-tap or button to cycle aspect ratios (`Fit`, `Fill`, `16:9`, `4:3`).
  - Screen Lock toggle to avoid accidental touches in fullscreen landscape.
  - Previous/Next channel zapping + in-player Quick Channel Switcher drawer.
  - Auto-failover to backup streams with live switching status banner.
  - Sleep timer (`15m`, `30m`, `45m`, `60m`), Stream Info inspector, Wakelock keep-screen-on, and YouTube live fallback.
- **Dedicated Live TV Guide (EPG)**: Timezone-aware BST/IST schedules with live progress bars and next-up show previews.
- **M3U / IPTV Playlist Importer**: Add single `.m3u8` / `.mp4` streams OR import entire `#EXTINF` M3U playlists by URL or pasted text.
- **Settings & Persistence**: Bilingual EN / বাংলা interface, default aspect mode, auto-failover toggle, force sync, and local persistence via `shared_preferences`.
