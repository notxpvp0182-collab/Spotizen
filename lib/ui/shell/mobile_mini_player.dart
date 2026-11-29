import 'package:flutter/material.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spotizen_theme.dart';
import '../pages/now_playing_page.dart';
import '../widgets/spotizen_artwork.dart';

class MobileMiniPlayer extends StatelessWidget {
  final AppState appState;
  const MobileMiniPlayer({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    final player = appState.player;
    final track = player.currentTrack;
    if (track == null) return const SizedBox.shrink();

    final colors = SpotizenColors.fromSettings(appState.settings);
    final totalMs = player.duration.inMilliseconds;
    final progress = totalMs > 0
        ? (player.position.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final isFav = player.isFavorite(track.id);

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: Material(
        color: colors.elevated,
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openNowPlayingPage(context, appState),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                child: Row(
                  children: [
                    SpotizenArtwork(
                      url: track.artworkUrl,
                      size: 44,
                      appState: appState,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                          Text(
                            player.isLoadingOrBuffering ? 'Loading ${player.loadingPercent}% • ${track.artist}' : track.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: colors.textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: isFav ? colors.accent : colors.textSecondary,
                        size: 22,
                      ),
                      onPressed: () => player.toggleFavorite(track),
                    ),
                    IconButton(
                      icon: player.isLoadingOrBuffering
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.accent,
                              ),
                            )
                          : Icon(
                              player.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 28,
                              color: Colors.white,
                            ),
                      onPressed: player.togglePlayPause,
                    ),
                  ],
                ),
              ),
              LinearProgressIndicator(
                value: progress,
                minHeight: 2.5,
                backgroundColor: colors.border,
                valueColor: AlwaysStoppedAnimation<Color>(colors.accent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
