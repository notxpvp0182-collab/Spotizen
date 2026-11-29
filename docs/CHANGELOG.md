# Changelog

## 2.2.0
Backend
- Security: custom Lavalink nodes and direct audio URLs sent by the app can no longer point this server at localhost/LAN addresses (`ALLOW_PRIVATE_NODES=false` by default; `ALLOW_CUSTOM_NODES` switch added).
- Fix: `/api/download` now sends a proper `Content-Disposition` file name (it was ignored before).
- Fix: expired cached stream links are retried once with a fresh link instead of failing the song.
- Fix: upstream request is aborted reliably when the listener leaves (uses the response `close` event).
- Fix: `limit` / `offset` / `type` query values are validated (no more NaN), malformed `%` encoding returns 400 instead of 500.
- `env.txt` is read automatically when `.env` does not exist (phones hide dot-files).
- Version is now defined once in `src/version.js`; health, logs, User-Agent and Client-Name all use it.
- Tests: new unit tests (`test/utils.test.js`) and an integration test for the new protections.

App
- Version 2.2.0 (build 5) in pubspec, app constants, Windows installer and User-Agent headers.
