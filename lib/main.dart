import 'dart:ui';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'core/constants/app_constants.dart';
import 'core/services/api_client.dart';
import 'core/services/app_state.dart';
import 'core/services/audio_handler.dart';
import 'core/services/player_controller.dart';
import 'core/services/storage_service.dart';
import 'core/theme/spitizen_theme.dart';
import 'ui/shell/spitizen_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Spitizen unhandled platform error: $error');
    return true;
  };

  ErrorWidget.builder = (details) => Material(
        color: const Color(0xFF0A0A0C),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Spitizen recovered from a display error.\n${details.exceptionAsString().split('\n').first}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
          ),
        ),
      );

  final storage = StorageService();
  await storage.init();

  final api = ApiClient(storage: storage);

  SpitizenAudioHandler? audioHandler;
  try {
    audioHandler = await AudioService.init<SpitizenAudioHandler>(
      builder: SpitizenAudioHandler.new,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.spitizen.audio.channel',
        androidNotificationChannelName: 'Spitizen Playback',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
        androidShowNotificationBadge: false,
        notificationColor: Color(0xFFE50914),
      ),
    );
  } catch (e) {
    debugPrint('AudioService init fallback: $e');
    try {
      audioHandler = SpitizenAudioHandler();
    } catch (_) {}
  }

  final player = PlayerController(
    storage: storage,
    api: api,
    audioHandler: audioHandler,
  );
  final appState = AppState(
    storage: storage,
    api: api,
    player: player,
  );

  runApp(SpitizenApp(appState: appState));
}

class SpitizenApp extends StatelessWidget {
  final AppState appState;
  const SpitizenApp({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        return MaterialApp(
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          themeMode: ThemeMode.dark,
          darkTheme: SpitizenTheme.build(appState.settings),
          theme: SpitizenTheme.build(appState.settings),
          home: SpitizenShell(appState: appState),
        );
      },
    );
  }
}
