import 'audio_cache_service.dart';
import 'discord_rpc_service.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../constants/app_constants.dart';
import '../models/media_models.dart';
import '../models/settings_models.dart';
import 'api_client.dart';
import 'audio_handler.dart';
import 'download_service.dart';
import 'storage_service.dart';
import 'stream_resolver_service.dart';

enum SpotizenPlaybackState { stopped, loading, buffering, playing, paused, error }

class PlayerController extends ChangeNotifier {
  final StorageService storage;
  final ApiClient api;
  final SpotizenAudioHandler? audioHandler;
  final DownloadService? downloadService;
  final StreamResolverService streamResolver = StreamResolverService();
  final AudioCacheService audioCache = AudioCacheService();
  int _loadStagePercent = 0;
  final DiscordRpcService _discordRpc = DiscordRpcService();

  final List<Track> _queue = [];
  int _currentIndex = -1;
  int _playRequestId = 0;
  SpotizenPlaybackState _playbackState = SpotizenPlaybackState.stopped;
  Duration _position = Duration.zero;
  Duration _bufferedPosition = Duration.zero;
  Duration _duration = Duration.zero;
  double _volume = 0.85;
  double _playbackSpeed = 1.0;
  bool _isMuted = false;
  bool _shuffleEnabled = false;
  SpotizenRepeatMode _repeatMode = SpotizenRepeatMode.off;
  String? _errorMessage;
  String _activeQualityLabel = 'Auto';
  bool _isOnMobileData = false;
  bool _crossfadeActive = false;

  Timer? _sleepTimer;
  DateTime? _sleepEndsAt;

  List<Track> _favorites = [];
  Set<String> _favoriteIds = {};
  List<Track> _recentlyPlayed = [];
  List<PlaylistItem> _playlists = [];
  List<String> _recentSearches = [];

  final List<StreamSubscription<dynamic>> _subs = [];
  final Random _rng = Random();

  PlayerController({
    required this.storage,
    required this.api,
    this.audioHandler,
    this.downloadService,
  }) {
    _hydrateLocalData();
    _bindAudioStreams();
    _bindConnectivity();
  }

  List<Track> get queue => List.unmodifiable(_queue);
  int get currentIndex => _currentIndex;
  Track? get currentTrack =>
      (_currentIndex >= 0 && _currentIndex < _queue.length) ? _queue[_currentIndex] : null;
  SpotizenPlaybackState get playbackState => _playbackState;
  bool get isPlaying => _playbackState == SpotizenPlaybackState.playing;
  int get loadingPercent {
    if (_playbackState == SpotizenPlaybackState.playing) return 100;
    if (_playbackState == SpotizenPlaybackState.buffering && duration.inMilliseconds > 0) {
      return ((_bufferedPosition.inMilliseconds / duration.inMilliseconds) * 100).round().clamp(10, 99);
    }
    return _loadStagePercent.clamp(0, 100);
  }

  bool get isLoadingOrBuffering =>
      _playbackState == SpotizenPlaybackState.loading ||
      _playbackState == SpotizenPlaybackState.buffering;
  Duration get position => _position;
  Duration get bufferedPosition => _bufferedPosition;
  Duration get duration =>
      _duration > Duration.zero ? _duration : (currentTrack?.duration ?? Duration.zero);
  double get volume => _isMuted ? 0.0 : _volume;
  double get playbackSpeed => _playbackSpeed;
  bool get isMuted => _isMuted;
  bool get shuffleEnabled => _shuffleEnabled;
  SpotizenRepeatMode get repeatMode => _repeatMode;
  String? get errorMessage => _errorMessage;
  String get activeQualityLabel => _activeQualityLabel;
  bool get isOnMobileData => _isOnMobileData;
  Duration? get sleepTimerRemaining {
    if (_sleepEndsAt == null) return null;
    final diff = _sleepEndsAt!.difference(DateTime.now());
    return diff.isNegative ? null : diff;
  }

  List<Track> get favorites => List.unmodifiable(_favorites);
  List<Track> get recentlyPlayed => List.unmodifiable(_recentlyPlayed);
  List<PlaylistItem> get playlists => List.unmodifiable(_playlists);
  List<String> get recentSearches => List.unmodifiable(_recentSearches);

  List<AlbumItem> get libraryAlbums {
    final map = <String, List<Track>>{};
    for (final t in [..._favorites, ..._recentlyPlayed]) {
      final key = '${t.artist}::${t.album}';
      map.putIfAbsent(key, () => []).add(t);
    }
    return map.entries.map((e) {
      final first = e.value.first;
      return AlbumItem(
        id: 'lib-alb-${e.key.hashCode}',
        title: first.album,
        artist: first.artist,
        artworkUrl: first.artworkUrl,
        trackCount: e.value.length,
        tracks: e.value,
      );
    }).toList();
  }

  List<ArtistItem> get libraryArtists {
    final map = <String, List<Track>>{};
    for (final t in [..._favorites, ..._recentlyPlayed]) {
      map.putIfAbsent(t.artist, () => []).add(t);
    }
    return map.entries.map((e) {
      return ArtistItem(
        id: 'lib-art-${e.key.hashCode}',
        name: e.key,
        artworkUrl: e.value.first.artworkUrl,
        topTracks: e.value,
      );
    }).toList();
  }

  void _hydrateLocalData() {
    final settings = storage.loadSettings();
    _shuffleEnabled = settings.defaultShuffle;
    _repeatMode = settings.defaultRepeat;
    _favorites = storage.loadFavorites();
    _favoriteIds = _favorites.map((t) => t.id).toSet();
    _recentlyPlayed = storage.loadRecentlyPlayed();
    _playlists = storage.loadPlaylists();
    _recentSearches = storage.loadRecentSearches();
  }

  void _bindAudioStreams() {
    final handler = audioHandler;
    if (handler == null) return;

    handler.onSkipNext = () => next();
    handler.onSkipPrevious = () => previous();
    handler.onTrackCompleted = _handleTrackCompleted;

    final player = handler.player;
    player.setVolume(_volume);

    _subs.add(player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.loading) {
        _playbackState = SpotizenPlaybackState.loading;
      } else if (state.processingState == ProcessingState.buffering) {
        _playbackState = SpotizenPlaybackState.buffering;
      } else if (state.processingState == ProcessingState.idle) {
        if (_playbackState != SpotizenPlaybackState.error &&
            _playbackState != SpotizenPlaybackState.loading) {
          _playbackState = SpotizenPlaybackState.stopped;
        }
      } else if (state.playing) {
        _playbackState = SpotizenPlaybackState.playing;
        _errorMessage = null;
      } else {
        if (_playbackState != SpotizenPlaybackState.loading) {
          _playbackState = SpotizenPlaybackState.paused;
        }
      }
      syncDiscordPresence();
      notifyListeners();
    }));

    _subs.add(player.positionStream.listen((pos) {
      _position = pos;
      _handleCrossfadeTick(pos);
      notifyListeners();
    }));

    _subs.add(player.bufferedPositionStream.listen((buf) {
      _bufferedPosition = buf;
      notifyListeners();
    }));

    _subs.add(player.durationStream.listen((dur) {
      if (dur != null) {
        _duration = dur;
        notifyListeners();
      }
    }));
  }

  void _bindConnectivity() {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      Connectivity().checkConnectivity().then(_updateConnectivity).catchError((_) {});
      _subs.add(Connectivity().onConnectivityChanged.listen(_updateConnectivity, onError: (_) {}));
    } catch (_) {}
  }

  void _updateConnectivity(List<ConnectivityResult> results) {
    _isOnMobileData = results.contains(ConnectivityResult.mobile) &&
        !results.contains(ConnectivityResult.wifi) &&
        !results.contains(ConnectivityResult.ethernet);
  }

  bool shouldShowMobileDataWarning() {
    final settings = storage.loadSettings();
    return settings.mobileDataWarning && _isOnMobileData;
  }

  void _handleCrossfadeTick(Duration pos) {
    final settings = storage.loadSettings();
    final fadeSec = settings.crossfadeSeconds;
    if (fadeSec <= 0 || _duration.inSeconds < fadeSec + 3 || _crossfadeActive) return;

    final remainingMs = _duration.inMilliseconds - pos.inMilliseconds;
    if (remainingMs > 0 && remainingMs <= fadeSec * 1000) {
      final ratio = (remainingMs / (fadeSec * 1000)).clamp(0.05, 1.0);
      audioHandler?.player.setVolume(volume * ratio);
    }
  }

  Future<void> _handleTrackCompleted() async {
    if (_repeatMode == SpotizenRepeatMode.one && currentTrack != null) {
      await seek(Duration.zero);
      await play();
      return;
    }
    if (_hasNextTrack()) {
      await next();
      return;
    }
    final settings = storage.loadSettings();
    if (settings.autoplay && currentTrack != null && currentTrack!.sourceName != 'local') {
      try {
        final related = await api.search(currentTrack!.artist, type: 'songs');
        final nextSong = related.songs.firstWhere(
          (t) => t.id != currentTrack!.id && !_queue.any((q) => q.id == t.id),
          orElse: () => related.songs.isNotEmpty ? related.songs.first : currentTrack!,
        );
        if (nextSong.id != currentTrack!.id) {
          _queue.add(nextSong);
          _currentIndex = _queue.length - 1;
          await _startCurrentTrack();
          return;
        }
      } catch (_) {}
    }
    _playbackState = SpotizenPlaybackState.stopped;
    notifyListeners();
  }

  bool _hasNextTrack() {
    if (_queue.isEmpty) return false;
    if (_repeatMode == SpotizenRepeatMode.all || _shuffleEnabled) return true;
    return _currentIndex + 1 < _queue.length;
  }

  void setSleepTimer(Duration? duration) {
    _sleepTimer?.cancel();
    if (duration == null) {
      _sleepEndsAt = null;
      notifyListeners();
      return;
    }
    _sleepEndsAt = DateTime.now().add(duration);
    _sleepTimer = Timer(duration, () {
      _sleepEndsAt = null;
      pause();
      notifyListeners();
    });
    notifyListeners();
  }

  Future<void> setPlaybackSpeed(double speed) async {
    _playbackSpeed = speed.clamp(0.5, 2.0);
    try {
      await audioHandler?.setSpeed(_playbackSpeed);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> playTrack(
    Track track, {
    List<Track>? contextQueue,
    int? startIndex,
  }) async {
    if (contextQueue != null && contextQueue.isNotEmpty) {
      _queue
        ..clear()
        ..addAll(contextQueue);
      _currentIndex = startIndex ??
          _queue.indexWhere((t) => t.id == track.id).clamp(0, _queue.length - 1);
    } else {
      final existingIdx = _queue.indexWhere((t) => t.id == track.id);
      if (existingIdx >= 0) {
        _currentIndex = existingIdx;
      } else {
        _queue.add(track);
        _currentIndex = _queue.length - 1;
      }
    }
    await _startCurrentTrack();
  }

  Future<void> playTracks(
    List<Track> tracks, {
    int startIndex = 0,
    bool shuffle = false,
  }) async {
    if (tracks.isEmpty) return;
    final list = List<Track>.from(tracks);
    if (shuffle) {
      list.shuffle(_rng);
      _shuffleEnabled = true;
    }
    _queue
      ..clear()
      ..addAll(list);
    _currentIndex = startIndex.clamp(0, _queue.length - 1);
    await _startCurrentTrack();
  }

  Future<void> _startCurrentTrack() async {
    final track = currentTrack;
    if (track == null) return;

    final reqId = ++_playRequestId;

    // Immediately stop previous track so old audio NEVER overlaps while new track loads
    final handler = audioHandler;
    if (handler != null) {
      unawaited(handler.pause().catchError((_) {}));
    }

    _errorMessage = null;
    _playbackState = SpotizenPlaybackState.loading;
    _position = Duration.zero;
    _bufferedPosition = Duration.zero;
    _duration = track.duration;
    _loadStagePercent = 15;
    _activeQualityLabel = 'Loading 15%';

    _recordRecentlyPlayed(track);
    notifyListeners();

    if (handler == null) {
      _playbackState = SpotizenPlaybackState.error;
      _errorMessage = 'Audio engine unavailable';
      notifyListeners();
      return;
    }

    try {
      final settings = storage.loadSettings();
      final backendUri = _buildEnrichedBackendStreamUri(track, settings);
      final backendHeaders = await api.buildStreamHeaders();
      final downloadedPath = downloadService?.getLocalPath(track.id);
      final cachedPath = downloadedPath == null ? await audioCache.getCachedPath(track.id) : null;
      if (cachedPath != null || downloadedPath != null) {
        _loadStagePercent = 95;
        notifyListeners();
      } else {
        _loadStagePercent = 40;
        notifyListeners();
      }

      final candidates = await streamResolver.resolveCandidates(
        track: track,
        settings: settings,
        backendStreamUri: backendUri,
        backendHeaders: backendHeaders,
        downloadedLocalPath: downloadedPath,
        cachedLocalPath: cachedPath,
      );

      if (reqId != _playRequestId) return;

      Object? lastErr;
      bool played = false;

      for (final candidate in candidates) {
        if (reqId != _playRequestId) return;
        try {
          _loadStagePercent = 75;
          notifyListeners();
          _activeQualityLabel = candidate.qualityLabel;
          _crossfadeActive = true;
          // A source that hangs must never freeze the player at 75%: give up and try the next one.
          final isLastCandidate = identical(candidate, candidates.last);
          await handler
              .loadAndPlay(
                track: track,
                streamUri: candidate.uri,
                headers: candidate.headers,
                isLocalFile: candidate.isLocalFile,
              )
              .timeout(
                candidate.isLocalFile
                    ? const Duration(seconds: 8)
                    : Duration(seconds: isLastCandidate ? 14 : 6),
              );
          if (reqId != _playRequestId) return;
          if (_playbackSpeed != 1.0) {
            await handler.setSpeed(_playbackSpeed);
          }
          await handler.player.setVolume(volume);
          _crossfadeActive = false;
          _loadStagePercent = 100;
          played = true;
          if (!candidate.isLocalFile) {
            audioCache.cacheInBackground(
              trackId: track.id,
              uri: candidate.uri,
              headers: candidate.headers,
              cacheLimitMb: settings.cacheLimitMb,
            );
          }
          _prefetchUpcoming(settings);
          break;
        } catch (err) {
          lastErr = err;
          _crossfadeActive = false;
        }
      }

      if (!played && reqId == _playRequestId) {
        throw lastErr ?? Exception('Source unavailable');
      }
    } catch (e) {
      if (reqId != _playRequestId) return;
      _crossfadeActive = false;
      _playbackState = SpotizenPlaybackState.error;
      final detail = e.toString().replaceFirst('Exception: ', '').split('\n').first;
      _errorMessage = 'Tap to retry ($detail)';
      notifyListeners();
    }
  }

  Uri _buildEnrichedBackendStreamUri(Track track, AppSettings settings) {
    final base = api.buildStreamUri(track, settings);
    final params = Map<String, String>.from(base.queryParameters);
    params['title'] = track.title;
    params['artist'] = track.artist;
    return base.replace(queryParameters: params);
  }

  /// Warms up the first few songs of a list (for example the Home feed) so tapping one starts instantly.
  Future<void> prefetchTracks(List<Track> tracks) async {
    try {
      final settings = storage.loadSettings();
      if (settings.dataSaverEnabled || tracks.isEmpty) return;
      final headers = await api.buildStreamHeaders();
      for (final t in tracks.take(4)) {
        if (t.sourceName == 'local') continue;
        streamResolver.prefetch(
          track: t,
          settings: settings,
          backendStreamUri: _buildEnrichedBackendStreamUri(t, settings),
          backendHeaders: headers,
        );
      }
    } catch (_) {}
  }

  void _prefetchUpcoming(AppSettings settings) async {
    if (_queue.isEmpty || _currentIndex + 1 >= _queue.length) return;
    final nextTrack = _queue[_currentIndex + 1];
    if (nextTrack.sourceName == 'local') return;
    final headers = await api.buildStreamHeaders();
    streamResolver.prefetch(
      track: nextTrack,
      settings: settings,
      backendStreamUri: _buildEnrichedBackendStreamUri(nextTrack, settings),
      backendHeaders: headers,
    );
  }

  Future<void> togglePlayPause() async {
    if (currentTrack == null) return;
    if (isPlaying) {
      await pause();
    } else if (_playbackState == SpotizenPlaybackState.error ||
        _playbackState == SpotizenPlaybackState.stopped) {
      await _startCurrentTrack();
    } else {
      await play();
    }
  }

  Future<void> play() async {
    try {
      await audioHandler?.play();
    } catch (e) {
      _playbackState = SpotizenPlaybackState.error;
      _errorMessage = e.toString();
      notifyListeners();
    }
  }

  Future<void> pause() async {
    try {
      await audioHandler?.pause();
    } catch (_) {}
  }

  Future<void> stop() async {
    try {
      await audioHandler?.stop();
    } catch (_) {}
    _playbackState = SpotizenPlaybackState.stopped;
    _position = Duration.zero;
    notifyListeners();
  }

  Future<void> next() async {
    if (_queue.isEmpty) return;
    if (_shuffleEnabled && _queue.length > 1) {
      var candidate = _currentIndex;
      while (candidate == _currentIndex) {
        candidate = _rng.nextInt(_queue.length);
      }
      _currentIndex = candidate;
    } else if (_currentIndex + 1 < _queue.length) {
      _currentIndex++;
    } else if (_repeatMode == SpotizenRepeatMode.all) {
      _currentIndex = 0;
    } else {
      return;
    }
    await _startCurrentTrack();
  }

  Future<void> previous() async {
    if (_queue.isEmpty) return;
    if (_position.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }
    if (_currentIndex > 0) {
      _currentIndex--;
    } else if (_repeatMode == SpotizenRepeatMode.all) {
      _currentIndex = _queue.length - 1;
    }
    await _startCurrentTrack();
  }

  Future<void> seek(Duration pos) async {
    final maxMs = duration.inMilliseconds > 0 ? duration.inMilliseconds : pos.inMilliseconds;
    final clamped = Duration(milliseconds: pos.inMilliseconds.clamp(0, maxMs));
    _position = clamped;
    notifyListeners();
    try {
      await audioHandler?.seek(clamped);
      syncDiscordPresence();
    } catch (_) {}
  }

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
    if (_volume > 0) _isMuted = false;
    try {
      await audioHandler?.player.setVolume(volume);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> toggleMute() async {
    _isMuted = !_isMuted;
    try {
      await audioHandler?.player.setVolume(volume);
    } catch (_) {}
    notifyListeners();
  }

  void toggleShuffle() {
    _shuffleEnabled = !_shuffleEnabled;
    notifyListeners();
  }

  void cycleRepeatMode() {
    _repeatMode =
        SpotizenRepeatMode.values[(_repeatMode.index + 1) % SpotizenRepeatMode.values.length];
    notifyListeners();
  }

  void syncDiscordPresence() {
    final settings = storage.loadSettings();
    _discordRpc.updateListening(
      enabled: settings.discordRpcEnabled,
      track: currentTrack,
      isPlaying: isPlaying,
      position: _position,
      duration: duration,
    );
  }

  void syncNotificationSettings(AppSettings settings) {
    syncDiscordPresence();
    audioHandler?.updateNotificationConfig(
      showMediaControls: settings.playbackNotification && settings.mediaControls,
    );
  }

  void addToQueue(Track track) {
    _queue.add(track);
    notifyListeners();
  }

  void playNext(Track track) {
    if (_queue.isEmpty || _currentIndex < 0) {
      _queue.add(track);
    } else {
      _queue.insert(_currentIndex + 1, track);
    }
    notifyListeners();
  }

  void removeFromQueue(int index) {
    if (index < 0 || index >= _queue.length) return;
    _queue.removeAt(index);
    if (index < _currentIndex) {
      _currentIndex--;
    } else if (index == _currentIndex) {
      if (_queue.isEmpty) {
        _currentIndex = -1;
        stop();
      } else {
        _currentIndex = _currentIndex.clamp(0, _queue.length - 1);
        _startCurrentTrack();
      }
    }
    notifyListeners();
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _queue.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    final item = _queue.removeAt(oldIndex);
    _queue.insert(newIndex, item);

    if (_currentIndex == oldIndex) {
      _currentIndex = newIndex;
    } else if (oldIndex < _currentIndex && newIndex >= _currentIndex) {
      _currentIndex--;
    } else if (oldIndex > _currentIndex && newIndex <= _currentIndex) {
      _currentIndex++;
    }
    notifyListeners();
  }

  Future<void> jumpToQueueIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _currentIndex = index;
    await _startCurrentTrack();
  }

  void clearQueue({bool keepCurrent = true}) {
    if (keepCurrent && currentTrack != null) {
      final current = currentTrack!;
      _queue
        ..clear()
        ..add(current);
      _currentIndex = 0;
    } else {
      _queue.clear();
      _currentIndex = -1;
      stop();
    }
    notifyListeners();
  }

  Future<PlaylistItem?> saveQueueAsPlaylist(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || _queue.isEmpty) return null;
    return createPlaylist(trimmed, initialTracks: List<Track>.from(_queue));
  }

  bool isFavorite(String trackId) => _favoriteIds.contains(trackId);

  Future<void> toggleFavorite(Track track) async {
    if (_favoriteIds.contains(track.id)) {
      _favoriteIds.remove(track.id);
      _favorites.removeWhere((t) => t.id == track.id);
    } else {
      _favoriteIds.add(track.id);
      _favorites.insert(0, track);
    }
    notifyListeners();
    await storage.saveFavorites(_favorites);
  }

  void _recordRecentlyPlayed(Track track) {
    _recentlyPlayed.removeWhere((t) => t.id == track.id);
    _recentlyPlayed.insert(0, track);
    if (_recentlyPlayed.length > AppConstants.maxRecentlyPlayed) {
      _recentlyPlayed = _recentlyPlayed.sublist(0, AppConstants.maxRecentlyPlayed);
    }
    storage.saveRecentlyPlayed(_recentlyPlayed);
  }

  void addRecentSearch(String query) {
    final clean = query.trim();
    if (clean.isEmpty) return;
    _recentSearches.removeWhere((q) => q.toLowerCase() == clean.toLowerCase());
    _recentSearches.insert(0, clean);
    if (_recentSearches.length > AppConstants.maxRecentSearches) {
      _recentSearches = _recentSearches.sublist(0, AppConstants.maxRecentSearches);
    }
    notifyListeners();
    storage.saveRecentSearches(_recentSearches);
  }

  void removeRecentSearch(String query) {
    _recentSearches.remove(query);
    notifyListeners();
    storage.saveRecentSearches(_recentSearches);
  }

  Future<PlaylistItem> createPlaylist(
    String name, {
    String description = '',
    List<Track> initialTracks = const [],
  }) async {
    final playlist = PlaylistItem(
      id: 'pl-${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'My Playlist' : name.trim(),
      description: description.trim(),
      tracks: List<Track>.from(initialTracks),
      isUserCreated: true,
      updatedAt: DateTime.now(),
    );
    _playlists.insert(0, playlist);
    notifyListeners();
    await storage.savePlaylists(_playlists);
    return playlist;
  }

  Future<void> renamePlaylist(String playlistId, String newName) async {
    final clean = newName.trim();
    if (clean.isEmpty) return;
    final idx = _playlists.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return;
    _playlists[idx] = _playlists[idx].copyWith(name: clean);
    notifyListeners();
    await storage.savePlaylists(_playlists);
  }

  Future<void> deletePlaylist(String playlistId) async {
    _playlists.removeWhere((p) => p.id == playlistId);
    notifyListeners();
    await storage.savePlaylists(_playlists);
  }

  Future<void> addTrackToPlaylist(String playlistId, Track track) async {
    final idx = _playlists.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return;
    final list = List<Track>.from(_playlists[idx].tracks);
    if (!list.any((t) => t.id == track.id)) {
      list.add(track);
      _playlists[idx] = _playlists[idx].copyWith(tracks: list);
      notifyListeners();
      await storage.savePlaylists(_playlists);
    }
  }

  Future<void> removeTrackFromPlaylist(String playlistId, int trackIndex) async {
    final idx = _playlists.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return;
    final list = List<Track>.from(_playlists[idx].tracks);
    if (trackIndex < 0 || trackIndex >= list.length) return;
    list.removeAt(trackIndex);
    _playlists[idx] = _playlists[idx].copyWith(tracks: list);
    notifyListeners();
    await storage.savePlaylists(_playlists);
  }

  Future<void> reorderPlaylistTracks(String playlistId, int oldIndex, int newIndex) async {
    final idx = _playlists.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return;
    final list = List<Track>.from(_playlists[idx].tracks);
    if (oldIndex < 0 || oldIndex >= list.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    final moved = list.removeAt(oldIndex);
    list.insert(newIndex, moved);
    _playlists[idx] = _playlists[idx].copyWith(tracks: list);
    notifyListeners();
    await storage.savePlaylists(_playlists);
  }

  PlaylistItem? findPlaylist(String id) {
    for (final p in _playlists) {
      if (p.id == id) return p;
    }
    return null;
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    streamResolver.dispose();
    _discordRpc.dispose();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
