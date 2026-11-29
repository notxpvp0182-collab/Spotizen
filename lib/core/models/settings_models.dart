import 'package:flutter/material.dart';
import '../constants/app_constants.dart';

enum RedAccentOption {
  spotizenRed('Spotizen Red', Color(0xFFE50914)),
  crimson('Crimson', Color(0xFFDC2626)),
  ruby('Ruby', Color(0xFFE11D48)),
  scarlet('Scarlet', Color(0xFFEF4444));

  final String label;
  final Color color;
  const RedAccentOption(this.label, this.color);
}

enum AnimationLevel { full, subtle, off }

enum AudioQualityMode {
  auto('Auto', 'auto'),
  high('High Quality', 'high'),
  dataSaver('Data Saver', 'saver');

  final String label;
  final String apiValue;
  const AudioQualityMode(this.label, this.apiValue);
}

enum ImageQualityMode { auto, high, medium, low }

enum SpotizenRepeatMode { off, all, one }

enum LavalinkConfigMode { backendDefault, customUri, customHost }

enum LavalinkConnectionStatus { disconnected, connecting, connected, failed }

class LavalinkConfig {
  final String backendUrl;
  final LavalinkConfigMode mode;
  final String customUri;
  final String customHost;
  final int customPort;
  final bool customSecure;
  final bool hasSavedPassword; // Password itself is ONLY stored in FlutterSecureStorage

  const LavalinkConfig({
    this.backendUrl = AppConstants.defaultBackendUrl,
    this.mode = LavalinkConfigMode.backendDefault,
    this.customUri = '',
    this.customHost = AppConstants.defaultLavalinkHost,
    this.customPort = AppConstants.defaultLavalinkPort,
    this.customSecure = false,
    this.hasSavedPassword = false,
  });

  LavalinkConfig copyWith({
    String? backendUrl,
    LavalinkConfigMode? mode,
    String? customUri,
    String? customHost,
    int? customPort,
    bool? customSecure,
    bool? hasSavedPassword,
  }) {
    return LavalinkConfig(
      backendUrl: backendUrl ?? this.backendUrl,
      mode: mode ?? this.mode,
      customUri: customUri ?? this.customUri,
      customHost: customHost ?? this.customHost,
      customPort: customPort ?? this.customPort,
      customSecure: customSecure ?? this.customSecure,
      hasSavedPassword: hasSavedPassword ?? this.hasSavedPassword,
    );
  }

  factory LavalinkConfig.fromJson(Map<String, dynamic> json) {
    return LavalinkConfig(
      backendUrl: (json['backendUrl'] ?? AppConstants.defaultBackendUrl).toString(),
      mode: LavalinkConfigMode.values[(json['mode'] as num?)?.toInt().clamp(0, 2) ?? 0],
      customUri: (json['customUri'] ?? '').toString(),
      customHost: (json['customHost'] ?? AppConstants.defaultLavalinkHost).toString(),
      customPort: (json['customPort'] as num?)?.toInt() ?? AppConstants.defaultLavalinkPort,
      customSecure: json['customSecure'] as bool? ?? false,
      hasSavedPassword: json['hasSavedPassword'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'backendUrl': backendUrl,
        'mode': mode.index,
        'customUri': customUri,
        'customHost': customHost,
        'customPort': customPort,
        'customSecure': customSecure,
        'hasSavedPassword': hasSavedPassword,
      };
}

class LavalinkHealthResult {
  final LavalinkConnectionStatus status;
  final int? latencyMs;
  final String? version;
  final String message;
  final List<String> sources;

  const LavalinkHealthResult({
    this.status = LavalinkConnectionStatus.disconnected,
    this.latencyMs,
    this.version,
    this.message = 'Not tested yet',
    this.sources = const [],
  });

  String get statusLabel {
    switch (status) {
      case LavalinkConnectionStatus.connected:
        return 'Connected';
      case LavalinkConnectionStatus.connecting:
        return 'Connecting';
      case LavalinkConnectionStatus.disconnected:
        return 'Disconnected';
      case LavalinkConnectionStatus.failed:
        return 'Connection Failed';
    }
  }
}

class AppSettings {
  // Appearance
  final bool darkMode;
  final bool amoledMode;
  final RedAccentOption redAccent;
  final AnimationLevel animationLevel;
  final bool compactMode;

  // Playback
  final bool autoplay;
  final bool defaultShuffle;
  final SpotizenRepeatMode defaultRepeat;
  final int crossfadeSeconds;

  // Audio & Data Saver
  final AudioQualityMode audioQuality;
  final bool dataSaverEnabled;
  final bool wifiPreferred;
  final bool mobileDataWarning;

  // Storage
  final int cacheLimitMb;

  // Notifications
  final bool playbackNotification;
  final bool mediaControls;

  // Performance
  final bool lowMemoryMode;
  final bool reducedAnimations;
  final ImageQualityMode imageQuality;
  final bool discordRpcEnabled;
  final String discordClientId;

  const AppSettings({
    this.darkMode = true,
    this.amoledMode = false,
    this.redAccent = RedAccentOption.spotizenRed,
    this.animationLevel = AnimationLevel.full,
    this.compactMode = false,
    this.autoplay = true,
    this.defaultShuffle = false,
    this.defaultRepeat = SpotizenRepeatMode.off,
    this.crossfadeSeconds = 0,
    this.audioQuality = AudioQualityMode.auto,
    this.dataSaverEnabled = false,
    this.wifiPreferred = true,
    this.mobileDataWarning = false,
    this.cacheLimitMb = 250,
    this.playbackNotification = true,
    this.mediaControls = true,
    this.lowMemoryMode = false,
    this.reducedAnimations = false,
    this.imageQuality = ImageQualityMode.auto,
    this.discordRpcEnabled = true,
    this.discordClientId = '',
  });

  Duration get animDuration {
    if (reducedAnimations || animationLevel == AnimationLevel.off) {
      return Duration.zero;
    }
    if (animationLevel == AnimationLevel.subtle) {
      return const Duration(milliseconds: 120);
    }
    return const Duration(milliseconds: 220);
  }

  int get targetArtworkCachePx {
    if (lowMemoryMode || dataSaverEnabled || imageQuality == ImageQualityMode.low) {
      return 180;
    }
    if (imageQuality == ImageQualityMode.medium) return 320;
    if (imageQuality == ImageQualityMode.high) return 600;
    return 400;
  }

  AppSettings copyWith({
    bool? darkMode,
    bool? amoledMode,
    RedAccentOption? redAccent,
    AnimationLevel? animationLevel,
    bool? compactMode,
    bool? autoplay,
    bool? defaultShuffle,
    SpotizenRepeatMode? defaultRepeat,
    int? crossfadeSeconds,
    AudioQualityMode? audioQuality,
    bool? dataSaverEnabled,
    bool? wifiPreferred,
    bool? mobileDataWarning,
    int? cacheLimitMb,
    bool? playbackNotification,
    bool? mediaControls,
    bool? lowMemoryMode,
    bool? reducedAnimations,
    ImageQualityMode? imageQuality,
    bool? discordRpcEnabled,
    String? discordClientId,
  }) {
    return AppSettings(
      darkMode: darkMode ?? this.darkMode,
      amoledMode: amoledMode ?? this.amoledMode,
      redAccent: redAccent ?? this.redAccent,
      animationLevel: animationLevel ?? this.animationLevel,
      compactMode: compactMode ?? this.compactMode,
      autoplay: autoplay ?? this.autoplay,
      defaultShuffle: defaultShuffle ?? this.defaultShuffle,
      defaultRepeat: defaultRepeat ?? this.defaultRepeat,
      crossfadeSeconds: crossfadeSeconds ?? this.crossfadeSeconds,
      audioQuality: audioQuality ?? this.audioQuality,
      dataSaverEnabled: dataSaverEnabled ?? this.dataSaverEnabled,
      wifiPreferred: wifiPreferred ?? this.wifiPreferred,
      mobileDataWarning: mobileDataWarning ?? this.mobileDataWarning,
      cacheLimitMb: cacheLimitMb ?? this.cacheLimitMb,
      playbackNotification: playbackNotification ?? this.playbackNotification,
      mediaControls: mediaControls ?? this.mediaControls,
      lowMemoryMode: lowMemoryMode ?? this.lowMemoryMode,
      reducedAnimations: reducedAnimations ?? this.reducedAnimations,
      imageQuality: imageQuality ?? this.imageQuality,
      discordRpcEnabled: discordRpcEnabled ?? this.discordRpcEnabled,
      discordClientId: discordClientId ?? this.discordClientId,
    );
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      darkMode: json['darkMode'] as bool? ?? true,
      amoledMode: json['amoledMode'] as bool? ?? false,
      redAccent: RedAccentOption.values[(json['redAccent'] as num?)?.toInt().clamp(0, 3) ?? 0],
      animationLevel:
          AnimationLevel.values[(json['animationLevel'] as num?)?.toInt().clamp(0, 2) ?? 1],
      compactMode: json['compactMode'] as bool? ?? false,
      autoplay: json['autoplay'] as bool? ?? true,
      defaultShuffle: json['defaultShuffle'] as bool? ?? false,
      defaultRepeat: SpotizenRepeatMode.values[(json['defaultRepeat'] as num?)?.toInt().clamp(0, 2) ?? 0],
      crossfadeSeconds: (json['crossfadeSeconds'] as num?)?.toInt().clamp(0, 12) ?? 0,
      audioQuality:
          AudioQualityMode.values[(json['audioQuality'] as num?)?.toInt().clamp(0, 2) ?? 0],
      dataSaverEnabled: json['dataSaverEnabled'] as bool? ?? false,
      wifiPreferred: json['wifiPreferred'] as bool? ?? true,
      mobileDataWarning: json['mobileDataWarning'] as bool? ?? false,
      cacheLimitMb: (json['cacheLimitMb'] as num?)?.toInt().clamp(50, 4096) ?? 250,
      playbackNotification: json['playbackNotification'] as bool? ?? true,
      mediaControls: json['mediaControls'] as bool? ?? true,
      lowMemoryMode: json['lowMemoryMode'] as bool? ?? false,
      reducedAnimations: json['reducedAnimations'] as bool? ?? false,
      imageQuality:
          ImageQualityMode.values[(json['imageQuality'] as num?)?.toInt().clamp(0, 3) ?? 0],
      discordRpcEnabled: json['discordRpcEnabled'] as bool? ?? true,
      discordClientId: (json['discordClientId'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'darkMode': darkMode,
        'amoledMode': amoledMode,
        'redAccent': redAccent.index,
        'animationLevel': animationLevel.index,
        'compactMode': compactMode,
        'autoplay': autoplay,
        'defaultShuffle': defaultShuffle,
        'defaultRepeat': defaultRepeat.index,
        'crossfadeSeconds': crossfadeSeconds,
        'audioQuality': audioQuality.index,
        'dataSaverEnabled': dataSaverEnabled,
        'wifiPreferred': wifiPreferred,
        'mobileDataWarning': mobileDataWarning,
        'cacheLimitMb': cacheLimitMb,
        'playbackNotification': playbackNotification,
        'mediaControls': mediaControls,
        'lowMemoryMode': lowMemoryMode,
        'reducedAnimations': reducedAnimations,
        'imageQuality': imageQuality.index,
        'discordRpcEnabled': discordRpcEnabled,
        'discordClientId': discordClientId,
      };
}
