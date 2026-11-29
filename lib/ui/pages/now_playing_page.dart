import 'package:flutter/material.dart';
import '../../core/models/settings_models.dart';
import '../../core/services/app_state.dart';
import '../../core/services/player_controller.dart';
import '../../core/theme/spitizen_theme.dart';
import '../widgets/spitizen_artwork.dart';
import '../widgets/track_tile.dart';
import 'queue_sheet.dart';

Future<void> openNowPlayingPage(BuildContext context, AppState appState) {
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: appState.settings.animDuration,
      reverseTransitionDuration: appState.settings.animDuration,
      pageBuilder: (_, __, ___) => NowPlayingPage(appState: appState),
      transitionsBuilder: (_, anim, __, child) {
        if (appState.settings.animDuration == Duration.zero) return child;
        return SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.14), end: Offset.zero)
              .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: FadeTransition(opacity: anim, child: child),
        );
      },
    ),
  );
}

class NowPlayingPage extends StatefulWidget {
  final AppState appState;
  const NowPlayingPage({super.key, required this.appState});

  @override
  State<NowPlayingPage> createState() => _NowPlayingPageState();
}

class _NowPlayingPageState extends State<NowPlayingPage> {
  double? _draggingMs;

  String _fmt(Duration d) {
    final total = d.inSeconds.clamp(0, 86400);
    final m = total ~/ 60;
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final appState = widget.appState;

    return ListenableBuilder(
      listenable: Listenable.merge([appState, appState.player]),
      builder: (context, _) {
        final colors = SpitizenColors.fromSettings(appState.settings);
        final player = appState.player;
        final track = player.currentTrack;
        final size = MediaQuery.sizeOf(context);
        final isWide = size.width >= 820;

        if (track == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Now Playing')),
            body: Center(
              child: Text('No track selected', style: TextStyle(color: colors.textSecondary)),
            ),
          );
        }

        final isFav = player.isFavorite(track.id);
        final totalMs = player.duration.inMilliseconds > 0
            ? player.duration.inMilliseconds.toDouble()
            : 1.0;
        final currentMs = (_draggingMs ?? player.position.inMilliseconds.toDouble())
            .clamp(0.0, totalMs);
        final artSize = isWide
            ? (size.height * 0.44).clamp(240.0, 380.0)
            : (size.width - 56).clamp(220.0, 340.0);

        return Scaffold(
          backgroundColor: colors.background,
          body: Container(
            decoration: appState.settings.amoledMode || appState.settings.lowMemoryMode
                ? null
                : BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        colors.accent.withValues(alpha: 0.22),
                        colors.background,
                        colors.background,
                      ],
                      stops: const [0.0, 0.42, 1.0],
                    ),
                  ),
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    child: Column(
                      children: [
                        // Top Bar
                        Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
                              onPressed: () => Navigator.pop(context),
                            ),
                            Expanded(
                              child: Column(
                                children: [
                                  Text(
                                    'NOW PLAYING',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.4,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${track.sourceName.toUpperCase()} • ${player.activeQualityLabel}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: colors.accent,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (track.sourceName != 'local')
                              IconButton(
                                tooltip: 'Download Song',
                                icon: player.downloadService.isDownloading(track.id)
                                    ? SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          value: player.downloadService.progressFor(track.id),
                                          color: colors.accent,
                                        ),
                                      )
                                    : const Icon(Icons.download_rounded),
                                onPressed: player.downloadService.isDownloading(track.id)
                                    ? null
                                    : () async {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text('Downloading "${track.title}"...')),
                                        );
                                        final p = await player.downloadTrack(track);
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                p != null ? 'Downloaded to Local Library!' : 'Download failed',
                                              ),
                                            ),
                                          );
                                        }
                                      },
                              ),
                            IconButton(
                              tooltip: 'Add to Playlist',
                              icon: const Icon(Icons.playlist_add_rounded),
                              onPressed: () => showAddToPlaylistDialog(context, appState, track),
                            ),
                          ],
                        ),
                        const Spacer(),

                        // Large Artwork
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.6),
                                blurRadius: 28,
                                offset: const Offset(0, 14),
                              ),
                            ],
                          ),
                          child: SpitizenArtwork(
                            url: track.artworkUrl,
                            size: artSize,
                            borderRadius: BorderRadius.circular(18),
                            appState: appState,
                          ),
                        ),
                        const Spacer(),

                        // Title, Artist, Favorite
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    track.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  GestureDetector(
                                    onTap: () {
                                      Navigator.pop(context);
                                      appState.openCollection(
                                        CollectionRoute(
                                          kind: CollectionKind.artist,
                                          title: track.artist,
                                        ),
                                      );
                                    },
                                    child: Text(
                                      '${track.artist} • ${track.album}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                color: isFav ? colors.accent : colors.textSecondary,
                                size: 28,
                              ),
                              onPressed: () => player.toggleFavorite(track),
                            ),
                          ],
                        ),

                        if (player.playbackState == SpitizenPlaybackState.error &&
                            player.errorMessage != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              player.errorMessage!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.redAccent, fontSize: 12.5),
                            ),
                          ),
                        const SizedBox(height: 12),

                        // Progress Bar
                        Slider(
                          value: currentMs,
                          min: 0,
                          max: totalMs,
                          onChangeStart: (v) => setState(() => _draggingMs = v),
                          onChanged: (v) => setState(() => _draggingMs = v),
                          onChangeEnd: (v) {
                            setState(() => _draggingMs = null);
                            player.seek(Duration(milliseconds: v.round()));
                          },
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _fmt(Duration(milliseconds: currentMs.round())),
                                style: TextStyle(fontSize: 12, color: colors.textSecondary),
                              ),
                              if (player.isLoadingOrBuffering)
                                Text(
                                  player.playbackState == SpitizenPlaybackState.loading
                                      ? 'Loading...'
                                      : 'Buffering...',
                                  style: TextStyle(fontSize: 11.5, color: colors.accent),
                                ),
                              Text(
                                _fmt(player.duration),
                                style: TextStyle(fontSize: 12, color: colors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Primary + Secondary Controls
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton(
                              tooltip: 'Shuffle',
                              icon: Icon(
                                Icons.shuffle_rounded,
                                color: player.shuffleEnabled
                                    ? colors.accent
                                    : colors.textSecondary,
                              ),
                              onPressed: player.toggleShuffle,
                            ),
                            IconButton(
                              tooltip: 'Previous',
                              icon: const Icon(Icons.skip_previous_rounded, size: 36),
                              onPressed: player.previous,
                            ),
                            Container(
                              width: 66,
                              height: 66,
                              decoration: BoxDecoration(
                                color: colors.accent,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: colors.accent.withValues(alpha: 0.38),
                                    blurRadius: 18,
                                  ),
                                ],
                              ),
                              child: IconButton(
                                icon: player.isLoadingOrBuffering
                                    ? const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.6,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Icon(
                                        player.isPlaying
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 38,
                                      ),
                                onPressed: player.togglePlayPause,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Next',
                              icon: const Icon(Icons.skip_next_rounded, size: 36),
                              onPressed: player.next,
                            ),
                            IconButton(
                              tooltip: 'Repeat',
                              icon: Icon(
                                player.repeatMode == SpitizenRepeatMode.one
                                    ? Icons.repeat_one_rounded
                                    : Icons.repeat_rounded,
                                color: player.repeatMode == SpitizenRepeatMode.off
                                    ? colors.textSecondary
                                    : colors.accent,
                              ),
                              onPressed: player.cycleRepeatMode,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Bottom Row (Volume on Desktop + Queue)
                        Row(
                          children: [
                            if (isWide) ...[
                              IconButton(
                                icon: Icon(
                                  player.isMuted || player.volume == 0
                                      ? Icons.volume_off_rounded
                                      : Icons.volume_up_rounded,
                                  color: colors.textSecondary,
                                ),
                                onPressed: player.toggleMute,
                              ),
                              SizedBox(
                                width: 140,
                                child: Slider(
                                  value: player.volume,
                                  onChanged: player.setVolume,
                                ),
                              ),
                            ],
                            const Spacer(),
                            TextButton.icon(
                              onPressed: () => showQueueSheet(context, appState),
                              icon: const Icon(Icons.queue_music_rounded),
                              label: Text('Queue (${player.queue.length})'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
