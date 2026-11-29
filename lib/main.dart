import 'dart:async';
import 'dart:ui';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'core/constants/app_constants.dart';
import 'core/services/api_client.dart';
import 'core/services/app_state.dart';
import 'core/services/audio_handler.dart';
import 'core/services/download_service.dart';
import 'core/services/local_music_service.dart';
import 'core/services/player_controller.dart';
import 'core/services/storage_service.dart';
import 'core/theme/spotizen_theme.dart';
import 'ui/shell/spotizen_shell.dart';
import 'ui/widgets/update_gate.dart';
import 'ui/widgets/spotizen_artwork.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    debugPrint('Spotizen UI error: ${details.exception}');
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Spotizen platform error: $error');
    return true;
  };

  final storage = StorageService();
  await storage.init();

  final downloads = DownloadService();
  await downloads.init();

  final localMusic = LocalMusicService();
  await localMusic.init();

  final api = ApiClient(storage: storage);

  SpotizenAudioHandler? audioHandler;
  try {
    audioHandler = await AudioService.init<SpotizenAudioHandler>(
      builder: SpotizenAudioHandler.new,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.spotizen.audio.channel',
        androidNotificationChannelName: 'Spotizen Playback',
        androidNotificationIcon: 'drawable/ic_notification',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
        androidShowNotificationBadge: false,
        notificationColor: Color(0xFFE50914),
      ),
    );
  } catch (_) {
    try {
      audioHandler = SpotizenAudioHandler();
    } catch (_) {}
  }

  final player = PlayerController(
    storage: storage,
    api: api,
    audioHandler: audioHandler,
    downloadService: downloads,
  );
  final appState = AppState(
    storage: storage,
    api: api,
    player: player,
    downloads: downloads,
    localMusic: localMusic,
  );

  runZonedGuarded(
    () => runApp(SpotizenApp(appState: appState)),
    (error, stack) => debugPrint('Spotizen async error: $error'),
  );
}

class SpotizenApp extends StatefulWidget {
  final AppState appState;
  const SpotizenApp({super.key, required this.appState});

  @override
  State<SpotizenApp> createState() => _SpotizenAppState();
}

class _SpotizenAppState extends State<SpotizenApp> {
  bool _showSplash = true;
  Timer? _splashTimer;

  @override
  void initState() {
    super.initState();
    _splashTimer = Timer(const Duration(milliseconds: 1000), () {
      if (mounted) setState(() => _showSplash = false);
    });
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final theme = SpotizenTheme.build(widget.appState.settings);
        final accent = widget.appState.settings.redAccent.color;
        return MaterialApp(
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          themeMode: ThemeMode.dark,
          darkTheme: theme,
          theme: theme,
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 450),
            switchInCurve: Curves.easeOutCubic,
            child: _showSplash
                ? _SpotizenSplashScreen(accent: accent)
                : UpdateGate(
                    appState: widget.appState,
                    child: SpotizenShell(appState: widget.appState),
                  ),
          ),
        );
      },
    );
  }
}

class _SpotizenSplashScreen extends StatefulWidget {
  final Color accent;
  const _SpotizenSplashScreen({required this.accent});

  @override
  State<_SpotizenSplashScreen> createState() => _SpotizenSplashScreenState();
}

class _SpotizenSplashScreenState extends State<_SpotizenSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();
    _scale = Tween<double>(begin: 0.78, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack),
    );
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF060608),
      body: Center(
        child: FadeTransition(
          opacity: _fade,
          child: ScaleTransition(
            scale: _scale,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: widget.accent.withValues(alpha: 0.35),
                        blurRadius: 36,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: SpotizenLogo(
                    size: 92,
                    showWordmark: false,
                    accent: widget.accent,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Spotizen',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: widget.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
