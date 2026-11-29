import 'package:flutter/material.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spitizen_theme.dart';
import '../widgets/spitizen_artwork.dart';
import '../widgets/track_tile.dart';

class LibraryPage extends StatefulWidget {
  final AppState appState;
  const LibraryPage({super.key, required this.appState});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  static const _tabs = ['Playlists', 'Favorites', 'Recently Played', 'Local', 'Albums', 'Artists'];

  @override
  Widget build(BuildContext context) {
    final appState = widget.appState;
    final colors = SpitizenColors.fromSettings(appState.settings);
    final selectedTab = appState.libraryTabIndex.clamp(0, _tabs.length - 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Your Library',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                ),
              ),
              FilledButton.icon(
                onPressed: () => showCreatePlaylistDialog(context, appState),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New Playlist'),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _tabs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, index) {
              final active = selectedTab == index;
              return GestureDetector(
                onTap: () {
                  appState.setLibraryTab(index);
                  if (index == 3 && appState.player.localTracks.isEmpty) {
                    appState.player.scanLocalMusic(requestPermission: true);
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: active ? colors.accent : colors.elevated,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: active ? colors.accent : colors.border, width: 0.7),
                  ),
                  child: Text(
                    _tabs[index],
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? Colors.white : colors.textPrimary,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(begin: const Offset(0.04, 0), end: Offset.zero)
                    .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey('lib_tab_$selectedTab'),
              child: _buildTabContent(selectedTab, colors),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTabContent(int tabIndex, SpitizenColors colors) {
    final appState = widget.appState;
    final player = appState.player;

    switch (tabIndex) {
      case 0: // Playlists
        final playlists = player.playlists;
        if (playlists.isEmpty) {
          return _EmptyLibraryState(
            icon: Icons.queue_music_rounded,
            title: 'No playlists yet',
            subtitle: 'Create playlists and add online or local songs.',
            actionLabel: 'Create Playlist',
            onAction: () => showCreatePlaylistDialog(context, appState),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
          itemCount: playlists.length,
          itemBuilder: (_, i) {
            final pl = playlists[i];
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              leading: SpitizenArtwork(
                url: pl.effectiveArtwork,
                size: 52,
                appState: appState,
                fallbackIcon: Icons.queue_music_rounded,
              ),
              title: Text(pl.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${pl.tracks.length} songs', style: TextStyle(color: colors.textSecondary)),
              trailing: IconButton(
                icon: Icon(Icons.play_circle_fill_rounded, color: colors.accent, size: 34),
                onPressed: pl.tracks.isEmpty
                    ? null
                    : () => playWithDataCheck(
                          context,
                          appState,
                          () => player.playTracks(pl.tracks),
                        ),
              ),
              onTap: () => appState.openCollection(
                CollectionRoute(
                  kind: CollectionKind.playlist,
                  title: pl.name,
                  id: pl.id,
                  playlist: pl,
                ),
              ),
            );
          },
        );

      case 1: // Favorites
        if (player.favorites.isEmpty) {
          return const _EmptyLibraryState(
            icon: Icons.favorite_border_rounded,
            title: 'No favorite songs yet',
            subtitle: 'Tap the heart icon on any track to save it here.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
          itemCount: player.favorites.length,
          itemBuilder: (_, i) => TrackTile(
            track: player.favorites[i],
            appState: appState,
            contextQueue: player.favorites,
            indexNumber: i,
          ),
        );

      case 2: // Recently Played
        if (player.recentlyPlayed.isEmpty) {
          return const _EmptyLibraryState(
            icon: Icons.history_rounded,
            title: 'Nothing played yet',
            subtitle: 'Tracks you play appear here automatically.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
          itemCount: player.recentlyPlayed.length,
          itemBuilder: (_, i) => TrackTile(
            track: player.recentlyPlayed[i],
            appState: appState,
            contextQueue: player.recentlyPlayed,
            indexNumber: i,
          ),
        );

      case 3: // Local Audio (MP3, WAV, M4A, FLAC, OGG, AAC + Downloads)
        final locals = player.localTracks;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${locals.length} local audio file${locals.length == 1 ? '' : 's'}',
                      style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (locals.isNotEmpty)
                    IconButton(
                      tooltip: 'Shuffle Local',
                      icon: Icon(Icons.shuffle_rounded, color: colors.accent),
                      onPressed: () => player.playTracks(locals, shuffle: true),
                    ),
                  FilledButton.tonalIcon(
                    onPressed: player.isScanningLocal
                        ? null
                        : () => player.scanLocalMusic(requestPermission: true),
                    icon: player.isScanningLocal
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Scan Device'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: locals.isEmpty
                  ? _EmptyLibraryState(
                      icon: Icons.folder_open_rounded,
                      title: 'No local MP3 / WAV files found',
                      subtitle: 'Tap Scan Device to import local songs and downloaded tracks.',
                      actionLabel: 'Scan Device',
                      onAction: () => player.scanLocalMusic(requestPermission: true),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
                      itemCount: locals.length,
                      itemBuilder: (_, i) => TrackTile(
                        track: locals[i],
                        appState: appState,
                        contextQueue: locals,
                        indexNumber: i,
                      ),
                    ),
            ),
          ],
        );

      case 4: // Albums
        final albums = player.libraryAlbums;
        if (albums.isEmpty) {
          return const _EmptyLibraryState(
            icon: Icons.album_rounded,
            title: 'No albums yet',
            subtitle: 'Play or favorite songs to populate your Albums.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
          itemCount: albums.length,
          itemBuilder: (_, i) {
            final alb = albums[i];
            return ListTile(
              leading: SpitizenArtwork(
                url: alb.artworkUrl,
                size: 52,
                appState: appState,
                fallbackIcon: Icons.album_rounded,
              ),
              title: Text(alb.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${alb.artist} • ${alb.trackCount} songs'),
              onTap: () => appState.openCollection(
                CollectionRoute(kind: CollectionKind.album, title: alb.title, id: alb.id, album: alb),
              ),
            );
          },
        );

      default: // Artists
        final artists = player.libraryArtists;
        if (artists.isEmpty) {
          return const _EmptyLibraryState(
            icon: Icons.person_rounded,
            title: 'No artists yet',
            subtitle: 'Play or favorite tracks to browse your Artists.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
          itemCount: artists.length,
          itemBuilder: (_, i) {
            final art = artists[i];
            return ListTile(
              leading: SpitizenArtwork(
                url: art.artworkUrl,
                size: 52,
                circular: true,
                appState: appState,
                fallbackIcon: Icons.person_rounded,
              ),
              title: Text(art.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${art.topTracks.length} songs'),
              onTap: () => appState.openCollection(
                CollectionRoute(kind: CollectionKind.artist, title: art.name, id: art.id, artist: art),
              ),
            );
          },
        );
    }
  }
}

class _EmptyLibraryState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _EmptyLibraryState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: const Color(0xFF71717A)),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFA1A1AA)),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
