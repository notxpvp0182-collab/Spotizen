import 'package:flutter/material.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spitizen_theme.dart';
import '../widgets/spitizen_artwork.dart';

Future<void> showQueueSheet(BuildContext context, AppState appState) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.78,
      child: QueueSheetContent(appState: appState),
    ),
  );
}

class QueueSheetContent extends StatelessWidget {
  final AppState appState;
  const QueueSheetContent({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    final colors = SpitizenColors.fromSettings(appState.settings);

    return ListenableBuilder(
      listenable: appState.player,
      builder: (context, _) {
        final player = appState.player;
        final queue = player.queue;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Playback Queue',
                          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${queue.length} track${queue.length == 1 ? '' : 's'} • Drag to reorder',
                          style: TextStyle(fontSize: 12.5, color: colors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  if (queue.isNotEmpty) ...[
                    TextButton.icon(
                      onPressed: () => _saveQueueAsPlaylist(context),
                      icon: const Icon(Icons.playlist_add_rounded, size: 18),
                      label: const Text('Save'),
                    ),
                    TextButton(
                      onPressed: () => player.clearQueue(keepCurrent: true),
                      child: const Text('Clear'),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            if (queue.isEmpty)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.queue_music_rounded, size: 48, color: colors.textMuted),
                      const SizedBox(height: 10),
                      const Text('Queue is empty', style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(
                        'Play a track or add songs from Search & Library.',
                        style: TextStyle(color: colors.textSecondary),
                      ),
                    ],
                  ),
                ),
              )
            else
              Expanded(
                child: ReorderableListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                  itemCount: queue.length,
                  onReorder: player.reorderQueue,
                  itemBuilder: (_, index) {
                    final track = queue[index];
                    final isCurrent = index == player.currentIndex;
                    return Container(
                      key: ValueKey('${track.id}_$index'),
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? colors.accent.withValues(alpha: 0.14)
                            : colors.card,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isCurrent ? colors.accent.withValues(alpha: 0.45) : colors.border,
                          width: 0.7,
                        ),
                      ),
                      child: ListTile(
                        dense: true,
                        leading: SpitizenArtwork(
                          url: track.artworkUrl,
                          size: 44,
                          appState: appState,
                        ),
                        title: Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: isCurrent ? colors.accent : colors.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          isCurrent ? 'Now Playing • ${track.artist}' : track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: colors.textSecondary, fontSize: 12),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!isCurrent)
                              IconButton(
                                tooltip: 'Play Next',
                                icon: const Icon(Icons.playlist_play_rounded, size: 20),
                                onPressed: () {
                                  final target = (player.currentIndex + 1).clamp(0, queue.length);
                                  player.reorderQueue(index, target > index ? target : target);
                                },
                              ),
                            IconButton(
                              tooltip: 'Remove from Queue',
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () => player.removeFromQueue(index),
                            ),
                            ReorderableDragStartListener(
                              index: index,
                              child: Icon(Icons.drag_handle_rounded, color: colors.textMuted),
                            ),
                          ],
                        ),
                        onTap: () => player.jumpToQueueIndex(index),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _saveQueueAsPlaylist(BuildContext context) async {
    final ctrl = TextEditingController(text: 'Queue Mix');
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Queue as Playlist'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Playlist name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved != null && saved.isNotEmpty) {
      final pl = await appState.player.saveQueueAsPlaylist(saved);
      if (pl != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved queue as "${pl.name}"')),
        );
      }
    }
  }
}
