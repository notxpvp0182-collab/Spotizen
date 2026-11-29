import 'package:flutter/foundation.dart';
import '../models/media_models.dart';
import '../models/settings_models.dart';
import 'api_client.dart';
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

  AppSettings _settings;
  LavalinkConfig _lavalinkConfig;
  LavalinkHealthResult _lavalinkHealth = const LavalinkHealthResult();
  int _cacheBytes = 0;

  /// 0 = Home, 1 = Search, 2 = Library, 3 = Settings
  int _navIndex = 0;
  int _libraryTabIndex = 0;
  CollectionRoute? _activeCollection;

  AppState({
    required this.storage,
    required this.api,
    required this.player,
  })  : _settings = storage.loadSettings(),
        _lavalinkConfig = storage.loadLavalinkConfig() {
    refreshCacheSize();
    testLavalinkConnection().ignore();
    player.syncNotificationSettings(_settings);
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

  void setLibraryTab(int index) {
    _libraryTabIndex = index;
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
      message: 'Reset to default Spitizen Lavalink configuration',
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
      message: 'Testing connection...',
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
    await storage.clearAllCaches();
    await refreshCacheSize();
  }
}
