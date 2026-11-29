import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/media_models.dart';
import '../models/settings_models.dart';
import 'api_client.dart';
import 'local_music_service.dart';

class DownloadService extends ChangeNotifier {
  final ApiClient api;
  final LocalMusicService localMusic;
  final Map<String, double> _progress = {};

  DownloadService({required this.api, required this.localMusic});

  double? progressFor(String trackId) => _progress[trackId];
  bool isDownloading(String trackId) => _progress.containsKey(trackId);

  Future<String?> downloadTrack(Track track, AppSettings settings) async {
    if (track.sourceName == 'local') return track.uri;
    if (_progress.containsKey(track.id)) return null;

    _progress[track.id] = 0.05;
    notifyListeners();

    final client = http.Client();
    try {
      if (Platform.isAndroid) {
        await localMusic.ensurePermission();
      }
      final dir = await localMusic.getSpotizenDownloadDir();
      final downloadUri = api.buildDownloadUri(track, settings);
      final headers = await api.buildStreamHeaders();

      final request = http.Request('GET', downloadUri)..headers.addAll(headers);
      final response = await client.send(request).timeout(const Duration(seconds: 25));
      if (response.statusCode != 200 && response.statusCode != 206) {
        throw Exception('HTTP ${response.statusCode}');
      }

      final ct = response.headers['content-type'] ?? 'audio/mp4';
      final ext = ct.contains('mpeg') ? 'mp3' : 'm4a';
      final rawName = '${track.title} - ${track.artist}'
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '')
          .trim();
      final safeName = rawName.isEmpty ? 'spotizen_${track.id.hashCode}' : rawName;
      final outFile = File('${dir.path}${Platform.pathSeparator}$safeName.$ext');

      final sink = outFile.openWrite();
      final total = response.contentLength ?? 0;
      int received = 0;

      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          _progress[track.id] = (received / total).clamp(0.05, 0.99);
          notifyListeners();
        }
      }
      await sink.flush();
      await sink.close();

      _progress.remove(track.id);
      notifyListeners();
      return outFile.path;
    } catch (_) {
      _progress.remove(track.id);
      notifyListeners();
      return null;
    } finally {
      client.close();
    }
  }
}
