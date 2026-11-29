import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class AudioCacheService {
  final Set<String> _activeCaching = {};
  Directory? _cacheDir;

  Future<Directory?> _dir() async {
    if (kIsWeb) return null;
    if (_cacheDir != null) return _cacheDir;
    try {
      final base = await getTemporaryDirectory();
      final d = Directory('${base.path}${Platform.pathSeparator}spotizen_audio_cache');
      if (!await d.exists()) await d.create(recursive: true);
      _cacheDir = d;
      return d;
    } catch (_) {
      return null;
    }
  }

  String _key(String trackId) => trackId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  Future<String?> getCachedPath(String trackId) async {
    final d = await _dir();
    if (d == null) return null;
    final f = File('${d.path}${Platform.pathSeparator}${_key(trackId)}.m4a');
    try {
      if (await f.exists() && await f.length() > 16384) {
        return f.path;
      }
    } catch (_) {}
    return null;
  }

  void cacheInBackground({
    required String trackId,
    required Uri uri,
    required Map<String, String> headers,
    required int cacheLimitMb,
  }) async {
    if (kIsWeb || uri.scheme == 'file' || _activeCaching.contains(trackId)) return;
    if (await getCachedPath(trackId) != null) return;
    final d = await _dir();
    if (d == null) return;

    _activeCaching.add(trackId);
    final client = http.Client();
    final partFile = File('${d.path}${Platform.pathSeparator}${_key(trackId)}.part');
    final finalFile = File('${d.path}${Platform.pathSeparator}${_key(trackId)}.m4a');

    try {
      final req = http.Request('GET', uri);
      req.headers.addAll({
        'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36',
        ...headers,
      });
      final res = await client.send(req).timeout(const Duration(seconds: 20));
      final ct = (res.headers['content-type'] ?? '').toLowerCase();
      if ((res.statusCode == 200 || res.statusCode == 206) &&
          !ct.contains('text/html') &&
          !ct.contains('application/json')) {
        final sink = partFile.openWrite();
        int written = 0;
        await for (final chunk in res.stream) {
          written += chunk.length;
          if (written > 25 * 1024 * 1024) break; // 25MB max per track safety cap
          sink.add(chunk);
        }
        await sink.flush();
        await sink.close();
        if (written > 16384) {
          if (await finalFile.exists()) await finalFile.delete();
          await partFile.rename(finalFile.path);
          await _trimToLimit(d, (cacheLimitMb * 0.7).round().clamp(50, 2048) * 1024 * 1024);
        } else if (await partFile.exists()) {
          await partFile.delete();
        }
      }
    } catch (_) {
      try {
        if (await partFile.exists()) await partFile.delete();
      } catch (_) {}
    } finally {
      client.close();
      _activeCaching.remove(trackId);
    }
  }

  Future<void> _trimToLimit(Directory d, int maxBytes) async {
    try {
      final files = d.listSync().whereType<File>().where((f) => f.path.endsWith('.m4a')).toList();
      int total = 0;
      final stats = <(File, FileStat)>[];
      for (final f in files) {
        final s = await f.stat();
        total += s.size;
        stats.add((f, s));
      }
      if (total <= maxBytes) return;
      stats.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
      for (final item in stats) {
        if (total <= maxBytes) break;
        total -= item.$2.size;
        await item.$1.delete();
      }
    } catch (_) {}
  }

  Future<void> clearAll() async {
    final d = await _dir();
    if (d == null) return;
    try {
      if (await d.exists()) await d.delete(recursive: true);
      _cacheDir = null;
    } catch (_) {}
  }
}
