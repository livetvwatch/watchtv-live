# 📺 WatchTV Live - Free Live TV Streaming App & Web

<p align="center">
  <img src="web/favicon.png" alt="WatchTV Logo" width="100" />
</p>

<p align="center">
  <strong>Stream your favorite Live TV channels seamlessly on Mobile and Web.</strong>
</p>

<p align="center">
  <a href="https://livetvwatch.github.io/watchtv-live/"><img src="https://img.shields.io/badge/🌐_Web_App-Live_Demo-007ACC?style=for-the-badge&logo=googlechrome&logoColor=white" alt="Live Web App" /></a>
  <a href="https://github.com/livetvwatch/watchtv-live/releases/latest"><img src="https://img.shields.io/badge/📱_Download-Android_APK-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Download Android APK" /></a>
  <a href="https://github.com/livetvwatch/watchtv-live/stargazers"><img src="https://img.shields.io/badge/License-MIT-F43F5E?style=for-the-badge" alt="License" /></a>
</p>

---

## 🚀 Quick Links & Platform Access

| Platform | Access Link | Description |
| :--- | :--- | :--- |
| **🌐 Web App** | [**Launch Web Version**](https://livetvwatch.github.io/watchtv-live/) | Stream directly from any desktop or mobile browser without installation. |
| **📱 Android App** | [**Download Latest APK (v1.0.0)**](https://github.com/livetvwatch/watchtv-live/releases/latest/download/app-release.apk) | Direct APK download for Android smartphones, tablets & TV devices. |
| **📦 Releases** | [**GitHub Releases Page**](https://github.com/livetvwatch/watchtv-live/releases) | View all version release notes and official `.apk` artifacts. |

---

## ✨ Key Features

- **🌐 Cross-Platform (Mobile & Web)**: Fully responsive UI supporting Android smartphones, tablets, foldables, and modern Web browsers (Chrome, Edge, Safari, Firefox).
- **🎬 OTT Home Experience**: Featured hero carousel, Continue Watching rail, genre & country filters, Grid/List view toggle, and pull-to-refresh sync.
- **🖥️ Native HTML5 & HLS Video Player**:
  - Fullscreen support for both Android native system UI and Web browser HTML5 Fullscreen API (`document.requestFullscreen`).
  - Browser-compatible header spoofing (`User-Agent`, `Referer`, `Origin`) eliminating CORS issues.
- **🎛️ Advanced Player Controls**:
  - Vertical gesture controls: Left side for brightness dimming, Right side for volume adjustment.
  - Aspect ratio cycling (`Fit`, `Fill`, `16:9`, `4:3`).
  - Screen Lock toggle to prevent accidental touches during playback.
  - Channel Zapping (Next/Previous) + Quick Channel Drawer.
  - Auto-failover backup stream fallback with live status banner.
  - Sleep timer (`15m`, `30m`, `45m`, `60m`), Wakelock keep-screen-on, and YouTube live fallback support.
- **📅 EPG Live TV Guide**: Timezone-aware BST/IST schedule listing with real-time show progress bars.
- **📥 M3U / IPTV Playlist Importer**: Import custom `.m3u8` / `.mp4` URLs or load full M3U playlists directly.
- **🌐 Dual Language Support**: Complete English and Bengali (বাংলা) localization.

---

## 🛠️ Built With

- **Framework**: [Flutter](https://flutter.dev/) (Dart SDK `^3.4.0`)
- **Video Engine**: `video_player`, custom HTML5 Web Fullscreen Interop
- **State & Storage**: `shared_preferences`, `http`
- **UI & Styling**: Custom Glassmorphism UI, Material Design 3

---

## 💻 Getting Started (Development)

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (`>=3.4.0`)
- Android Studio / VS Code
- Chrome or target Android device/emulator

### Installation

1. **Clone the repository**:
   ```bash
   git clone https://github.com/livetvwatch/watchtv-live.git
   cd watchtv-live
   ```

2. **Install dependencies**:
   ```bash
   flutter pub get
   ```

3. **Run on Web**:
   ```bash
   flutter run -d chrome
   ```

4. **Build Android APK**:
   ```bash
   flutter build apk --release
   ```

5. **Build Web App**:
   ```bash
   flutter build web --release
   ```
6. **Cloudflare Pages** (auto-deployed on push to `main` via GitHub Actions):
  ```bash
  npx wrangler pages deploy build/web --project-name=watchtv-live
  ```

---

## 🤝 Contributing

Contributions, issues, and feature requests are welcome! Feel free to check the [issues page](https://github.com/livetvwatch/watchtv-live/issues).

---

## 📄 License

This project is open source and available under the [MIT License](LICENSE).
