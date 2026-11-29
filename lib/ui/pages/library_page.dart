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
  late int _selectedTab;

  static const _tabs = ['Playlists', 'Favorites', 'Recently Played', 'Albums', 'Artists'];

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.appState.libraryTabIndex;
  }

  @override
  void didUpdateWidget(covariant LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _selectedTab = widget.appState.libraryTabIndex;
  }

  @override
  Widget build(BuildContext context) {
    final appState = widget.appState;
    final colors = SpitizenColors.fromSettings(appState.settings);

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
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: List.generate(_tabs.length, (index) {
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(_tabs[index]),
                  selected: _selectedTab == index,
                  onSelected: (_) => setState(() => _selectedTab = index),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(child: _buildTabContent(colors)),
      ],
    );
  }

  Widget _buildTabContent(SpitizenColors colors) {
    final appState = widget.appState;
    final player = appState.player;

    switch (_selectedTab) {
      case 0: // Playlists
        final playlists = player.playlists;
        if (playlists.isEmpty) {
          return _EmptyLibraryState(
            icon: Icons.queue_music_rounded,
            title: 'No playlists yet',
            subtitle: 'Create local playlists anytime — no account required.',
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
            subtitle: 'Tap the heart icon on any track to save it locally.',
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
            subtitle: 'Your most recent 50 tracks will appear here automatically.',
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

      case 3: // Albums
        final albums = player.libraryAlbums;
        if (albums.isEmpty) {
          return const _EmptyLibraryState(
            icon: Icons.album_rounded,
            title: 'No saved albums yet',
            subtitle: 'Play or favorite songs to populate your local Albums library.',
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
            subtitle: 'Play or favorite tracks to browse your Artists here.',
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
              subtitle: Text('${art.topTracks.length} songs in library'),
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
