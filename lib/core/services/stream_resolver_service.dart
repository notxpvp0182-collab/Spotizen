import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/media_models.dart';
import '../models/settings_models.dart';

class ResolvedAudioStream {
  final Uri uri;
  final Map<String, String> headers;
  final String qualityLabel;

  const ResolvedAudioStream({
    required this.uri,
    this.headers = const {},
    this.qualityLabel = 'High Quality',
  });
}

class StreamResolverService {
  final http.Client _http = http.Client();
  final Map<String, ResolvedAudioStream> _cache = {};

  Future<List<ResolvedAudioStream>> resolveCandidates({
    required Track track,
    required AppSettings settings,
    required Uri backendStreamUri,
    required Map<String, String> backendHeaders,
  }) async {
    final cacheKey = '${track.id}:${settings.dataSaverEnabled ? 'saver' : settings.audioQuality.apiValue}';
    final cached = _cache[cacheKey];
    if (cached != null) {
      return [
        cached,
        ResolvedAudioStream(uri: backendStreamUri, headers: backendHeaders, qualityLabel: 'Lavalink Stream'),
      ];
    }

    final candidates = <ResolvedAudioStream>[];
    final cleanUri = track.uri?.trim() ?? '';

    // 1. If track.uri is already a direct audio file stream
    if (RegExp(r'\.(mp3|m4a|aac|ogg|opus|wav)(\?.*)?$', caseSensitive: false).hasMatch(cleanUri)) {
      final direct = ResolvedAudioStream(uri: Uri.parse(cleanUri), qualityLabel: 'Direct Source');
      _cache[cacheKey] = direct;
      candidates.add(direct);
    }

    // 2. Clean search query from title & artist
    final cleanedTitle = track.title
        .replaceAll(RegExp(r'\([^)]*official[^)]*\)|\[[^\]]*official[^\]]*\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\b(official video|official audio|lyric video|lyrics|hd|4k|mv)\b', caseSensitive: false), '')
        .trim();
    final query = '$cleanedTitle ${track.artist}'.trim();

    // 3. JioSaavn Direct High-Speed CDN (320kbps / 160kbps / 96kbps M4A/MP4 AAC)
    final saavnStream = await _trySaavnCdn(query, settings);
    if (saavnStream != null) {
      _cache[cacheKey] = saavnStream;
      candidates.add(saavnStream);
    }

    // 4. Piped Direct YouTube Audio Stream (M4A)
    final videoId = _extractYoutubeId(track);
    if (videoId != null) {
      final pipedStream = await _tryPipedStream(videoId, settings);
      if (pipedStream != null) {
        _cache.putIfAbsent(cacheKey, () => pipedStream);
        candidates.add(pipedStream);
      }
    }

    // 5. Backend Lavalink Stream Proxy (verified via fast range probe)
    if (await _probeBackendStream(backendStreamUri, backendHeaders)) {
      final backendResolved = ResolvedAudioStream(
        uri: backendStreamUri,
        headers: backendHeaders,
        qualityLabel: settings.dataSaverEnabled ? 'Data Saver' : settings.audioQuality.label,
      );
      _cache.putIfAbsent(cacheKey, () => backendResolved);
      candidates.add(backendResolved);
    }

    // 6. Apple/iTunes AAC M4A Fallback so playback never fails
    final itunesStream = await _tryItunesAac(query);
    if (itunesStream != null) {
      candidates.add(itunesStream);
    }

    // 7. Always keep backend URI as final candidate
    candidates.add(
      ResolvedAudioStream(
        uri: backendStreamUri,
        headers: backendHeaders,
        qualityLabel: settings.audioQuality.label,
      ),
    );

    return candidates;
  }

  Future<ResolvedAudioStream?> _trySaavnCdn(String query, AppSettings settings) async {
    final endpoints = [
      'https://saavn.sumit.co/api/search/songs?query=${Uri.encodeQueryComponent(query)}&limit=3',
      'https://jiosaavn-api-privatecvc2.vercel.app/search/songs?query=${Uri.encodeQueryComponent(query)}&limit=3',
    ];
    for (final url in endpoints) {
      try {
        final res = await _http.get(Uri.parse(url)).timeout(const Duration(milliseconds: 3200));
        if (res.statusCode != 200) continue;
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final data = body['data'];
        final results = (data is Map ? data['results'] : null) as List<dynamic>?;
        if (results == null || results.isEmpty) continue;

        final first = results.first as Map<String, dynamic>;
        final downloads = first['downloadUrl'] as List<dynamic>?;
        if (downloads == null || downloads.isEmpty) continue;

        final targetQuality = settings.dataSaverEnabled
            ? '96kbps'
            : (settings.audioQuality == AudioQualityMode.high ? '320kbps' : '160kbps');

        String? chosenUrl;
        String chosenQuality = 'AAC Stream';
        for (final item in downloads) {
          if (item is Map) {
            final u = (item['url'] ?? item['link'])?.toString();
            final q = (item['quality'] ?? '').toString();
            if (u != null && u.startsWith('http')) {
              chosenUrl = u;
              chosenQuality = 'AAC $q';
              if (q == targetQuality) break;
            }
          }
        }
        if (chosenUrl != null) {
          return ResolvedAudioStream(
            uri: Uri.parse(chosenUrl),
            qualityLabel: chosenQuality,
          );
        }
      } catch (_) {}
    }
    return null;
  }

  String? _extractYoutubeId(Track track) {
    final id = track.id.trim();
    if (RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(id)) return id;
    final uri = track.uri ?? '';
    final match = RegExp(r'(?:v=|youtu\.be/)([a-zA-Z0-9_-]{11})').firstMatch(uri);
    return match?.group(1);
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
            .timeout(const Duration(milliseconds: 3000));
        if (res.statusCode != 200) continue;
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final streams = data['audioStreams'] as List<dynamic>?;
        if (streams == null || streams.isEmpty) continue;

        Map<String, dynamic>? best;
        for (final s in streams.whereType<Map<String, dynamic>>()) {
          final mime = (s['mimeType'] ?? '').toString();
          final url = (s['url'] ?? '').toString();
          if (!url.startsWith('http')) continue;
          if (mime.contains('mp4') || mime.contains('m4a')) {
            best = s;
            if (!settings.dataSaverEnabled) break;
          }
          best ??= s;
        }
        if (best != null) {
          final url = best['url'].toString();
          final bitrate = best['bitrate']?.toString() ?? '';
          return ResolvedAudioStream(
            uri: Uri.parse(url),
            qualityLabel: bitrate.isNotEmpty ? 'M4A ${(int.tryParse(bitrate) ?? 128000) ~/ 1000}kbps' : 'M4A Stream',
          );
        }
      } catch (_) {}
    }
    return null;
  }

  Future<bool> _probeBackendStream(Uri uri, Map<String, String> headers) async {
    try {
      final probeHeaders = <String, String>{...headers, 'Range': 'bytes=0-1'};
      final req = http.Request('GET', uri)..headers.addAll(probeHeaders);
      final streamed = await _http.send(req).timeout(const Duration(milliseconds: 2800));
      final ok = streamed.statusCode == 200 || streamed.statusCode == 206;
      return ok;
    } catch (_) {
      return false;
    }
  }

  Future<ResolvedAudioStream?> _tryItunesAac(String query) async {
    try {
      final uri = Uri.parse(
        'https://itunes.apple.com/search?media=music&entity=song&limit=2&term=${Uri.encodeQueryComponent(query)}',
      );
      final res = await _http.get(uri).timeout(const Duration(milliseconds: 2800));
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
