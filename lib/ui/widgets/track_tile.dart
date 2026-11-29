import 'package:flutter/material.dart';
import '../../core/models/media_models.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spotizen_theme.dart';
import 'spotizen_artwork.dart';

Future<void> playWithDataCheck(
  BuildContext context,
  AppState appState,
  Future<void> Function() action,
) async {
  if (appState.player.shouldShowMobileDataWarning()) {
    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Streaming on Mobile Data'),
        content: const Text('Mobile Data Alert is active. Stream now?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Stream')),
        ],
      ),
    );
    if (proceed != true) return;
  }
  await action();
}

Future<void> showAddToPlaylistDialog(
  BuildContext context,
  AppState appState,
  Track track,
) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      final playlists = appState.player.playlists;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Text(
                  'Add to Playlist',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: appState.settings.redAccent.color,
                  child: const Icon(Icons.add, color: Colors.white),
                ),
                title: const Text('Create New Playlist'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final created = await showCreatePlaylistDialog(
                    context,
                    appState,
                    initialTracks: [track],
                  );
                  if (created != null && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Added "${track.title}" to "${created.name}"')),
                    );
                  }
                },
              ),
              if (playlists.isNotEmpty)
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: playlists.length,
                    itemBuilder: (_, index) {
                      final pl = playlists[index];
                      return ListTile(
                        leading: SpotizenArtwork(
                          url: pl.effectiveArtwork,
                          size: 42,
                          appState: appState,
                          fallbackIcon: Icons.queue_music_rounded,
                        ),
                        title: Text(pl.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${pl.tracks.length} songs'),
                        onTap: () async {
                          await appState.player.addTrackToPlaylist(pl.id, track);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Added to "${pl.name}"')),
                            );
                          }
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

Future<PlaylistItem?> showCreatePlaylistDialog(
  BuildContext context,
  AppState appState, {
  List<Track> initialTracks = const [],
}) async {
  final nameCtrl = TextEditingController();
  final descCtrl = TextEditingController();
  final created = await showDialog<PlaylistItem>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('New Playlist'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameCtrl,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Playlist name'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: descCtrl,
            decoration: const InputDecoration(hintText: 'Description (optional)'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
          onPressed: () async {
            final name = nameCtrl.text.trim();
            if (name.isEmpty) return;
            final pl = await appState.player.createPlaylist(
              name,
              description: descCtrl.text,
              initialTracks: initialTracks,
            );
            if (ctx.mounted) Navigator.pop(ctx, pl);
          },
          child: const Text('Create'),
        ),
      ],
    ),
  );
  nameCtrl.dispose();
  descCtrl.dispose();
  return created;
}

class TrackTile extends StatelessWidget {
  final Track track;
  final AppState appState;
  final List<Track>? contextQueue;
  final int? indexNumber;
  final VoidCallback? onRemoveFromPlaylist;
  final VoidCallback? onDeleteDownload;

  const TrackTile({
    super.key,
    required this.track,
    required this.appState,
    this.contextQueue,
    this.indexNumber,
    this.onRemoveFromPlaylist,
    this.onDeleteDownload,
  });

  @override
  Widget build(BuildContext context) {
    final colors = SpotizenColors.fromSettings(appState.settings);
    final player = appState.player;
    final isCurrent = player.currentTrack?.id == track.id;
    final isFav = player.isFavorite(track.id);
    final isDl = appState.downloads.isDownloaded(track.id);
    final isDownloading = appState.downloads.isDownloading(track.id);
    final compact = appState.settings.compactMode;

    return Material(
      color: isCurrent ? colors.accent.withValues(alpha: 0.13) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => playWithDataCheck(
          context,
          appState,
          () => player.playTrack(track, contextQueue: contextQueue),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 10, vertical: compact ? 6 : 8),
          child: Row(
            children: [
              if (indexNumber != null) ...[
                SizedBox(
                  width: 26,
                  child: isCurrent && player.isPlaying
                      ? Icon(Icons.graphic_eq_rounded, size: 18, color: colors.accent)
                      : Text(
                          '${indexNumber! + 1}',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.textMuted, fontSize: 13),
                        ),
                ),
                const SizedBox(width: 8),
              ],
              SpotizenArtwork(
                url: track.artworkUrl,
                size: compact ? 42 : 48,
                appState: appState,
                fallbackIcon: track.sourceName == 'local'
                    ? Icons.audio_file_rounded
                    : Icons.music_note_rounded,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (isDl)
                          Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: Icon(Icons.download_done_rounded, size: 14, color: colors.accent),
                          ),
                        Expanded(
                          child: Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14.5,
                              color: isCurrent ? colors.accent : colors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${track.artist} • ${track.album}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: colors.textSecondary),
                    ),
                  ],
                ),
              ),
              if (isDownloading)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      value: appState.downloads.progressFor(track.id),
                      strokeWidth: 2.2,
                      color: colors.accent,
                    ),
                  ),
                )
              else if (track.duration > Duration.zero)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    track.formattedDuration,
                    style: TextStyle(fontSize: 12, color: colors.textMuted),
                  ),
                ),
              IconButton(
                tooltip: isFav ? 'Remove Favorite' : 'Favorite',
                icon: Icon(
                  isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  size: 20,
                  color: isFav ? colors.accent : colors.textSecondary,
                ),
                onPressed: () => player.toggleFavorite(track),
              ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert_rounded, size: 20, color: colors.textSecondary),
                color: colors.elevated,
                onSelected: (action) async {
                  switch (action) {
                    case 'play':
                      await playWithDataCheck(
                        context,
                        appState,
                        () => player.playTrack(track, contextQueue: contextQueue),
                      );
                    case 'next':
                      player.playNext(track);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Playing "${track.title}" next')),
                        );
                      }
                    case 'queue':
                      player.addToQueue(track);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Added "${track.title}" to queue')),
                        );
                      }
                    case 'playlist':
                      await showAddToPlaylistDialog(context, appState, track);
                    case 'download':
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Downloading "${track.title}"...')),
                        );
                      }
                      final saved = await appState.downloadSong(track);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              saved != null
                                  ? 'Downloaded "${track.title}" to Library → Downloads'
                                  : 'Download failed for "${track.title}"',
                            ),
                          ),
                        );
                      }
                    case 'delete_download':
                      onDeleteDownload?.call();
                    case 'favorite':
                      await player.toggleFavorite(track);
                    case 'artist':
                      appState.openCollection(
                        CollectionRoute(kind: CollectionKind.artist, title: track.artist),
                      );
                    case 'remove':
                      onRemoveFromPlaylist?.call();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'play', child: Text('Play')),
                  const PopupMenuItem(value: 'next', child: Text('Play Next')),
                  const PopupMenuItem(value: 'queue', child: Text('Add to Queue')),
                  const PopupMenuItem(value: 'playlist', child: Text('Add to Playlist')),
                  if (track.sourceName != 'local' && !isDl)
                    const PopupMenuItem(value: 'download', child: Text('Download Song')),
                  if (onDeleteDownload != null)
                    const PopupMenuItem(
                      value: 'delete_download',
                      child: Text('Delete Download', style: TextStyle(color: Colors.redAccent)),
                    ),
                  PopupMenuItem(value: 'favorite', child: Text(isFav ? 'Unfavorite' : 'Favorite')),
                  if (track.sourceName != 'local')
                    const PopupMenuItem(value: 'artist', child: Text('Go to Artist')),
                  if (onRemoveFromPlaylist != null)
                    const PopupMenuItem(
                      value: 'remove',
                      child: Text('Remove from Playlist', style: TextStyle(color: Colors.redAccent)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
