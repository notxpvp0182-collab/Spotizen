import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/media_models.dart';

class LocalMusicService extends ChangeNotifier {
  static const _kLocalCache = 'spotizen_local_tracks_v2';
  static const _permChannel = MethodChannel('com.spotizen/permissions');

  List<Track> _localTracks = [];
  bool _scanning = false;
  String? _statusMessage;

  List<Track> get localTracks => List.unmodifiable(_localTracks);
  bool get isScanning => _scanning;
  String? get statusMessage => _statusMessage;

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kLocalCache);
      if (raw != null) {
        _localTracks = (jsonDecode(raw) as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(Track.fromJson)
            .toList();
        notifyListeners();
      }
    } catch (_) {}
  }

  List<Track> searchLocal(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return _localTracks;
    return _localTracks.where((t) {
      return t.title.toLowerCase().contains(q) ||
          t.artist.toLowerCase().contains(q) ||
          t.album.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> scanLocalMusic() async {
    if (_scanning || kIsWeb) return;
    _scanning = true;
    _statusMessage = null;
    notifyListeners();

    try {
      if (Platform.isAndroid) {
        try {
          final granted = await _permChannel.invokeMethod<bool>('requestAudioPermission');
          if (granted == false) {
            _statusMessage = 'Audio storage permission required to detect local MP3/WAV files.';
            _scanning = false;
            notifyListeners();
            return;
          }
        } catch (_) {}
      }

      final roots = await _collectCandidateFolders();
      final rawResults = await Isolate.run(() => _scanFoldersInIsolate(roots));

      _localTracks = rawResults.map((m) {
        final path = m['path']!;
        return Track(
          id: 'local-${path.hashCode.abs()}',
          title: m['title']!,
          artist: m['artist']!,
          album: m['album']!,
          uri: Uri.file(path).toString(),
          sourceName: 'local',
          streamQuality: m['ext']!.toUpperCase(),
        );
      }).toList();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _kLocalCache,
        jsonEncode(_localTracks.take(500).map((t) => t.toJson()).toList()),
      );
    } catch (e) {
      _statusMessage = 'Scan error: ${e.toString().split('\n').first}';
    }

    _scanning = false;
    notifyListeners();
  }

  Future<List<String>> _collectCandidateFolders() async {
    final dirs = <String>[];
    if (Platform.isAndroid) {
      const base = '/storage/emulated/0';
      for (final sub in [
        'Music',
        'Download',
        'Downloads',
        'Audiobooks',
        'Recordings',
        'Podcasts',
        'Ringtones',
        'Snaptube/download/SnapTube Audio',
        'VidMate/download',
      ]) {
        final p = '$base/$sub';
        if (Directory(p).existsSync()) dirs.add(p);
      }
      try {
        final ext = await getExternalStorageDirectory();
        if (ext != null) dirs.add('${ext.path}/SpotizenDownloads');
      } catch (_) {}
    } else if (Platform.isWindows) {
      final home = Platform.environment['USERPROFILE'] ?? '';
      if (home.isNotEmpty) {
        for (final sub in ['Music', 'Downloads', 'Desktop']) {
          final p = '$home\\$sub';
          if (Directory(p).existsSync()) dirs.add(p);
        }
      }
      try {
        final docs = await getApplicationDocumentsDirectory();
        dirs.add('${docs.path}\\SpotizenDownloads');
      } catch (_) {}
    }
    return dirs.toSet().toList();
  }
}

List<Map<String, String>> _scanFoldersInIsolate(List<String> roots) {
  const validExts = {'.mp3', '.wav', '.m4a', '.aac', '.flac', '.ogg', '.opus'};
  const skipNames = {'android', 'dcim', 'pictures', 'movies', 'thumbnails', '.thumbnails', 'cache'};
  final seen = <String>{};
  final found = <Map<String, String>>[];

  void walk(Directory dir, int depth) {
    if (depth > 4 || found.length >= 1500) return;
    List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } catch (_) {
      return;
    }

    for (final entity in entries) {
      final path = entity.path;
      final name = path.split(Platform.pathSeparator).last;
      if (name.startsWith('.')) continue;

      if (entity is Directory) {
        if (skipNames.contains(name.toLowerCase())) continue;
        walk(entity, depth + 1);
      } else if (entity is File) {
        final dot = name.lastIndexOf('.');
        if (dot <= 0) continue;
        final ext = name.substring(dot).toLowerCase();
        if (!validExts.contains(ext)) continue;
        if (seen.contains(path)) continue;
        try {
          if (entity.lengthSync() < 8192) continue;
        } catch (_) {
          continue;
        }
        seen.add(path);

        final baseName = name.substring(0, dot).replaceAll('_', ' ').trim();
        String title = baseName;
        String artist = 'Local Audio';
        if (baseName.contains(' - ')) {
          final parts = baseName.split(' - ');
          if (parts.length >= 2) {
            artist = parts.first.trim();
            title = parts.sublist(1).join(' - ').trim();
          }
        }
        final folderName = dir.path.split(Platform.pathSeparator).last;
        found.add({
          'path': path,
          'title': title.isEmpty ? baseName : title,
          'artist': artist,
          'album': folderName.isEmpty ? 'Local Storage' : folderName,
          'ext': ext.substring(1),
        });
      }
    }
  }

  for (final root in roots) {
    final d = Directory(root);
    if (d.existsSync()) walk(d, 0);
  }

  found.sort((a, b) => a['title']!.toLowerCase().compareTo(b['title']!.toLowerCase()));
  return found;
}
