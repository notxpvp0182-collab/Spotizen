import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/media_models.dart';

class LocalMusicService {
  static const _audioExts = {'.mp3', '.wav', '.m4a', '.flac', '.ogg', '.aac', '.opus'};

  Future<bool> ensurePermission() async {
    if (kIsWeb) return false;
    if (!Platform.isAndroid) return true;
    try {
      final audioStatus = await Permission.audio.status;
      if (audioStatus.isGranted) return true;
      final reqAudio = await Permission.audio.request();
      if (reqAudio.isGranted) return true;

      final storageStatus = await Permission.storage.status;
      if (storageStatus.isGranted) return true;
      final reqStorage = await Permission.storage.request();
      return reqStorage.isGranted;
    } catch (_) {
      return false;
    }
  }

  Future<Directory> getSpotizenDownloadDir() async {
    if (!kIsWeb && Platform.isAndroid) {
      final publicDir = Directory('/storage/emulated/0/Download/Spotizen Downloads');
      try {
        if (!await publicDir.exists()) {
          await publicDir.create(recursive: true);
        }
        return publicDir;
      } catch (_) {}
    }
    if (!kIsWeb && Platform.isWindows) {
      final userHome = Platform.environment['USERPROFILE'];
      if (userHome != null && userHome.isNotEmpty) {
        final winDir = Directory('$userHome\\Music\\Spotizen');
        try {
          if (!await winDir.exists()) await winDir.create(recursive: true);
          return winDir;
        } catch (_) {}
      }
    }
    final appDoc = await getApplicationDocumentsDirectory();
    final fallback = Directory('${appDoc.path}${Platform.pathSeparator}SpotizenDownloads');
    if (!await fallback.exists()) {
      await fallback.create(recursive: true);
    }
    return fallback;
  }

  Future<List<Track>> scanLocalAudio({bool requestPermission = false}) async {
    if (kIsWeb) return [];
    if (Platform.isAndroid && requestPermission) {
      await ensurePermission();
    }

    final roots = <Directory>[];
    if (Platform.isAndroid) {
      for (final p in [
        '/storage/emulated/0/Download/Spotizen Downloads',
        '/storage/emulated/0/Music',
        '/storage/emulated/0/Download',
        '/storage/emulated/0/Audio',
        '/storage/emulated/0/Recordings',
      ]) {
        roots.add(Directory(p));
      }
    } else if (Platform.isWindows) {
      final home = Platform.environment['USERPROFILE'];
      if (home != null && home.isNotEmpty) {
        roots.add(Directory('$home\\Music'));
        roots.add(Directory('$home\\Downloads'));
      }
    }

    try {
      final appDir = await getSpotizenDownloadDir();
      roots.add(appDir);
    } catch (_) {}

    final seenPaths = <String>{};
    final tracks = <Track>[];

    for (final dir in roots) {
      try {
        if (!await dir.exists()) continue;
        await _walkDir(dir, seenPaths, tracks, depth: 0);
      } catch (_) {}
    }

    tracks.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return tracks;
  }

  Future<void> _walkDir(
    Directory dir,
    Set<String> seenPaths,
    List<Track> out, {
    required int depth,
  }) async {
    if (depth > 4 || out.length >= 600) return;
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (out.length >= 600) break;
        if (entity is Directory) {
          final base = entity.path.split(Platform.pathSeparator).last;
          if (base.startsWith('.') || base == 'Android') continue;
          await _walkDir(entity, seenPaths, out, depth: depth + 1);
        } else if (entity is File) {
          final path = entity.path;
          final lower = path.toLowerCase();
          final dot = lower.lastIndexOf('.');
          if (dot < 0) continue;
          final ext = lower.substring(dot);
          if (!_audioExts.contains(ext)) continue;
          if (!seenPaths.add(path)) continue;

          final fileName = path.split(Platform.pathSeparator).last;
          final rawName = fileName.substring(0, fileName.lastIndexOf('.')).trim();
          String title = rawName;
          String artist = 'Local Audio';
          if (rawName.contains(' - ')) {
            final parts = rawName.split(' - ');
            title = parts.first.trim();
            artist = parts.sublist(1).join(' - ').trim();
          }

          final parentFolder = entity.parent.path.split(Platform.pathSeparator).last;
          out.add(
            Track(
              id: 'local:${path.hashCode}',
              title: title.isEmpty ? fileName : title,
              artist: artist.isEmpty ? 'Local Audio' : artist,
              album: parentFolder.isEmpty ? 'Device Storage' : parentFolder,
              uri: path,
              sourceName: 'local',
              streamQuality: ext.replaceFirst('.', '').toUpperCase(),
            ),
          );
        }
      }
    } catch (_) {}
  }
}
