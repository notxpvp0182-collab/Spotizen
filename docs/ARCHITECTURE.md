# Spitizen Architecture & Security

## Data Flow

```text
Spitizen Client (Android / Windows)
        │ HTTPS REST & Range Audio Stream
        ▼
Spitizen Secure Backend (Node.js)
        │ Server-side Authorization header (from env var)
        ▼
Private Lavalink v4 Node
        │ Track Resolution (/v4/loadtracks, /v4/loadsearch)
        ▼
Upstream Audio Source (No re-encoding, Range passthrough)
        │
        ▼
Spitizen Player (Android ExoPlayer+AudioService / Windows WinRT+SMTC)
```

## Secret Management

- LAVALINK_PASSWORD is configured only as a server-side environment variable on the backend host.
- Neither the Android APK nor the Windows EXE embeds a production Lavalink secret.
- Optional user-configured custom Lavalink passwords in Settings are stored exclusively in OS-encrypted storage (FlutterSecureStorage: Android Keystore / Windows DPAPI), never logged, never placed in cache, and never rendered in plain text.

## Optional CI Signing Secrets

### Android Release Signing (.github/workflows/android-build.yml)

Add these repository secrets if you want signed release APKs:

- ANDROID_KEYSTORE_BASE64: Base64-encoded .jks keystore file
- ANDROID_KEYSTORE_PASSWORD
- ANDROID_KEY_ALIAS
- ANDROID_KEY_PASSWORD

If omitted, CI builds a legitimate standard APK without bypassing Play Protect.

### Windows Code Signing (.github/workflows/windows-build.yml)

Add these repository secrets if you have an Authenticode certificate:

- WINDOWS_CERT_PFX_BASE64
- WINDOWS_CERT_PASSWORD

If omitted, CI packages a clean unsigned Windows x64 release archive without modifying Windows Defender or SmartScreen behavior.
