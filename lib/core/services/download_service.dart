import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/media_models.dart';
import '../models/settings_models.dart';
import 'stream_resolver_service.dart';

class DownloadService extends ChangeNotifier {
  static const _kDownloadsKey = 'spotizen_downloads_v2';
  final http.Client _http = http.Client();

  List<Track> _downloads = [];
  final Map<String, double> _progress = {};

  List<Track> get downloads => List.unmodifiable(_downloads);
  Map<String, double> get activeProgress => Map.unmodifiable(_progress);

  bool isDownloaded(String trackId) => _downloads.any((t) => t.id == trackId);
  bool isDownloading(String trackId) => _progress.containsKey(trackId);
  double progressFor(String trackId) => _progress[trackId] ?? 0.0;

  String? getLocalPath(String trackId) {
    for (final t in _downloads) {
      if (t.id == trackId && t.uri != null && t.uri!.isNotEmpty) {
        final raw = t.uri!.startsWith('file://') ? Uri.parse(t.uri!).toFilePath() : t.uri!;
        final f = File(raw);
        if (f.existsSync() && f.lengthSync() > 4096) return raw;
      }
    }
    return null;
  }

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kDownloadsKey);
      if (raw != null) {
        final list = (jsonDecode(raw) as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(Track.fromJson)
            .where((t) {
              if (t.uri == null) return false;
              final p = t.uri!.startsWith('file://') ? Uri.parse(t.uri!).toFilePath() : t.uri!;
              final f = File(p);
              return f.existsSync() && f.lengthSync() > 4096;
            })
            .toList();
        _downloads = list;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<Directory> _getDownloadDir() async {
    if (!kIsWeb && Platform.isAndroid) {
      final ext = await getExternalStorageDirectory();
      final dir = Directory('${(ext ?? await getApplicationDocumentsDirectory()).path}/SpotizenDownloads');
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir;
    }
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}SpotizenDownloads');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Track?> downloadTrack({
    required Track track,
    required StreamResolverService resolver,
    required AppSettings settings,
    required Uri backendStreamUri,
    required Map<String, String> backendHeaders,
  }) async {
    if (_progress.containsKey(track.id)) return null;
    _progress[track.id] = 0.05;
    notifyListeners();

    try {
      final candidates = await resolver.resolveCandidates(
        track: track,
        settings: settings.copyWith(audioQuality: AudioQualityMode.high, dataSaverEnabled: false),
        backendStreamUri: backendStreamUri,
        backendHeaders: backendHeaders,
      );

      final dir = await _getDownloadDir();
      final safeName = '${track.title} - ${track.artist}'
          .replaceAll(RegExp(r'[^a-zA-Z0-9 _.-]'), '')
          .trim();
      final fileBase = safeName.isEmpty ? track.id : safeName;

      for (final candidate in candidates) {
        if (candidate.isLocalFile) continue;
        try {
          final req = http.Request('GET', candidate.uri);
          req.headers.addAll({
            'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/128.0.0.0 Mobile Safari/537.36',
            ...candidate.headers,
          });
          final res = await _http.send(req).timeout(const Duration(seconds: 15));
          if (res.statusCode != 200 && res.statusCode != 206) continue;

          final contentType = (res.headers['content-type'] ?? '').toLowerCase();
          if (contentType.contains('text/html') || contentType.contains('application/json')) {
            continue;
          }

          final ext = contentType.contains('mpeg') ? 'mp3' : 'm4a';
          final filePath = '${dir.path}${Platform.pathSeparator}${fileBase}_${track.id.hashCode.abs()}.$ext';
          final file = File(filePath);
          final sink = file.openWrite();

          final totalBytes = res.contentLength ?? 0;
          int received = 0;

          await for (final chunk in res.stream) {
            sink.add(chunk);
            received += chunk.length;
            if (totalBytes > 0) {
              _progress[track.id] = (received / totalBytes).clamp(0.05, 0.98);
              notifyListeners();
            }
          }
          await sink.flush();
          await sink.close();

          if (await file.length() > 16384) {
            final saved = track.copyWith(
              uri: Uri.file(filePath).toString(),
              sourceName: 'downloaded',
              streamQuality: 'Offline ${ext.toUpperCase()}',
            );
            _downloads.removeWhere((t) => t.id == track.id);
            _downloads.insert(0, saved);
            await _persist();
            _progress.remove(track.id);
            notifyListeners();
            return saved;
          } else {
            if (await file.exists()) await file.delete();
          }
        } catch (_) {}
      }
    } catch (_) {}

    _progress.remove(track.id);
    notifyListeners();
    return null;
  }

  Future<void> deleteDownload(String trackId) async {
    final idx = _downloads.indexWhere((t) => t.id == trackId);
    if (idx < 0) return;
    final t = _downloads.removeAt(idx);
    try {
      if (t.uri != null) {
        final p = t.uri!.startsWith('file://') ? Uri.parse(t.uri!).toFilePath() : t.uri!;
        final f = File(p);
        if (await f.exists()) await f.delete();
      }
    } catch (_) {}
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kDownloadsKey, jsonEncode(_downloads.map((t) => t.toJson()).toList()));
    } catch (_) {}
  }

  @override
  void dispose() {
    _http.close();
    super.dispose();
  }
}
