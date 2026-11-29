import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/media_models.dart';
import '../models/settings_models.dart';

class ResolvedAudioStream {
  final Uri uri;
  final Map<String, String> headers;
  final String qualityLabel;
  final bool isLocalFile;

  const ResolvedAudioStream({
    required this.uri,
    this.headers = const {},
    this.qualityLabel = 'High Quality',
    this.isLocalFile = false,
  });
}

class StreamResolverService {
  final http.Client _http = http.Client();
  final Map<String, ResolvedAudioStream> _cache = {};

  bool _looksLikeLocalPath(String raw) {
    if (raw.startsWith('file://')) return true;
    if (raw.startsWith('/')) return true;
    if (RegExp(r'^[a-zA-Z]:\\').hasMatch(raw)) return true;
    return false;
  }

  String _toFilePath(String raw) {
    return raw.startsWith('file://') ? Uri.parse(raw).toFilePath() : raw;
  }

  Future<List<ResolvedAudioStream>> resolveCandidates({
    required Track track,
    required AppSettings settings,
    required Uri backendStreamUri,
    required Map<String, String> backendHeaders,
    String? downloadedLocalPath,
  }) async {
    // 1. Offline / Downloaded / Local audio file FIRST (0ms instant!)
    final localCandidate = downloadedLocalPath ??
        ((track.uri != null && _looksLikeLocalPath(track.uri!)) ? _toFilePath(track.uri!) : null);
    if (localCandidate != null) {
      final f = File(localCandidate);
      if (f.existsSync() && f.lengthSync() > 4096) {
        return [
          ResolvedAudioStream(
            uri: Uri.file(localCandidate),
            qualityLabel: track.streamQuality ?? 'Local Audio',
            isLocalFile: true,
          ),
        ];
      }
    }

    final qualityKey = settings.dataSaverEnabled ? 'saver' : settings.audioQuality.apiValue;
    final cacheKey = '${track.id}:$qualityKey';
    final cached = _cache[cacheKey];
    if (cached != null) {
      return [
        cached,
        ResolvedAudioStream(uri: backendStreamUri, headers: backendHeaders, qualityLabel: 'Stream'),
      ];
    }

    final candidates = <ResolvedAudioStream>[];
    final cleanUri = track.uri?.trim() ?? '';

    // 2. Direct audio URL (.mp3/.m4a/.aac/.ogg)
    if (RegExp(r'^https?://.+\.(mp3|m4a|aac|ogg|opus|wav)(\?.*)?$', caseSensitive: false)
        .hasMatch(cleanUri)) {
      final direct = ResolvedAudioStream(uri: Uri.parse(cleanUri), qualityLabel: 'Direct Audio');
      _cache[cacheKey] = direct;
      candidates.add(direct);
    }

    final videoId = _extractYoutubeId(track);
    final cleanedTitle = track.title
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
        .replaceAll(
          RegExp(r'\b(official|video|audio|lyric|lyrics|hd|4k|mv|version|acoustic|cover|remix|full song)\b',
              caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final fullQuery = '${cleanedTitle.isEmpty ? track.title : cleanedTitle} ${track.artist}'.trim();

    // 3. Run Client YouTube InnerTube + JioSaavn CDN + Piped + Backend Probe IN PARALLEL (< 1 sec!)
    final futures = <Future<ResolvedAudioStream?>>[
      if (videoId != null) _tryClientYoutubeInnertube(videoId, settings),
      _trySaavnCdn(fullQuery, cleanedTitle.isEmpty ? track.title : cleanedTitle, settings),
      if (videoId != null) _tryPipedStream(videoId, settings),
      _tryBackendIfHealthy(backendStreamUri, backendHeaders, settings),
    ];

    final results = await Future.wait(futures);
    for (final r in results) {
      if (r != null) {
        _cache.putIfAbsent(cacheKey, () => r);
        candidates.add(r);
      }
    }

    // 4. Fallback: Simplified Title-only JioSaavn + Apple iTunes AAC (100% playable M4A)
    if (candidates.isEmpty) {
      final fallbackResults = await Future.wait([
        if (cleanedTitle.isNotEmpty) _trySaavnCdn(cleanedTitle, cleanedTitle, settings),
        _tryItunesAac(fullQuery),
        if (cleanedTitle.isNotEmpty) _tryItunesAac(cleanedTitle),
      ]);
      for (final r in fallbackResults) {
        if (r != null) candidates.add(r);
      }
    }

    // 5. Final fallback to backend proxy
    candidates.add(
      ResolvedAudioStream(
        uri: backendStreamUri,
        headers: backendHeaders,
        qualityLabel: 'Stream',
      ),
    );

    return candidates;
  }

  void prefetch({
    required Track track,
    required AppSettings settings,
    required Uri backendStreamUri,
    required Map<String, String> backendHeaders,
  }) {
    resolveCandidates(
      track: track,
      settings: settings,
      backendStreamUri: backendStreamUri,
      backendHeaders: backendHeaders,
    ).catchError((_) => <ResolvedAudioStream>[]);
  }

  String? _extractYoutubeId(Track track) {
    final id = track.id.trim();
    if (RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(id)) return id;
    final uri = track.uri ?? '';
    final match = RegExp(r'(?:v=|youtu\.be/|shorts/)([a-zA-Z0-9_-]{11})').firstMatch(uri);
    return match?.group(1);
  }

  /// Resolves the exact ORIGINAL YouTube audio stream directly from the device's own IP
  /// using YouTube InnerTube ANDROID_VR / IOS clients (zero datacenter IP blocking!).
  Future<ResolvedAudioStream?> _tryClientYoutubeInnertube(
    String videoId,
    AppSettings settings,
  ) async {
    final clients = [
      {
        'clientName': 'ANDROID_VR',
        'clientVersion': '1.60.19',
        'deviceMake': 'Oculus',
        'deviceModel': 'Quest 3',
        'osName': 'Android',
        'osVersion': '12L',
        'androidSdkVersion': 32,
        'ua': 'com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip',
      },
      {
        'clientName': 'IOS',
        'clientVersion': '19.45.4',
        'deviceMake': 'Apple',
        'deviceModel': 'iPhone16,2',
        'osName': 'iPhone',
        'osVersion': '18.1.0.22B83',
        'ua': 'com.google.ios.youtube/19.45.4 (iPhone16,2; U; CPU iOS 18_1_0 like Mac OS X;)',
      },
    ];

    for (final c in clients) {
      try {
        final ua = c['ua'] as String;
        final clientCtx = Map<String, dynamic>.from(c)..remove('ua');
        final res = await _http
            .post(
              Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
              headers: {
                'Content-Type': 'application/json',
                'User-Agent': ua,
                'Origin': 'https://www.youtube.com',
              },
              body: jsonEncode({
                'videoId': videoId,
                'context': {
                  'client': {
                    ...clientCtx,
                    'hl': 'en',
                    'gl': 'US',
                  },
                },
                'contentCheckOk': true,
                'racyCheckOk': true,
              }),
            )
            .timeout(const Duration(milliseconds: 2800));

        if (res.statusCode != 200) continue;
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final streamingData = data['streamingData'] as Map<String, dynamic>?;
        if (streamingData == null) continue;

        final formats = <Map<String, dynamic>>[
          ...(streamingData['adaptiveFormats'] as List<dynamic>? ?? [])
              .whereType<Map<String, dynamic>>(),
          ...(streamingData['formats'] as List<dynamic>? ?? [])
              .whereType<Map<String, dynamic>>(),
        ];

        final audioOnly = formats.where((f) {
          final mime = (f['mimeType'] ?? '').toString();
          final u = f['url']?.toString();
          return mime.startsWith('audio/') && u != null && u.startsWith('http');
        }).toList();

        if (audioOnly.isEmpty) continue;

        final m4a = audioOnly.where((f) => (f['mimeType'] ?? '').toString().contains('mp4')).toList();
        final pool = m4a.isNotEmpty ? m4a : audioOnly;
        pool.sort((a, b) => ((b['bitrate'] as num?) ?? 0).compareTo((a['bitrate'] as num?) ?? 0));

        final picked = settings.dataSaverEnabled ? pool.last : pool.first;
        final url = picked['url'].toString();
        final kbps = ((picked['bitrate'] as num?)?.toInt() ?? 128000) ~/ 1000;

        return ResolvedAudioStream(
          uri: Uri.parse(url),
          headers: {'User-Agent': ua},
          qualityLabel: 'YouTube M4A ${kbps}kbps',
        );
      } catch (_) {}
    }
    return null;
  }

  Future<ResolvedAudioStream?> _trySaavnCdn(
    String query,
    String expectedTitle,
    AppSettings settings,
  ) async {
    final endpoints = [
      'https://saavn.sumit.co/api/search/songs?query=${Uri.encodeQueryComponent(query)}&limit=3',
      'https://jiosaavn-api-privatecvc2.vercel.app/search/songs?query=${Uri.encodeQueryComponent(query)}&limit=3',
    ];
    final normExpected = expectedTitle.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

    for (final url in endpoints) {
      try {
        final res = await _http.get(Uri.parse(url)).timeout(const Duration(milliseconds: 2400));
        if (res.statusCode != 200) continue;
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final data = body['data'];
        final results = (data is Map ? data['results'] : null) as List<dynamic>?;
        if (results == null || results.isEmpty) continue;

        Map<String, dynamic>? matched;
        for (final item in results.whereType<Map<String, dynamic>>()) {
          final name = (item['name'] ?? '').toString().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
          if (normExpected.length < 3 ||
              name.contains(normExpected.substring(0, normExpected.length.clamp(0, 7))) ||
              normExpected.contains(name.substring(0, name.length.clamp(0, 7)))) {
            matched = item;
            break;
          }
        }
        if (matched == null) continue;

        final downloads = matched['downloadUrl'] as List<dynamic>?;
        if (downloads == null || downloads.isEmpty) continue;

        final targetQuality = settings.dataSaverEnabled
            ? '96kbps'
            : (settings.audioQuality == AudioQualityMode.high ? '320kbps' : '160kbps');

        String? chosenUrl;
        String chosenQuality = 'AAC HD';
        for (final item in downloads.whereType<Map<dynamic, dynamic>>()) {
          final u = (item['url'] ?? item['link'])?.toString();
          final q = (item['quality'] ?? '').toString();
          if (u != null && u.startsWith('http')) {
            chosenUrl = u;
            chosenQuality = 'AAC $q';
            if (q == targetQuality) break;
          }
        }
        if (chosenUrl != null) {
          return ResolvedAudioStream(uri: Uri.parse(chosenUrl), qualityLabel: chosenQuality);
        }
      } catch (_) {}
    }
    return null;
  }

  Future<ResolvedAudioStream?> _tryPipedStream(String videoId, AppSettings settings) async {
    const instances = [
      'https://pipedapi.kavin.rocks',
      'https://api.piped.private.coffee',
      'https://pipedapi.adminforge.de',
    ];
    for (final host in instances) {
      try {
        final res = await _http
            .get(Uri.parse('$host/streams/$videoId'))
            .timeout(const Duration(milliseconds: 2200));
        if (res.statusCode != 200) continue;
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final streams = (data['audioStreams'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>()
            .where((s) => (s['url'] ?? '').toString().startsWith('http'))
            .toList();
        if (streams.isEmpty) continue;
        final m4a = streams.where((s) => (s['mimeType'] ?? '').toString().contains('mp4')).toList();
        final pool = m4a.isNotEmpty ? m4a : streams;
        pool.sort((a, b) => ((b['bitrate'] as num?) ?? 0).compareTo((a['bitrate'] as num?) ?? 0));
        final picked = settings.dataSaverEnabled ? pool.last : pool.first;
        return ResolvedAudioStream(
          uri: Uri.parse(picked['url'].toString()),
          qualityLabel: 'M4A Stream',
        );
      } catch (_) {}
    }
    return null;
  }

  Future<ResolvedAudioStream?> _tryBackendIfHealthy(
    Uri backendStreamUri,
    Map<String, String> backendHeaders,
    AppSettings settings,
  ) async {
    try {
      final req = http.Request('GET', backendStreamUri)
        ..headers.addAll({...backendHeaders, 'Range': 'bytes=0-1'});
      final res = await _http.send(req).timeout(const Duration(milliseconds: 2600));
      final ct = (res.headers['content-type'] ?? '').toLowerCase();
      if ((res.statusCode == 200 || res.statusCode == 206) &&
          !ct.contains('application/json') &&
          !ct.contains('text/html')) {
        return ResolvedAudioStream(
          uri: backendStreamUri,
          headers: backendHeaders,
          qualityLabel: res.headers['x-spotizen-quality'] ?? settings.audioQuality.label,
        );
      }
    } catch (_) {}
    return null;
  }

  Future<ResolvedAudioStream?> _tryItunesAac(String query) async {
    try {
      final uri = Uri.parse(
        'https://itunes.apple.com/search?media=music&entity=song&limit=2&term=${Uri.encodeQueryComponent(query)}',
      );
      final res = await _http.get(uri).timeout(const Duration(milliseconds: 2400));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final results = data['results'] as List<dynamic>?;
      if (results == null || results.isEmpty) return null;
      final preview = (results.first as Map<String, dynamic>)['previewUrl']?.toString();
      if (preview != null && preview.startsWith('http')) {
        return ResolvedAudioStream(uri: Uri.parse(preview), qualityLabel: 'AAC 256kbps');
      }
    } catch (_) {}
    return null;
  }

  void dispose() {
    _http.close();
  }
}
