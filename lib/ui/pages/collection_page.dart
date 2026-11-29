import 'package:flutter/material.dart';
import '../../core/models/media_models.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spitizen_theme.dart';
import '../widgets/spitizen_artwork.dart';
import '../widgets/track_tile.dart';

class CollectionPage extends StatefulWidget {
  final AppState appState;
  final CollectionRoute route;
  const CollectionPage({super.key, required this.appState, required this.route});

  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  List<Track> _remoteTracks = [];
  String? _remoteArtwork;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _hydrateIfNeeded();
  }

  Future<void> _hydrateIfNeeded() async {
    final r = widget.route;
    if (r.kind == CollectionKind.artist && (r.artist == null || r.artist!.topTracks.isEmpty)) {
      setState(() => _loading = true);
      try {
        final fetched = await widget.appState.api.fetchArtist(r.title);
        if (!mounted) return;
        setState(() {
          _remoteTracks = fetched.topTracks;
          _remoteArtwork = fetched.artworkUrl;
          _loading = false;
        });
      } catch (_) {
        if (mounted) setState(() => _loading = false);
      }
    } else if (r.kind == CollectionKind.album && (r.album == null || r.album!.tracks.isEmpty)) {
      setState(() => _loading = true);
      try {
        final fetched = await widget.appState.api.fetchAlbum(
          r.id ?? r.title,
          title: r.title,
          artist: r.album?.artist,
        );
        if (!mounted) return;
        setState(() {
          _remoteTracks = fetched.tracks;
          _remoteArtwork = fetched.artworkUrl;
          _loading = false;
        });
      } catch (_) {
        if (mounted) setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = widget.appState;
    final colors = SpitizenColors.fromSettings(appState.settings);
    final route = widget.route;

    PlaylistItem? userPlaylist;
    if (route.kind == CollectionKind.playlist && route.id != null) {
      userPlaylist = appState.player.findPlaylist(route.id!);
    }

    final List<Track> tracks;
    final String title;
    final String subtitle;
    final String? artwork;
    final bool isCircular = route.kind == CollectionKind.artist;

    switch (route.kind) {
      case CollectionKind.favorites:
        tracks = appState.player.favorites;
        title = 'Favorites';
        subtitle = '${tracks.length} favorite songs';
        artwork = tracks.isNotEmpty ? tracks.first.artworkUrl : null;
      case CollectionKind.recentlyPlayed:
        tracks = appState.player.recentlyPlayed;
        title = 'Recently Played';
        subtitle = '${tracks.length} recently played tracks';
        artwork = tracks.isNotEmpty ? tracks.first.artworkUrl : null;
      case CollectionKind.playlist:
        final pl = userPlaylist ?? route.playlist;
        tracks = pl?.tracks ?? const [];
        title = pl?.name ?? route.title;
        subtitle = (pl?.description.isNotEmpty == true)
            ? '${pl!.description} • ${tracks.length} songs'
            : '${tracks.length} songs';
        artwork = pl?.effectiveArtwork;
      case CollectionKind.album:
        tracks = (route.album?.tracks.isNotEmpty == true) ? route.album!.tracks : _remoteTracks;
        title = route.album?.title ?? route.title;
        subtitle = '${route.album?.artist ?? 'Album'} • ${tracks.length} songs';
        artwork = route.album?.artworkUrl ?? _remoteArtwork;
      case CollectionKind.artist:
        tracks = (route.artist?.topTracks.isNotEmpty == true)
            ? route.artist!.topTracks
            : _remoteTracks;
        title = route.artist?.name ?? route.title;
        subtitle = 'Artist • ${tracks.length} tracks';
        artwork = route.artist?.artworkUrl ?? _remoteArtwork;
    }

    final isEditablePlaylist = userPlaylist != null && userPlaylist.isUserCreated;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 16, 8),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: appState.closeCollection,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              if (isEditablePlaylist) ...[
                IconButton(
                  tooltip: 'Rename Playlist',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _renamePlaylist(context, userPlaylist!),
                ),
                IconButton(
                  tooltip: 'Delete Playlist',
                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                  onPressed: () => _deletePlaylist(context, userPlaylist!),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
            children: [
              // Hero Header
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SpitizenArtwork(
                    url: artwork,
                    size: 132,
                    circular: isCircular,
                    appState: appState,
                    fallbackIcon: route.kind == CollectionKind.favorites
                        ? Icons.favorite_rounded
                        : Icons.album_rounded,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          route.kind.name.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                            color: colors.accent,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        Text(subtitle, style: TextStyle(color: colors.textSecondary)),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: tracks.isEmpty
                                  ? null
                                  : () => playWithDataCheck(
                                        context,
                                        appState,
                                        () => appState.player.playTracks(tracks),
                                      ),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text('Play'),
                            ),
                            OutlinedButton.icon(
                              onPressed: tracks.isEmpty
                                  ? null
                                  : () => playWithDataCheck(
                                        context,
                                        appState,
                                        () => appState.player.playTracks(tracks, shuffle: true),
                                      ),
                              icon: const Icon(Icons.shuffle_rounded),
                              label: const Text('Shuffle'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (tracks.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text('No songs here yet.', style: TextStyle(color: colors.textSecondary)),
                  ),
                )
              else if (isEditablePlaylist)
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: tracks.length,
                  onReorder: (oldIndex, newIndex) =>
                      appState.player.reorderPlaylistTracks(userPlaylist!.id, oldIndex, newIndex),
                  itemBuilder: (_, index) {
                    final track = tracks[index];
                    return Container(
                      key: ValueKey('${track.id}_$index'),
                      child: TrackTile(
                        track: track,
                        appState: appState,
                        contextQueue: tracks,
                        indexNumber: index,
                        onRemoveFromPlaylist: () =>
                            appState.player.removeTrackFromPlaylist(userPlaylist!.id, index),
                      ),
                    );
                  },
                )
              else
                ...List.generate(
                  tracks.length,
                  (i) => TrackTile(
                    track: tracks[i],
                    appState: appState,
                    contextQueue: tracks,
                    indexNumber: i,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _renamePlaylist(BuildContext context, PlaylistItem pl) async {
    final ctrl = TextEditingController(text: pl.name);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Playlist'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              await widget.appState.player.renamePlaylist(pl.id, ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  Future<void> _deletePlaylist(BuildContext context, PlaylistItem pl) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Playlist?'),
        content: Text('Delete "${pl.name}" permanently from this device?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.appState.player.deletePlaylist(pl.id);
      widget.appState.closeCollection();
    }
  }
}
