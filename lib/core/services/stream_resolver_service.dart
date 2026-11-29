import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/media_models.dart';
import '../models/settings_models.dart';
import 'api_client.dart';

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

  Future<List<ResolvedAudioStream>> resolveCandidates({
    required Track track,
    required AppSettings settings,
    required ApiClient api,
  }) async {
    // 1. Local file plays offline in <20ms
    if (track.sourceName == 'local' && track.uri != null && track.uri!.isNotEmpty) {
      return [
        ResolvedAudioStream(
          uri: Uri.file(track.uri!),
          qualityLabel: track.streamQuality ?? 'Local Audio',
          isLocalFile: true,
        ),
      ];
    }

    final cacheKey =
        '${track.id}:${settings.dataSaverEnabled ? 'saver' : settings.audioQuality.apiValue}';
    final cached = _cache[cacheKey];
    if (cached != null) return [cached];

    final candidates = <ResolvedAudioStream>[];
    final backendUri = api.buildStreamUri(track, settings);
    final backendHeaders = await api.buildStreamHeaders();

    // 2. Primary: Spotizen Backend v2.0 (/api/resolve -> Original YouTube audio via youtubei.js + Lavalink!)
    final resolved = await api.resolveViaBackend(track, settings);
    if (resolved != null && resolved['url'] != null) {
      final urlStr = resolved['url'].toString();
      final qLabel = (resolved['qualityLabel'] ?? 'Lavalink HD').toString();
      // Prefer direct CDN URL if non-IP-locked (fast), with Backend Proxy stream right behind it!
      if (urlStr.startsWith('http') && !urlStr.contains('googlevideo.com')) {
        final direct = ResolvedAudioStream(uri: Uri.parse(urlStr), qualityLabel: qLabel);
        _cache[cacheKey] = direct;
        candidates.add(direct);
      }
      final proxied = ResolvedAudioStream(
        uri: backendUri,
        headers: backendHeaders,
        qualityLabel: qLabel,
      );
      _cache.putIfAbsent(cacheKey, () => proxied);
      candidates.add(proxied);
      return candidates;
    }

    // 3. Fast fallback if backend is unreachable: JioSaavn + Piped
    final cleanQuery = '${track.title} ${track.artist}'.trim();
    final saavn = await _trySaavn(cleanQuery, settings);
    if (saavn != null) {
      _cache[cacheKey] = saavn;
      candidates.add(saavn);
    }

    candidates.add(
      ResolvedAudioStream(
        uri: backendUri,
        headers: backendHeaders,
        qualityLabel: settings.audioQuality.label,
      ),
    );
    return candidates;
  }

  Future<ResolvedAudioStream?> _trySaavn(String query, AppSettings settings) async {
    try {
      final uri = Uri.parse(
        'https://saavn.sumit.co/api/search/songs?query=${Uri.encodeQueryComponent(query)}&limit=2',
      );
      final res = await _http.get(uri).timeout(const Duration(milliseconds: 2800));
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final results = (body['data']?['results']) as List<dynamic>?;
      if (results == null || results.isEmpty) return null;
      final downloads = (results.first as Map<String, dynamic>)['downloadUrl'] as List<dynamic>?;
      if (downloads == null || downloads.isEmpty) return null;
      final target = settings.dataSaverEnabled ? '96kbps' : '320kbps';
      String? url;
      for (final d in downloads.whereType<Map<String, dynamic>>()) {
        final u = (d['url'] ?? d['link'])?.toString();
        if (u != null && u.startsWith('http')) {
          url = u;
          if (d['quality'] == target) break;
        }
      }
      if (url != null) {
        return ResolvedAudioStream(uri: Uri.parse(url), qualityLabel: 'AAC $target');
      }
    } catch (_) {}
    return null;
  }

  void clearCache() => _cache.clear();
  void dispose() => _http.close();
}
