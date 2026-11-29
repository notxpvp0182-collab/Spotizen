import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_constants.dart';
import 'storage_service.dart';

class UpdateInfo {
  final String version;
  final String notes;
  final bool mandatory;
  final int sizeBytes;
  final String downloadPath;

  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.mandatory,
    required this.sizeBytes,
    required this.downloadPath,
  });

  String get sizeLabel {
    if (sizeBytes <= 0) return '';
    final mb = sizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(mb >= 10 ? 0 : 1)} MB';
  }
}

/// Checks the Spotizen backend for a newer release. The backend talks to the private
/// GitHub repo with its own token, so the app never holds any GitHub credentials.
class UpdateService {
  final StorageService storage;
  final http.Client _http = http.Client();

  UpdateService({required this.storage});

  bool get isSupported => Platform.isAndroid || Platform.isWindows;

  String get _platform => Platform.isWindows ? 'windows' : 'android';

  String get _baseUrl {
    final url = storage.loadLavalinkConfig().backendUrl.trim();
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  Future<UpdateInfo?> checkForUpdate() async {
    if (!isSupported) return null;
    try {
      final uri = Uri.parse('$_baseUrl/api/update/latest').replace(
        queryParameters: {'platform': _platform, 'current': AppConstants.version},
      );
      final res = await _http
          .get(uri, headers: const {'Accept': 'application/json', 'User-Agent': 'Spotizen/2.1.0'})
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (json['updateAvailable'] != true) return null;
      return UpdateInfo(
        version: (json['version'] ?? '').toString(),
        notes: (json['notes'] ?? '').toString(),
        mandatory: json['mandatory'] == true,
        sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
        downloadPath: (json['downloadPath'] ?? '/api/update/download/$_platform').toString(),
      );
    } catch (_) {
      return null;
    }
  }

  /// Windows: downloads the installer here (with progress) and starts it.
  /// Android: hands the download to the system browser, then the user taps Install.
  /// Returns an error message, or null when the update was started.
  Future<String?> startUpdate(UpdateInfo info, void Function(double progress) onProgress) async {
    final downloadUri = Uri.parse('$_baseUrl${info.downloadPath}');
    try {
      if (Platform.isWindows) {
        final file = File('${Directory.systemTemp.path}\\Spotizen-Setup-${info.version}.exe');
        final req = http.Request('GET', downloadUri);
        final res = await _http.send(req).timeout(const Duration(seconds: 30));
        if (res.statusCode != 200) return 'Download failed (HTTP ${res.statusCode})';
        final total = res.contentLength ?? info.sizeBytes;
        var received = 0;
        final sink = file.openWrite();
        try {
          await for (final chunk in res.stream) {
            sink.add(chunk);
            received += chunk.length;
            if (total > 0) onProgress((received / total).clamp(0.0, 1.0));
          }
        } finally {
          await sink.close();
        }
        onProgress(1.0);
        await Process.start(
          file.path,
          const ['/SILENT', '/CLOSEAPPLICATIONS', '/RESTARTAPPLICATIONS'],
          mode: ProcessStartMode.detached,
        );
        await Future<void>.delayed(const Duration(milliseconds: 400));
        exit(0);
      }
      final ok = await launchUrl(downloadUri, mode: LaunchMode.externalApplication);
      return ok ? null : 'Could not open the download link';
    } catch (e) {
      return 'Update failed. Check your internet and try again.';
    }
  }

  void dispose() => _http.close();
}
