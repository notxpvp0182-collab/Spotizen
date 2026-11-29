import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/media_models.dart';
import '../models/settings_models.dart';
import 'storage_service.dart';

class ApiClient {
  final StorageService storage;
  final http.Client _http = http.Client();
  final LinkedHashMap<String, SearchResults> _searchMemCache = LinkedHashMap();
  HomeFeed? _homeMemCache;

  ApiClient({required this.storage});

  String _baseUrl(LavalinkConfig cfg) {
    final url = cfg.backendUrl.trim();
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  Future<Map<String, String>> _buildHeaders(LavalinkConfig cfg) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'User-Agent': 'Spotizen/2.2.0',
    };
    if (cfg.mode == LavalinkConfigMode.customUri && cfg.customUri.trim().isNotEmpty) {
      headers['x-spotizen-lavalink-uri'] = cfg.customUri.trim();
      final pwd = await storage.readCustomLavalinkPassword();
      if (pwd != null && pwd.isNotEmpty) {
        headers['x-spotizen-lavalink-auth'] = pwd;
      }
    } else if (cfg.mode == LavalinkConfigMode.customHost && cfg.customHost.trim().isNotEmpty) {
      headers['x-spotizen-lavalink-host'] = cfg.customHost.trim();
      headers['x-spotizen-lavalink-port'] = cfg.customPort.toString();
      headers['x-spotizen-lavalink-secure'] = cfg.customSecure.toString();
      final pwd = await storage.readCustomLavalinkPassword();
      if (pwd != null && pwd.isNotEmpty) {
        headers['x-spotizen-lavalink-auth'] = pwd;
      }
    }
    return headers;
  }

  Future<HomeFeed> fetchHome({bool forceRefresh = false}) async {
    final settings = storage.loadSettings();
    final cfg = storage.loadLavalinkConfig();

    if (!forceRefresh && _homeMemCache != null && !_homeMemCache!.isEmpty) {
      return _homeMemCache!;
    }
    if (!forceRefresh) {
      final cached = storage.loadCachedHomeFeed();
      if (cached != null && !cached.isEmpty) {
        _homeMemCache = cached;
        // Show the saved feed instantly, fetch the fresh one quietly for next time.
        unawaited(_refreshHomeInBackground());
        return cached;
      }
    }

    final limit = settings.dataSaverEnabled ? 8 : 14;
    final uri = Uri.parse('${_baseUrl(cfg)}/api/home?limit=$limit');
    final headers = await _buildHeaders(cfg);

    final res = await _http.get(uri, headers: headers).timeout(const Duration(seconds: 9));
    if (res.statusCode != 200) {
      throw Exception('Backend returned HTTP ${res.statusCode}');
    }
    final feed = HomeFeed.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
    _homeMemCache = feed;
    await storage.cacheHomeFeed(feed);
    return feed;
  }

  bool _refreshingHome = false;

  Future<void> _refreshHomeInBackground() async {
    if (_refreshingHome) return;
    _refreshingHome = true;
    try {
      final settings = storage.loadSettings();
      final cfg = storage.loadLavalinkConfig();
      final limit = settings.dataSaverEnabled ? 8 : 14;
      final uri = Uri.parse('${_baseUrl(cfg)}/api/home?limit=$limit');
      final headers = await _buildHeaders(cfg);
      final res = await _http.get(uri, headers: headers).timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final feed = HomeFeed.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
        if (!feed.isEmpty) {
          _homeMemCache = feed;
          await storage.cacheHomeFeed(feed);
        }
      }
    } catch (_) {
    } finally {
      _refreshingHome = false;
    }
  }

  Future<SearchResults> search(
    String query, {
    String type = 'all',
    int offset = 0,
  }) async {
    final clean = query.trim();
    if (clean.isEmpty) return const SearchResults();

    final settings = storage.loadSettings();
    final cfg = storage.loadLavalinkConfig();
    final limit = settings.dataSaverEnabled ? 12 : 24;
    final cacheKey = '${clean.toLowerCase()}:$type:$offset:$limit';

    if (_searchMemCache.containsKey(cacheKey)) {
      return _searchMemCache[cacheKey]!;
    }
    if (offset == 0) {
      final disk = storage.loadCachedSearch(cacheKey);
      if (disk != null) {
        _putSearchCache(cacheKey, disk);
        return disk;
      }
    }

    final uri = Uri.parse(
      '${_baseUrl(cfg)}/api/search?q=${Uri.encodeQueryComponent(clean)}&type=$type&limit=$limit&offset=$offset',
    );
    final headers = await _buildHeaders(cfg);

    final res = await _http.get(uri, headers: headers).timeout(const Duration(seconds: 9));
    if (res.statusCode != 200) {
      throw Exception('Search failed (HTTP ${res.statusCode})');
    }
    final results = SearchResults.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
    _putSearchCache(cacheKey, results);
    if (offset == 0) {
      await storage.cacheSearch(cacheKey, results);
    }
    return results;
  }

  Future<ArtistItem> fetchArtist(String name) async {
    final cfg = storage.loadLavalinkConfig();
    final uri = Uri.parse('${_baseUrl(cfg)}/api/artist/${Uri.encodeComponent(name)}');
    final headers = await _buildHeaders(cfg);
    final res = await _http.get(uri, headers: headers).timeout(const Duration(seconds: 9));
    if (res.statusCode != 200) throw Exception('Unable to load artist');
    return ArtistItem.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  Future<AlbumItem> fetchAlbum(String id, {String? title, String? artist}) async {
    final cfg = storage.loadLavalinkConfig();
    final params = <String, String>{};
    if (title != null && title.isNotEmpty) params['title'] = title;
    if (artist != null && artist.isNotEmpty) params['artist'] = artist;
    final uri = Uri.parse('${_baseUrl(cfg)}/api/album/${Uri.encodeComponent(id)}')
        .replace(queryParameters: params.isEmpty ? null : params);
    final headers = await _buildHeaders(cfg);
    final res = await _http.get(uri, headers: headers).timeout(const Duration(seconds: 9));
    if (res.statusCode != 200) throw Exception('Unable to load album');
    return AlbumItem.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  Future<void> prefetchTracks(List<Track> tracks) async {
    if (tracks.isEmpty) return;
    try {
      final cfg = storage.loadLavalinkConfig();
      final headers = await _buildHeaders(cfg);
      headers['Content-Type'] = 'application/json';
      final body = jsonEncode({
        'tracks': tracks
            .where((t) => t.sourceName != 'local')
            .take(4)
            .map((t) => {'id': t.id, 'uri': t.uri, 'title': t.title, 'artist': t.artist})
            .toList(),
      });
      await _http
          .post(Uri.parse('${_baseUrl(cfg)}/api/prefetch'), headers: headers, body: body)
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> resolveViaBackend(Track track, AppSettings settings) async {
    try {
      final cfg = storage.loadLavalinkConfig();
      final quality = settings.dataSaverEnabled
          ? AudioQualityMode.dataSaver.apiValue
          : settings.audioQuality.apiValue;
      final params = <String, String>{
        'quality': quality,
        'title': track.title,
        'artist': track.artist,
      };
      if (track.uri != null && track.uri!.isNotEmpty) params['uri'] = track.uri!;
      final uri = Uri.parse('${_baseUrl(cfg)}/api/resolve/${Uri.encodeComponent(track.id)}')
          .replace(queryParameters: params);
      final headers = await _buildHeaders(cfg);
      final res = await _http.get(uri, headers: headers).timeout(const Duration(milliseconds: 4500));
      if (res.statusCode == 200) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  Future<LavalinkHealthResult> testLavalink({
    required LavalinkConfig config,
    String? passwordOverride,
  }) async {
    final stopwatch = Stopwatch()..start();
    try {
      final pwd = (passwordOverride != null && passwordOverride.isNotEmpty)
          ? passwordOverride
          : await storage.readCustomLavalinkPassword();

      final payload = <String, dynamic>{};
      if (config.mode == LavalinkConfigMode.customUri) {
        payload['uri'] = config.customUri.trim();
        if (pwd != null && pwd.isNotEmpty) payload['password'] = pwd;
      } else if (config.mode == LavalinkConfigMode.customHost) {
        payload['host'] = config.customHost.trim();
        payload['port'] = config.customPort;
        payload['secure'] = config.customSecure;
        if (pwd != null && pwd.isNotEmpty) payload['password'] = pwd;
      }

      final uri = Uri.parse('${_baseUrl(config)}/api/lavalink/test');
      final res = await _http
          .post(uri, headers: const {'Content-Type': 'application/json'}, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 7));
      stopwatch.stop();

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final connected = (body['status'] ?? '') == 'connected' && res.statusCode == 200;

      return LavalinkHealthResult(
        status: connected ? LavalinkConnectionStatus.connected : LavalinkConnectionStatus.failed,
        latencyMs: (body['latencyMs'] as num?)?.toInt() ?? stopwatch.elapsedMilliseconds,
        version: body['version']?.toString(),
        message: (body['message'] ?? (connected ? 'Connected' : 'Connection failed')).toString(),
        sources: (body['sources'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
      );
    } catch (_) {
      return const LavalinkHealthResult(
        status: LavalinkConnectionStatus.failed,
        message: 'Connection failed',
      );
    }
  }

  Uri buildStreamUri(Track track, AppSettings settings) {
    final cfg = storage.loadLavalinkConfig();
    final quality = settings.dataSaverEnabled
        ? AudioQualityMode.dataSaver.apiValue
        : settings.audioQuality.apiValue;
    final params = <String, String>{
      'quality': quality,
      'title': track.title,
      'artist': track.artist,
    };
    if (track.uri != null && track.uri!.isNotEmpty) params['uri'] = track.uri!;
    return Uri.parse('${_baseUrl(cfg)}/api/stream/${Uri.encodeComponent(track.id)}')
        .replace(queryParameters: params);
  }

  Uri buildDownloadUri(Track track, AppSettings settings) {
    final cfg = storage.loadLavalinkConfig();
    final params = <String, String>{
      'quality': settings.dataSaverEnabled ? 'saver' : 'high',
      'title': track.title,
      'artist': track.artist,
    };
    if (track.uri != null && track.uri!.isNotEmpty) params['uri'] = track.uri!;
    return Uri.parse('${_baseUrl(cfg)}/api/download/${Uri.encodeComponent(track.id)}')
        .replace(queryParameters: params);
  }

  Future<Map<String, String>> buildStreamHeaders() => _buildHeaders(storage.loadLavalinkConfig());

  void _putSearchCache(String key, SearchResults value) {
    if (_searchMemCache.length >= 25) _searchMemCache.remove(_searchMemCache.keys.first);
    _searchMemCache[key] = value;
  }

  void clearMemoryCache() {
    _homeMemCache = null;
    _searchMemCache.clear();
  }

  void dispose() => _http.close();
}
