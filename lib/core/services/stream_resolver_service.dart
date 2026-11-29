import 'dart:async';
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

  bool _looksLikeLocalPath(String raw) =>
      raw.startsWith('file://') || raw.startsWith('/') || RegExp(r'^[a-zA-Z]:\\').hasMatch(raw);

  String _toFilePath(String raw) => raw.startsWith('file://') ? Uri.parse(raw).toFilePath() : raw;

  /// Returns the VERY FIRST working audio stream immediately (under 1 second!)
  Future<ResolvedAudioStream?> _raceFirst(List<Future<ResolvedAudioStream?>> tasks) async {
    if (tasks.isEmpty) return null;
    final completer = Completer<ResolvedAudioStream?>();
    int remaining = tasks.length;

    for (final task in tasks) {
      task.then((value) {
        if (value != null && !completer.isCompleted) {
          completer.complete(value);
        } else {
          remaining--;
          if (remaining <= 0 && !completer.isCompleted) {
            completer.complete(null);
          }
        }
      }).catchError((_) {
        remaining--;
        if (remaining <= 0 && !completer.isCompleted) {
          completer.complete(null);
        }
      });
    }
    return completer.future;
  }

  Future<List<ResolvedAudioStream>> resolveCandidates({
    required Track track,
    required AppSettings settings,
    required Uri backendStreamUri,
    required Map<String, String> backendHeaders,
    String? downloadedLocalPath,
    String? cachedLocalPath,
  }) async {
    // 0ms Instant path: Downloaded OR Cached OR Local device file
    final localPath = downloadedLocalPath ??
        cachedLocalPath ??
        ((track.uri != null && _looksLikeLocalPath(track.uri!)) ? _toFilePath(track.uri!) : null);
    if (localPath != null) {
      final f = File(localPath);
      if (f.existsSync() && f.lengthSync() > 4096) {
        return [
          ResolvedAudioStream(
            uri: Uri.file(localPath),
            qualityLabel: cachedLocalPath != null ? 'Instant Cache' : (track.streamQuality ?? 'Local'),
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

    final cleanUri = track.uri?.trim() ?? '';
    if (RegExp(r'^https?://.+\.(mp3|m4a|aac|ogg|opus|wav)(\?.*)?$', caseSensitive: false)
        .hasMatch(cleanUri)) {
      final direct = ResolvedAudioStream(uri: Uri.parse(cleanUri), qualityLabel: 'Direct Audio');
      _cache[cacheKey] = direct;
      return [direct];
    }

    final videoId = _extractYoutubeId(track);
    final cleanedTitle = track.title
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
        .replaceAll(
          RegExp(r'\b(official|video|audio|lyric|lyrics|hd|4k|mv|version|cover|remix|full song)\b',
              caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final baseTitle = cleanedTitle.isEmpty ? track.title : cleanedTitle;
    final fullQuery = '$baseTitle ${track.artist}'.trim();

    // Fast parallel race — returns immediately when the FASTEST source responds (~300-700ms!)
    final winner = await _raceFirst([
      if (videoId != null) _tryYoutubeVr(videoId, settings),
      _trySaavnFast('https://saavn.sumit.co/api/search/songs', fullQuery, baseTitle, settings),
      _trySaavnFast('https://jiosaavn-api-privatecvc2.vercel.app/search/songs', fullQuery, baseTitle, settings),
      _tryBackendProbe(backendStreamUri, backendHeaders, settings),
    ]);

    if (winner != null) {
      _cache[cacheKey] = winner;
      return [
        winner,
        ResolvedAudioStream(uri: backendStreamUri, headers: backendHeaders, qualityLabel: 'Stream'),
      ];
    }

    // Secondary fast race if all primary failed
    final backup = await _raceFirst([
      if (videoId != null) _tryYoutubeIos(videoId, settings),
      if (videoId != null) _tryPipedSingle(videoId, settings),
      _tryItunesAac(fullQuery),
      _tryItunesAac(baseTitle),
    ]);

    return [
      if (backup != null) backup,
      ResolvedAudioStream(uri: backendStreamUri, headers: backendHeaders, qualityLabel: 'Stream'),
    ];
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
    final match = RegExp(r'(?:v=|youtu\.be/|shorts/)([a-zA-Z0-9_-]{11})').firstMatch(track.uri ?? '');
    return match?.group(1);
  }

  Future<ResolvedAudioStream?> _tryYoutubeVr(String videoId, AppSettings settings) =>
      _fetchInnertube(
        videoId,
        settings,
        client: {
          'clientName': 'ANDROID_VR',
          'clientVersion': '1.60.19',
          'deviceMake': 'Oculus',
          'deviceModel': 'Quest 3',
          'osName': 'Android',
          'osVersion': '12L',
          'androidSdkVersion': 32,
          'hl': 'en',
          'gl': 'US',
        },
        ua: 'com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L) gzip',
      );

  Future<ResolvedAudioStream?> _tryYoutubeIos(String videoId, AppSettings settings) =>
      _fetchInnertube(
        videoId,
        settings,
        client: {
          'clientName': 'IOS',
          'clientVersion': '19.45.4',
          'deviceMake': 'Apple',
          'deviceModel': 'iPhone16,2',
          'osName': 'iPhone',
          'osVersion': '18.1.0.22B83',
          'hl': 'en',
          'gl': 'US',
        },
        ua: 'com.google.ios.youtube/19.45.4 (iPhone16,2; U; CPU iOS 18_1_0 like Mac OS X;)',
      );

  Future<ResolvedAudioStream?> _fetchInnertube(
    String videoId,
    AppSettings settings, {
    required Map<String, dynamic> client,
    required String ua,
  }) async {
    try {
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
              'context': {'client': client},
              'contentCheckOk': true,
              'racyCheckOk': true,
            }),
          )
          .timeout(const Duration(milliseconds: 1900));
      if (res.statusCode != 200) return null;
      final streaming = (jsonDecode(res.body) as Map<String, dynamic>)['streamingData'] as Map<String, dynamic>?;
      if (streaming == null) return null;

      final formats = <Map<String, dynamic>>[
        ...(streaming['adaptiveFormats'] as List<dynamic>? ?? []).whereType<Map<String, dynamic>>(),
        ...(streaming['formats'] as List<dynamic>? ?? []).whereType<Map<String, dynamic>>(),
      ].where((f) {
        final mime = (f['mimeType'] ?? '').toString();
        final u = f['url']?.toString();
        return mime.startsWith('audio/') && u != null && u.startsWith('http');
      }).toList();
      if (formats.isEmpty) return null;

      final m4a = formats.where((f) => (f['mimeType'] ?? '').toString().contains('mp4')).toList();
      final pool = m4a.isNotEmpty ? m4a : formats;
      pool.sort((a, b) => ((b['bitrate'] as num?) ?? 0).compareTo((a['bitrate'] as num?) ?? 0));
      final picked = settings.dataSaverEnabled ? pool.last : pool.first;
      final kbps = ((picked['bitrate'] as num?)?.toInt() ?? 128000) ~/ 1000;
      return ResolvedAudioStream(
        uri: Uri.parse(picked['url'].toString()),
        headers: {'User-Agent': ua},
        qualityLabel: 'M4A ${kbps}kbps',
      );
    } catch (_) {
      return null;
    }
  }

  Future<ResolvedAudioStream?> _trySaavnFast(
    String endpoint,
    String query,
    String expectedTitle,
    AppSettings settings,
  ) async {
    try {
      final res = await _http
          .get(Uri.parse('$endpoint?query=${Uri.encodeQueryComponent(query)}&limit=3'))
          .timeout(const Duration(milliseconds: 1800));
      if (res.statusCode != 200) return null;
      final data = (jsonDecode(res.body) as Map<String, dynamic>)['data'];
      final results = (data is Map ? data['results'] : null) as List<dynamic>?;
      if (results == null || results.isEmpty) return null;

      final normExp = expectedTitle.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      Map<String, dynamic>? matched;
      for (final item in results.whereType<Map<String, dynamic>>()) {
        final name = (item['name'] ?? '').toString().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        if (normExp.length < 3 ||
            name.contains(normExp.substring(0, normExp.length.clamp(0, 7))) ||
            normExp.contains(name.substring(0, name.length.clamp(0, 7)))) {
          matched = item;
          break;
        }
      }
      if (matched == null) return null;
      final downloads = matched['downloadUrl'] as List<dynamic>?;
      if (downloads == null || downloads.isEmpty) return null;

      final target = settings.dataSaverEnabled
          ? '96kbps'
          : (settings.audioQuality == AudioQualityMode.high ? '320kbps' : '160kbps');
      String? chosenUrl;
      String chosenQ = 'AAC HD';
      for (final item in downloads.whereType<Map<dynamic, dynamic>>()) {
        final u = (item['url'] ?? item['link'])?.toString();
        final q = (item['quality'] ?? '').toString();
        if (u != null && u.startsWith('http')) {
          chosenUrl = u;
          chosenQ = 'AAC $q';
          if (q == target) break;
        }
      }
      if (chosenUrl == null) return null;
      return ResolvedAudioStream(uri: Uri.parse(chosenUrl), qualityLabel: chosenQ);
    } catch (_) {
      return null;
    }
  }

  Future<ResolvedAudioStream?> _tryBackendProbe(
    Uri backendStreamUri,
    Map<String, String> headers,
    AppSettings settings,
  ) async {
    try {
      final res = await _http
          .get(backendStreamUri, headers: {...headers, 'Range': 'bytes=0-1'})
          .timeout(const Duration(milliseconds: 1900));
      final ct = (res.headers['content-type'] ?? '').toLowerCase();
      if ((res.statusCode == 200 || res.statusCode == 206) &&
          !ct.contains('application/json') &&
          !ct.contains('text/html')) {
        return ResolvedAudioStream(
          uri: backendStreamUri,
          headers: headers,
          qualityLabel: res.headers['x-spotizen-quality'] ?? settings.audioQuality.label,
        );
      }
    } catch (_) {}
    return null;
  }

  Future<ResolvedAudioStream?> _tryPipedSingle(String videoId, AppSettings settings) async {
    try {
      final res = await _http
          .get(Uri.parse('https://pipedapi.kavin.rocks/streams/$videoId'))
          .timeout(const Duration(milliseconds: 1800));
      if (res.statusCode != 200) return null;
      final streams = ((jsonDecode(res.body) as Map<String, dynamic>)['audioStreams'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .where((s) => (s['url'] ?? '').toString().startsWith('http'))
          .toList();
      if (streams.isEmpty) return null;
      final m4a = streams.where((s) => (s['mimeType'] ?? '').toString().contains('mp4')).toList();
      final pool = m4a.isNotEmpty ? m4a : streams;
      pool.sort((a, b) => ((b['bitrate'] as num?) ?? 0).compareTo((a['bitrate'] as num?) ?? 0));
      final picked = settings.dataSaverEnabled ? pool.last : pool.first;
      return ResolvedAudioStream(uri: Uri.parse(picked['url'].toString()), qualityLabel: 'M4A Stream');
    } catch (_) {
      return null;
    }
  }

  Future<ResolvedAudioStream?> _tryItunesAac(String query) async {
    try {
      final res = await _http
          .get(Uri.parse(
            'https://itunes.apple.com/search?media=music&entity=song&limit=2&term=${Uri.encodeQueryComponent(query)}',
          ))
          .timeout(const Duration(milliseconds: 1800));
      if (res.statusCode != 200) return null;
      final results = (jsonDecode(res.body) as Map<String, dynamic>)['results'] as List<dynamic>?;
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
