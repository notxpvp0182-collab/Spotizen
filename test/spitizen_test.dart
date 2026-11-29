import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spitizen/core/constants/app_constants.dart';
import 'package:spitizen/core/models/media_models.dart';
import 'package:spitizen/core/models/settings_models.dart';
import 'package:spitizen/core/services/api_client.dart';
import 'package:spitizen/core/services/app_state.dart';
import 'package:spitizen/core/services/download_service.dart';
import 'package:spitizen/core/services/local_music_service.dart';
import 'package:spitizen/core/services/player_controller.dart';
import 'package:spitizen/core/services/storage_service.dart';
import 'package:spitizen/core/theme/spitizen_theme.dart';
import 'package:spitizen/ui/widgets/spitizen_artwork.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('LavalinkConfig serialization never includes any password field', () {
    const cfg = LavalinkConfig(
      backendUrl: 'http://node1.nitrobd.cloud:6449',
      mode: LavalinkConfigMode.customHost,
      customHost: 'ms1.nexiohost.in',
      customPort: 8024,
      hasSavedPassword: true,
    );
    final json = cfg.toJson();
    expect(json.containsKey('password'), isFalse);
    final restored = LavalinkConfig.fromJson(json);
    expect(restored.customHost, 'ms1.nexiohost.in');
    expect(restored.customPort, 8024);
    expect(restored.hasSavedPassword, isTrue);
  });

  test('SpitizenTheme applies red accent & AMOLED pure black mode', () {
    const amoled = AppSettings(amoledMode: true, redAccent: RedAccentOption.spitizenRed);
    final theme = SpitizenTheme.build(amoled);
    expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
    expect(theme.colorScheme.primary, const Color(0xFFE50914));
  });

  test('Playlists, favorites, queue & recently played cap behave reliably', () async {
    final storage = StorageService();
    await storage.init();
    final api = ApiClient(storage: storage);
    final player = PlayerController(storage: storage, api: api);

    const t1 = Track(id: 't1', title: 'Scarlet Pulse', artist: 'Nova', duration: Duration(minutes: 3));
    const t2 = Track(id: 't2', title: 'Obsidian Beat', artist: 'Echo', duration: Duration(minutes: 4));

    await player.toggleFavorite(t1);
    expect(player.isFavorite('t1'), isTrue);
    await player.toggleFavorite(t1);
    expect(player.isFavorite('t1'), isFalse);

    final pl = await player.createPlaylist('Night Drive', initialTracks: [t1, t2]);
    expect(player.playlists.length, 1);
    await player.renamePlaylist(pl.id, 'Red Midnight');
    expect(player.findPlaylist(pl.id)?.name, 'Red Midnight');
    await player.reorderPlaylistTracks(pl.id, 0, 2);
    expect(player.findPlaylist(pl.id)?.tracks.first.id, 't2');

    player.addToQueue(t1);
    player.addToQueue(t2);
    expect(player.queue.length, 2);
    player.reorderQueue(0, 2);
    expect(player.queue.first.id, 't2');
    player.clearQueue(keepCurrent: false);
    expect(player.queue, isEmpty);

    final many = List.generate(
      AppConstants.maxRecentlyPlayed + 15,
      (i) => Track(id: 'trk-$i', title: 'Track $i', artist: 'Artist'),
    );
    await storage.saveRecentlyPlayed(many);
    expect(storage.loadRecentlyPlayed().length, AppConstants.maxRecentlyPlayed);

    player.dispose();
    api.dispose();
  });

  testWidgets('Spotizen branding, About developer & Library tab state work cleanly', (tester) async {
    final storage = StorageService();
    await storage.init();
    final downloads = DownloadService();
    final localMusic = LocalMusicService();
    final api = ApiClient(storage: storage);
    final player = PlayerController(storage: storage, api: api, downloadService: downloads);
    final appState = AppState(
      storage: storage,
      api: api,
      player: player,
      downloads: downloads,
      localMusic: localMusic,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: SpitizenTheme.build(appState.settings),
        home: const Scaffold(body: Center(child: SpitizenLogo())),
      ),
    );
    expect(find.text('Spotizen'), findsOneWidget);
    expect(AppConstants.developerName, 'Ahmed');

    appState.selectLibraryTab(3);
    expect(appState.libraryTabIndex, 3);

    appState.dispose();
    downloads.dispose();
    player.dispose();
    api.dispose();
  });
}
