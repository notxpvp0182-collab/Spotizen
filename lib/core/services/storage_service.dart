import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/app_constants.dart';
import '../models/media_models.dart';
import '../models/settings_models.dart';

class StorageService {
  static const _kSettings = 'spitizen_settings_v1';
  static const _kLavalinkConfig = 'spitizen_lavalink_cfg_v1';
  static const _kLavalinkPassword = 'spitizen_custom_lavalink_pwd_v1';
  static const _kFavorites = 'spitizen_favorites_v1';
  static const _kRecentlyPlayed = 'spitizen_recently_played_v1';
  static const _kPlaylists = 'spitizen_playlists_v1';
  static const _kRecentSearches = 'spitizen_recent_searches_v1';
  static const _kHomeCache = 'spitizen_cache_home_v1';
  static const _kSearchCachePrefix = 'spitizen_cache_search_';

  late final SharedPreferences _prefs;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  CacheManager _artworkCacheManager = CacheManager(
    Config(
      'spitizen_artwork_cache',
      stalePeriod: const Duration(days: 14),
      maxNrOfCacheObjects: 250,
    ),
  );

  CacheManager get artworkCacheManager => _artworkCacheManager;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final settings = loadSettings();
    configureCacheManager(settings.cacheLimitMb);
    applyMemoryBudget(settings);
  }

  void configureCacheManager(int cacheLimitMb) {
    final maxObjects = (cacheLimitMb * 2).clamp(100, 1500);
    _artworkCacheManager = CacheManager(
      Config(
        'spitizen_artwork_cache',
        stalePeriod: const Duration(days: 14),
        maxNrOfCacheObjects: maxObjects,
      ),
    );
  }

  void applyMemoryBudget(AppSettings settings) {
    try {
      final imgCache = PaintingBinding.instance.imageCache;
      if (settings.lowMemoryMode) {
        imgCache.maximumSize = 40;
        imgCache.maximumSizeBytes = 25 << 20; // 25 MB RAM cap
      } else {
        imgCache.maximumSize = 120;
        imgCache.maximumSizeBytes = 75 << 20; // 75 MB RAM cap
      }
    } catch (_) {
      // Safe no-op during non-UI unit tests
    }
  }

  // ---- Settings ----
  AppSettings loadSettings() {
    final raw = _prefs.getString(_kSettings);
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    await _prefs.setString(_kSettings, jsonEncode(settings.toJson()));
    configureCacheManager(settings.cacheLimitMb);
    applyMemoryBudget(settings);
  }

  // ---- Lavalink Config & OS-Encrypted Password ----
  LavalinkConfig loadLavalinkConfig() {
    final raw = _prefs.getString(_kLavalinkConfig);
    if (raw == null) return const LavalinkConfig();
    try {
      return LavalinkConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const LavalinkConfig();
    }
  }

  Future<void> saveLavalinkConfig(LavalinkConfig config, {String? newPassword}) async {
    var hasPwd = config.hasSavedPassword;
    if (newPassword != null && newPassword.isNotEmpty) {
      try {
        await _secureStorage.write(key: _kLavalinkPassword, value: newPassword);
        hasPwd = true;
      } catch (_) {}
    }
    final sanitized = config.copyWith(hasSavedPassword: hasPwd);
    await _prefs.setString(_kLavalinkConfig, jsonEncode(sanitized.toJson()));
  }

  Future<String?> readCustomLavalinkPassword() async {
    try {
      return await _secureStorage.read(key: _kLavalinkPassword);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearLavalinkCredentials() async {
    try {
      await _secureStorage.delete(key: _kLavalinkPassword);
    } catch (_) {}
    await _prefs.remove(_kLavalinkConfig);
  }

  // ---- Favorites ----
  List<Track> loadFavorites() => _loadTrackList(_kFavorites);

  Future<void> saveFavorites(List<Track> tracks) => _saveTrackList(_kFavorites, tracks);

  // ---- Recently Played (bounded to maxRecentlyPlayed) ----
  List<Track> loadRecentlyPlayed() => _loadTrackList(_kRecentlyPlayed);

  Future<void> saveRecentlyPlayed(List<Track> tracks) =>
      _saveTrackList(_kRecentlyPlayed, tracks.take(AppConstants.maxRecentlyPlayed).toList());

  // ---- Playlists ----
  List<PlaylistItem> loadPlaylists() {
    final raw = _prefs.getString(_kPlaylists);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(PlaylistItem.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> savePlaylists(List<PlaylistItem> playlists) async {
    await _prefs.setString(
      _kPlaylists,
      jsonEncode(playlists.map((p) => p.toJson()).toList()),
    );
  }

  // ---- Recent Searches ----
  List<String> loadRecentSearches() => _prefs.getStringList(_kRecentSearches) ?? [];

  Future<void> saveRecentSearches(List<String> queries) async {
    await _prefs.setStringList(
      _kRecentSearches,
      queries.take(AppConstants.maxRecentSearches).toList(),
    );
  }

  // ---- Metadata & Search Cache (Never stores credentials!) ----
  HomeFeed? loadCachedHomeFeed() {
    final raw = _prefs.getString(_kHomeCache);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final savedAt = (decoded['savedAt'] as num?)?.toInt() ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - savedAt > const Duration(hours: 6).inMilliseconds) {
        return null;
      }
      return HomeFeed.fromJson(decoded['data'] as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> cacheHomeFeed(HomeFeed feed) async {
    await _prefs.setString(
      _kHomeCache,
      jsonEncode({
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'data': feed.toJson(),
      }),
    );
  }

  SearchResults? loadCachedSearch(String key) {
    final raw = _prefs.getString('$_kSearchCachePrefix$key');
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final savedAt = (decoded['savedAt'] as num?)?.toInt() ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - savedAt > const Duration(hours: 1).inMilliseconds) {
        return null;
      }
      return SearchResults.fromJson(decoded['data'] as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> cacheSearch(String key, SearchResults results) async {
    // Keep search disk cache bounded to 15 entries
    final searchKeys = _prefs.getKeys().where((k) => k.startsWith(_kSearchCachePrefix)).toList();
    if (searchKeys.length >= 15) {
      await _prefs.remove(searchKeys.first);
    }
    await _prefs.setString(
      '$_kSearchCachePrefix$key',
      jsonEncode({
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'data': results.toJson(),
      }),
    );
  }

  Future<int> computeCacheBytes() async {
    int total = 0;
    try {
      if (!kIsWeb) {
        final tempDir = await getTemporaryDirectory();
        if (await tempDir.exists()) {
          await for (final entity in tempDir.list(recursive: true, followLinks: false)) {
            if (entity is File) {
              try {
                total += await entity.length();
              } catch (_) {}
            }
          }
        }
      }
    } catch (_) {}

    for (final k in _prefs.getKeys()) {
      if (k == _kHomeCache || k.startsWith(_kSearchCachePrefix)) {
        total += (_prefs.getString(k)?.length ?? 0) * 2;
      }
    }
    return total;
  }

  /// Clears image + metadata + search caches. Never touches credentials, playlists, or favorites.
  Future<void> clearAllCaches() async {
    try {
      await _artworkCacheManager.emptyCache();
    } catch (_) {}
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } catch (_) {}

    await _prefs.remove(_kHomeCache);
    final keysToRemove =
        _prefs.getKeys().where((k) => k.startsWith(_kSearchCachePrefix)).toList();
    for (final key in keysToRemove) {
      await _prefs.remove(key);
    }
  }

  List<Track> _loadTrackList(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveTrackList(String key, List<Track> tracks) async {
    await _prefs.setString(key, jsonEncode(tracks.map((t) => t.toJson()).toList()));
  }
}
