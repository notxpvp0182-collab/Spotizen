import 'package:flutter/foundation.dart';
import '../models/media_models.dart';
import '../models/settings_models.dart';
import 'api_client.dart';
import 'download_service.dart';
import 'local_music_service.dart';
import 'player_controller.dart';
import 'storage_service.dart';

enum CollectionKind { playlist, album, artist, favorites, recentlyPlayed }

class CollectionRoute {
  final CollectionKind kind;
  final String title;
  final String? id;
  final PlaylistItem? playlist;
  final AlbumItem? album;
  final ArtistItem? artist;

  const CollectionRoute({
    required this.kind,
    required this.title,
    this.id,
    this.playlist,
    this.album,
    this.artist,
  });
}

class AppState extends ChangeNotifier {
  final StorageService storage;
  final ApiClient api;
  final PlayerController player;
  final DownloadService downloads;
  final LocalMusicService localMusic;

  AppSettings _settings;
  LavalinkConfig _lavalinkConfig;
  LavalinkHealthResult _lavalinkHealth = const LavalinkHealthResult();
  int _cacheBytes = 0;

  int _navIndex = 0;
  int _libraryTabIndex = 0;
  CollectionRoute? _activeCollection;

  AppState({
    required this.storage,
    required this.api,
    required this.player,
    required this.downloads,
    required this.localMusic,
  })  : _settings = storage.loadSettings(),
        _lavalinkConfig = storage.loadLavalinkConfig() {
    downloads.addListener(notifyListeners);
    localMusic.addListener(notifyListeners);
    refreshCacheSize();
    player.syncNotificationSettings(_settings);
    testLavalinkConnection().ignore();
  }

  AppSettings get settings => _settings;
  LavalinkConfig get lavalinkConfig => _lavalinkConfig;
  LavalinkHealthResult get lavalinkHealth => _lavalinkHealth;
  int get cacheBytes => _cacheBytes;
  int get navIndex => _navIndex;
  int get libraryTabIndex => _libraryTabIndex;
  CollectionRoute? get activeCollection => _activeCollection;

  void selectNav(int index, {int? libraryTab}) {
    _navIndex = index;
    if (libraryTab != null) _libraryTabIndex = libraryTab;
    _activeCollection = null;
    notifyListeners();
  }

  void selectLibraryTab(int tabIndex) {
    _libraryTabIndex = tabIndex;
    notifyListeners();
  }

  void openCollection(CollectionRoute route) {
    _activeCollection = route;
    notifyListeners();
  }

  void closeCollection() {
    _activeCollection = null;
    notifyListeners();
  }

  Future<Track?> downloadSong(Track track) async {
    final base = api.buildStreamUri(track, _settings);
    final params = Map<String, String>.from(base.queryParameters);
    params['title'] = track.title;
    params['artist'] = track.artist;
    final headers = await api.buildStreamHeaders();

    return downloads.downloadTrack(
      track: track,
      resolver: player.streamResolver,
      settings: _settings,
      backendStreamUri: base.replace(queryParameters: params),
      backendHeaders: headers,
    );
  }

  Future<void> updateSettings(AppSettings updated) async {
    _settings = updated;
    await storage.saveSettings(updated);
    player.syncNotificationSettings(updated);
    notifyListeners();
  }

  Future<void> saveLavalinkConfig(LavalinkConfig config, {String? newPassword}) async {
    await storage.saveLavalinkConfig(config, newPassword: newPassword);
    _lavalinkConfig = storage.loadLavalinkConfig();
    api.clearMemoryCache();
    notifyListeners();
  }

  Future<void> resetLavalinkConfig() async {
    await storage.clearLavalinkCredentials();
    _lavalinkConfig = const LavalinkConfig();
    _lavalinkHealth = const LavalinkHealthResult(
      status: LavalinkConnectionStatus.disconnected,
      message: 'Reset to default Auto node',
    );
    api.clearMemoryCache();
    notifyListeners();
  }

  Future<LavalinkHealthResult> testLavalinkConnection({
    LavalinkConfig? overrideConfig,
    String? passwordOverride,
  }) async {
    _lavalinkHealth = const LavalinkHealthResult(
      status: LavalinkConnectionStatus.connecting,
      message: 'Connecting...',
    );
    notifyListeners();

    final result = await api.testLavalink(
      config: overrideConfig ?? _lavalinkConfig,
      passwordOverride: passwordOverride,
    );
    _lavalinkHealth = result;
    notifyListeners();
    return result;
  }

  Future<void> refreshCacheSize() async {
    _cacheBytes = await storage.computeCacheBytes();
    notifyListeners();
  }

  Future<void> clearCache() async {
    api.clearMemoryCache();
    await player.audioCache.clearAll();
    await storage.clearAllCaches();
    await refreshCacheSize();
  }

  @override
  void dispose() {
    downloads.removeListener(notifyListeners);
    localMusic.removeListener(notifyListeners);
    super.dispose();
  }
}
