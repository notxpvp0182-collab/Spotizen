import 'package:flutter/material.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spotizen_theme.dart';
import '../widgets/spotizen_artwork.dart';

/// Right-side "Now Playing" panel for Windows/desktop (like Spotify):
/// big cover art, song name, artist, progress bar and playback controls.
class DesktopNowPlayingPanel extends StatefulWidget {
  final AppState appState;
  final VoidCallback onClose;
  const DesktopNowPlayingPanel({super.key, required this.appState, required this.onClose});

  @override
  State<DesktopNowPlayingPanel> createState() => _DesktopNowPlayingPanelState();
}

class _DesktopNowPlayingPanelState extends State<DesktopNowPlayingPanel> {
  double? _dragMs;

  String _fmt(Duration d) {
    final total = d.inSeconds.clamp(0, 86400);
    final m = total ~/ 60;
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final appState = widget.appState;
    final colors = SpotizenColors.fromSettings(appState.settings);
    final player = appState.player;
    final track = player.currentTrack;
    if (track == null) return const SizedBox.shrink();

    final totalMs = player.duration.inMilliseconds > 0 ? player.duration.inMilliseconds.toDouble() : 1.0;
    final currentMs = (_dragMs ?? player.position.inMilliseconds.toDouble()).clamp(0.0, totalMs);
    final isFav = player.isFavorite(track.id);

    return Container(
      width: 330,
      margin: const EdgeInsets.fromLTRB(0, 8, 8, 8),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
      decoration: BoxDecoration(
        color: colors.sidebar,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border, width: 0.7),
      ),
      child: SingleChildScrollView(
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Now Playing', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ),
              IconButton(
                tooltip: 'Close',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close_rounded, size: 20, color: colors.textSecondary),
                onPressed: widget.onClose,
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, box) {
              final side = box.maxWidth;
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                child: Container(
                  key: ValueKey(track.id),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: colors.accent.withValues(alpha: 0.18),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: SpotizenArtwork(
                    url: track.artworkUrl,
                    size: side,
                    appState: appState,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.15),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: colors.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: isFav ? 'Remove from Liked Songs' : 'Add to Liked Songs',
                icon: Icon(
                  isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  color: isFav ? colors.accent : colors.textSecondary,
                ),
                onPressed: () => player.toggleFavorite(track),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
              overlayShape: SliderComponentShape.noOverlay,
              activeTrackColor: colors.accent,
              inactiveTrackColor: colors.card,
              thumbColor: Colors.white,
            ),
            child: Slider(
              value: currentMs,
              max: totalMs,
              onChanged: (v) => setState(() => _dragMs = v),
              onChangeEnd: (v) {
                player.seek(Duration(milliseconds: v.round()));
                setState(() => _dragMs = null);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _fmt(Duration(milliseconds: currentMs.round())),
                  style: TextStyle(fontSize: 11.5, color: colors.textSecondary),
                ),
                Text(
                  _fmt(player.duration),
                  style: TextStyle(fontSize: 11.5, color: colors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                iconSize: 30,
                tooltip: 'Previous',
                icon: const Icon(Icons.skip_previous_rounded),
                onPressed: player.previous,
              ),
              const SizedBox(width: 10),
              Container(
                width: 54,
                height: 54,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: player.isLoadingOrBuffering
                    ? const Padding(
                        padding: EdgeInsets.all(15),
                        child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.black),
                      )
                    : IconButton(
                        iconSize: 32,
                        tooltip: player.isPlaying ? 'Pause' : 'Play',
                        color: Colors.black,
                        icon: Icon(player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                        onPressed: player.togglePlayPause,
                      ),
              ),
              const SizedBox(width: 10),
              IconButton(
                iconSize: 30,
                tooltip: 'Next',
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: player.next,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (player.errorMessage != null)
            Text(
              player.errorMessage!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: colors.accent),
            ),
        ],
      ),
      ),
    );
  }
}
