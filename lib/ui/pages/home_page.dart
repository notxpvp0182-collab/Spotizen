import 'package:flutter/material.dart';
import '../../core/models/media_models.dart';
import '../../core/models/settings_models.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spitizen_theme.dart';
import '../widgets/media_card.dart';
import '../widgets/spitizen_artwork.dart';
import '../widgets/track_tile.dart';

class HomePage extends StatefulWidget {
  final AppState appState;
  const HomePage({super.key, required this.appState});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  HomeFeed _feed = const HomeFeed();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadHome();
  }

  Future<void> _loadHome({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.appState.api.fetchHome(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _feed = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final appState = widget.appState;
    final colors = SpitizenColors.fromSettings(appState.settings);
    final player = appState.player;
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 840;

    return RefreshIndicator(
      color: colors.accent,
      onRefresh: () => _loadHome(forceRefresh: true),
      child: ListView(
        padding: EdgeInsets.fromLTRB(isWide ? 24 : 16, 16, isWide ? 24 : 16, 120),
        children: [
          // Header
          Row(
            children: [
              if (!isWide) ...[
                SpitizenLogo(size: 28, showWordmark: false, accent: colors.accent),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  _greeting(),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              _LavalinkBadge(appState: appState),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: () => _loadHome(forceRefresh: true),
              ),
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => appState.selectNav(3),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Quick Access Grid (Spotify-style 2/3 col compact tiles)
          _QuickAccessGrid(appState: appState, quickPicks: _feed.quickPicks),
          const SizedBox(height: 24),

          if (_error != null && _feed.isEmpty)
            _BackendBanner(
              colors: colors,
              error: _error!,
              onRetry: () => _loadHome(forceRefresh: true),
              onOpenSettings: () => appState.selectNav(3),
            ),

          if (_loading && _feed.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 42),
              child: Center(child: CircularProgressIndicator()),
            ),

          // Recently Played
          if (player.recentlyPlayed.isNotEmpty) ...[
            _SectionTitle(
              title: 'Recently Played',
              onSeeAll: () => appState.openCollection(
                const CollectionRoute(
                  kind: CollectionKind.recentlyPlayed,
                  title: 'Recently Played',
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 222,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: player.recentlyPlayed.length.clamp(0, 12),
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (ctx, i) {
                  final track = player.recentlyPlayed[i];
                  return MediaCard(
                    title: track.title,
                    subtitle: track.artist,
                    artworkUrl: track.artworkUrl,
                    appState: appState,
                    onTap: () => playWithDataCheck(
                      ctx,
                      appState,
                      () => player.playTrack(track, contextQueue: player.recentlyPlayed),
                    ),
                    onPlay: () => playWithDataCheck(
                      ctx,
                      appState,
                      () => player.playTrack(track, contextQueue: player.recentlyPlayed),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Recommended Music
          if (_feed.recommended.isNotEmpty) ...[
            const _SectionTitle(title: 'Recommended Music'),
            const SizedBox(height: 10),
            SizedBox(
              height: 222,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _feed.recommended.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (ctx, i) {
                  final track = _feed.recommended[i];
                  return MediaCard(
                    title: track.title,
                    subtitle: track.artist,
                    artworkUrl: track.artworkUrl,
                    appState: appState,
                    onTap: () => playWithDataCheck(
                      ctx,
                      appState,
                      () => player.playTrack(track, contextQueue: _feed.recommended),
                    ),
                    onPlay: () => playWithDataCheck(
                      ctx,
                      appState,
                      () => player.playTrack(track, contextQueue: _feed.recommended),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Popular Songs
          if (_feed.popular.isNotEmpty) ...[
            const _SectionTitle(title: 'Popular Songs'),
            const SizedBox(height: 8),
            ...List.generate(
              _feed.popular.length.clamp(0, 8),
              (i) => TrackTile(
                track: _feed.popular[i],
                appState: appState,
                contextQueue: _feed.popular,
                indexNumber: i,
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Albums
          if (_feed.albums.isNotEmpty) ...[
            const _SectionTitle(title: 'Albums'),
            const SizedBox(height: 10),
            SizedBox(
              height: 222,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _feed.albums.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) {
                  final album = _feed.albums[i];
                  return MediaCard(
                    title: album.title,
                    subtitle: album.artist,
                    artworkUrl: album.artworkUrl,
                    appState: appState,
                    fallbackIcon: Icons.album_rounded,
                    onTap: () => appState.openCollection(
                      CollectionRoute(
                        kind: CollectionKind.album,
                        title: album.title,
                        id: album.id,
                        album: album,
                      ),
                    ),
                    onPlay: album.tracks.isEmpty
                        ? null
                        : () => playWithDataCheck(
                              context,
                              appState,
                              () => player.playTracks(album.tracks),
                            ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Artists
          if (_feed.artists.isNotEmpty) ...[
            const _SectionTitle(title: 'Artists'),
            const SizedBox(height: 10),
            SizedBox(
              height: 218,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _feed.artists.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) {
                  final artist = _feed.artists[i];
                  return MediaCard(
                    title: artist.name,
                    subtitle: 'Artist',
                    artworkUrl: artist.artworkUrl,
                    appState: appState,
                    circular: true,
                    fallbackIcon: Icons.person_rounded,
                    onTap: () => appState.openCollection(
                      CollectionRoute(
                        kind: CollectionKind.artist,
                        title: artist.name,
                        id: artist.id,
                        artist: artist,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Playlists (User + Curated)
          if (_feed.playlists.isNotEmpty || player.playlists.isNotEmpty) ...[
            const _SectionTitle(title: 'Playlists'),
            const SizedBox(height: 10),
            SizedBox(
              height: 222,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: player.playlists.length + _feed.playlists.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) {
                  final pl = i < player.playlists.length
                      ? player.playlists[i]
                      : _feed.playlists[i - player.playlists.length];
                  return MediaCard(
                    title: pl.name,
                    subtitle: '${pl.tracks.length} songs',
                    artworkUrl: pl.effectiveArtwork,
                    appState: appState,
                    fallbackIcon: Icons.queue_music_rounded,
                    onTap: () => appState.openCollection(
                      CollectionRoute(
                        kind: CollectionKind.playlist,
                        title: pl.name,
                        id: pl.id,
                        playlist: pl,
                      ),
                    ),
                    onPlay: pl.tracks.isEmpty
                        ? null
                        : () => playWithDataCheck(
                              context,
                              appState,
                              () => player.playTracks(pl.tracks),
                            ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickAccessGrid extends StatelessWidget {
  final AppState appState;
  final List<Track> quickPicks;

  const _QuickAccessGrid({required this.appState, required this.quickPicks});

  @override
  Widget build(BuildContext context) {
    final colors = SpitizenColors.fromSettings(appState.settings);
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1100 ? 3 : 2;

    final tiles = <_QuickTileData>[
      _QuickTileData(
        title: 'Favorites',
        subtitle: '${appState.player.favorites.length} songs',
        icon: Icons.favorite_rounded,
        onTap: () => appState.openCollection(
          const CollectionRoute(kind: CollectionKind.favorites, title: 'Favorites'),
        ),
      ),
      _QuickTileData(
        title: 'Recently Played',
        subtitle: '${appState.player.recentlyPlayed.length} tracks',
        icon: Icons.history_rounded,
        onTap: () => appState.openCollection(
          const CollectionRoute(kind: CollectionKind.recentlyPlayed, title: 'Recently Played'),
        ),
      ),
      ...appState.player.playlists.take(2).map(
            (pl) => _QuickTileData(
              title: pl.name,
              subtitle: '${pl.tracks.length} songs',
              artworkUrl: pl.effectiveArtwork,
              icon: Icons.queue_music_rounded,
              onTap: () => appState.openCollection(
                CollectionRoute(
                  kind: CollectionKind.playlist,
                  title: pl.name,
                  id: pl.id,
                  playlist: pl,
                ),
              ),
            ),
          ),
      ...quickPicks.take(2).map(
            (t) => _QuickTileData(
              title: t.title,
              subtitle: t.artist,
              artworkUrl: t.artworkUrl,
              icon: Icons.music_note_rounded,
              onTap: () => playWithDataCheck(
                context,
                appState,
                () => appState.player.playTrack(t, contextQueue: quickPicks),
              ),
            ),
          ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: tiles.length.clamp(0, 6),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: 60,
      ),
      itemBuilder: (_, index) {
        final item = tiles[index];
        return Material(
          color: colors.card,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: item.onTap,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.border, width: 0.6),
              ),
              child: Row(
                children: [
                  if (item.artworkUrl != null)
                    SpitizenArtwork(
                      url: item.artworkUrl,
                      size: 60,
                      borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
                      appState: appState,
                    )
                  else
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: colors.accent.withValues(alpha: 0.18),
                        borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
                      ),
                      child: Icon(item.icon, color: colors.accent),
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        Text(
                          item.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: colors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QuickTileData {
  final String title;
  final String subtitle;
  final String? artworkUrl;
  final IconData icon;
  final VoidCallback onTap;
  const _QuickTileData({
    required this.title,
    required this.subtitle,
    this.artworkUrl,
    required this.icon,
    required this.onTap,
  });
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final VoidCallback? onSeeAll;
  const _SectionTitle({required this.title, this.onSeeAll});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
        ),
        if (onSeeAll != null)
          TextButton(onPressed: onSeeAll, child: const Text('See all')),
      ],
    );
  }
}

class _LavalinkBadge extends StatelessWidget {
  final AppState appState;
  const _LavalinkBadge({required this.appState});

  @override
  Widget build(BuildContext context) {
    final health = appState.lavalinkHealth;
    final Color dotColor;
    switch (health.status) {
      case LavalinkConnectionStatus.connected:
        dotColor = const Color(0xFF22C55E);
      case LavalinkConnectionStatus.connecting:
        dotColor = const Color(0xFFF59E0B);
      case LavalinkConnectionStatus.failed:
        dotColor = const Color(0xFFEF4444);
      case LavalinkConnectionStatus.disconnected:
        dotColor = const Color(0xFF71717A);
    }

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => appState.selectNav(3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A21),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF2C2C36)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              health.latencyMs != null ? '${health.latencyMs} ms' : health.statusLabel,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackendBanner extends StatelessWidget {
  final SpitizenColors colors;
  final String error;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;

  const _BackendBanner({
    required this.colors,
    required this.error,
    required this.onRetry,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_off_rounded, color: colors.accent),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Connect Spitizen Backend & Lavalink',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '$error\nYour local Library, Playlists, and Favorites remain available offline. Configure your Spitizen Backend or custom Lavalink in Settings.',
            style: TextStyle(color: colors.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            children: [
              FilledButton.icon(
                onPressed: onOpenSettings,
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: const Text('Lavalink Settings'),
              ),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
