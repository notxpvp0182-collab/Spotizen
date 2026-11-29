# Spotizen

**Spotizen** is a cross-platform, red-and-black Spotify-style music streaming application for **Android** and **Windows**, powered by a secure **Lavalink v4** backend bridge.

## Highlights

- **Premium Red + Black Identity** — Dark, AMOLED, customizable red accents, compact density, and animation controls.
- **Native Platform Layouts** — Left sidebar + bottom player + keyboard shortcuts + SMTC media keys on Windows; bottom navigation + persistent mini-player + foreground MediaSession/Bluetooth/lock-screen playback on Android.
- **Complete Music Experience** — Home feed, debounced multi-type Search, Full Now Playing, Reorderable Queue (with Save as Playlist), Local Playlists CRUD, Favorites, Bounded Recently Played, Album & Artist pages.
- **Lavalink v4 Architecture** — `Spotizen Client -> Secure Backend -> Private Lavalink -> Audio Source -> Spotizen Player`. Production Lavalink credentials remain strictly server-side in environment variables.
- **Custom Lavalink Settings** — URI mode and Host mode with connection test, live latency, status badges, and encrypted credential storage.
- **Performance & Data Saver** — Resized cached artwork, LRU metadata cache, bounded disk cache (100 MB to Custom), Low Memory Mode, Wi-Fi Preferred, and Mobile Data Warning.

## Project Structure

```text
Spotizen/
├── lib/                 # Flutter cross-platform application (Android + Windows)
├── android/             # Android platform overrides (MediaSession, Foreground Service)
├── windows/             # Windows platform branding & build scripts
├── backend/             # Secure Node.js Lavalink v4 API & audio stream proxy
├── shared/              # API contract schema
├── assets/              # Original Spotizen vector branding
├── docs/                # Architecture, security & signing documentation
├── scripts/             # Platform config sync & project verification scripts
├── test/                # Flutter unit & widget tests
└── .github/workflows/   # Android APK, Windows EXE & Backend CI pipelines
```

## Quick Start (Backend)

1. Copy `backend/.env.example` to `backend/.env` and set your private `LAVALINK_PASSWORD` locally (never commit `.env`).
2. Install & verify:

```bash
cd backend
npm install
npm test
npm start
```

## Builds (Android APK & Windows EXE)

Automated workflows in `.github/workflows/` analyze, test, and build release artifacts for Android (`Spotizen-Android.apk`) and Windows (`Spotizen-Windows-x64.zip`). See `docs/ARCHITECTURE.md` for optional signing secret setup.
