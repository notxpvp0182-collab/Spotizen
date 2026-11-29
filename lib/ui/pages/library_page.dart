import 'package:flutter/material.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spotizen_theme.dart';
import '../widgets/spotizen_artwork.dart';
import '../widgets/track_tile.dart';

class LibraryPage extends StatefulWidget {
  final AppState appState;
  const LibraryPage({super.key, required this.appState});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final TextEditingController _localSearchCtrl = TextEditingController();
  final TextEditingController _downloadSearchCtrl = TextEditingController();

  static const _tabs = [
    'Playlists',
    'Downloads',
    'Local',
    'Favorites',
    'Recently Played',
    'Albums',
    'Artists',
  ];

  @override
  void dispose() {
    _localSearchCtrl.dispose();
    _downloadSearchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = widget.appState;
    final colors = SpotizenColors.fromSettings(appState.settings);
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
              if (selectedTab == 2)
                FilledButton.tonalIcon(
                  onPressed: appState.localMusic.isScanning
                      ? null
                      : () => appState.localMusic.scanLocalMusic(),
                  icon: appState.localMusic.isScanning
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(appState.localMusic.isScanning ? 'Scanning' : 'Scan'),
                )
              else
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
              final active = selectedTab == index;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(_tabs[index]),
                  selected: active,
                  onSelected: (_) {
                    appState.selectLibraryTab(index);
                    if (index == 2 &&
                        appState.localMusic.localTracks.isEmpty &&
                        !appState.localMusic.isScanning) {
                      appState.localMusic.scanLocalMusic();
                    }
                  },
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: KeyedSubtree(
              key: ValueKey('lib_tab_$selectedTab'),
              child: _buildTabContent(selectedTab, colors),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTabContent(int tab, SpotizenColors colors) {
    final appState = widget.appState;
    final player = appState.player;

    switch (tab) {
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
              leading: SpotizenArtwork(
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
                    : () => playWithDataCheck(context, appState, () => player.playTracks(pl.tracks)),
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

      case 1: // Downloads
        final q = _downloadSearchCtrl.text.trim().toLowerCase();
        final allDl = appState.downloads.downloads;
        final filteredDl = q.isEmpty
            ? allDl
            : allDl
                .where((t) =>
                    t.title.toLowerCase().contains(q) || t.artist.toLowerCase().contains(q))
                .toList();

        return Column(
          children: [
            if (allDl.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  controller: _downloadSearchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search ${allDl.length} downloaded songs...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _downloadSearchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _downloadSearchCtrl.clear();
                              setState(() {});
                            },
                          ),
                  ),
                ),
              ),
            Expanded(
              child: filteredDl.isEmpty
                  ? _EmptyLibraryState(
                      icon: Icons.download_for_offline_outlined,
                      title: allDl.isEmpty ? 'No downloaded songs yet' : 'No matching downloads',
                      subtitle: allDl.isEmpty
                          ? 'Tap the 3-dot menu on any song and choose Download Song to listen offline.'
                          : 'Try a different keyword.',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
                      itemCount: filteredDl.length,
                      itemBuilder: (_, i) => TrackTile(
                        track: filteredDl[i],
                        appState: appState,
                        contextQueue: filteredDl,
                        indexNumber: i,
                        onDeleteDownload: () => appState.downloads.deleteDownload(filteredDl[i].id),
                      ),
                    ),
            ),
          ],
        );

      case 2: // Local MP3/WAV/M4A Audio Files with Instant Search
        final local = appState.localMusic;
        final filteredLocal = local.searchLocal(_localSearchCtrl.text);

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _localSearchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search local MP3, WAV, M4A (${local.localTracks.length})...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _localSearchCtrl.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _localSearchCtrl.clear();
                            setState(() {});
                          },
                        ),
                ),
              ),
            ),
            if (local.statusMessage != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Text(local.statusMessage!, style: const TextStyle(color: Colors.redAccent)),
              ),
            Expanded(
              child: local.isScanning && local.localTracks.isEmpty
                  ? Center(child: CircularProgressIndicator(color: colors.accent))
                  : filteredLocal.isEmpty
                      ? _EmptyLibraryState(
                          icon: Icons.folder_open_rounded,
                          title: local.localTracks.isEmpty
                              ? 'No local audio found'
                              : 'No matching local tracks',
                          subtitle: local.localTracks.isEmpty
                              ? 'Tap Scan to detect MP3, WAV, M4A & FLAC files on your device.'
                              : 'Try another search term.',
                          actionLabel: local.localTracks.isEmpty ? 'Scan Device' : null,
                          onAction: local.localTracks.isEmpty
                              ? () => local.scanLocalMusic()
                              : null,
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
                          itemCount: filteredLocal.length,
                          itemBuilder: (_, i) => TrackTile(
                            track: filteredLocal[i],
                            appState: appState,
                            contextQueue: filteredLocal,
                            indexNumber: i,
                          ),
                        ),
            ),
          ],
        );

      case 3: // Favorites
        if (player.favorites.isEmpty) {
          return const _EmptyLibraryState(
            icon: Icons.favorite_border_rounded,
            title: 'No favorite songs yet',
            subtitle: 'Tap the heart icon on any song to save it here.',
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

      case 4: // Recently Played
        if (player.recentlyPlayed.isEmpty) {
          return const _EmptyLibraryState(
            icon: Icons.history_rounded,
            title: 'Nothing played yet',
            subtitle: 'Your most recent 50 tracks appear here automatically.',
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

      case 5: // Albums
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
              leading: SpotizenArtwork(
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
              leading: SpotizenArtwork(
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
