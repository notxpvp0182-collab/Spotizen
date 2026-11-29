import 'package:flutter/material.dart';
import '../../core/models/settings_models.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spotizen_theme.dart';
import '../pages/now_playing_page.dart';
import '../pages/queue_sheet.dart';
import '../widgets/spotizen_artwork.dart';

class DesktopBottomPlayer extends StatefulWidget {
  final AppState appState;
  const DesktopBottomPlayer({super.key, required this.appState});

  @override
  State<DesktopBottomPlayer> createState() => _DesktopBottomPlayerState();
}

class _DesktopBottomPlayerState extends State<DesktopBottomPlayer> {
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

    final totalMs = player.duration.inMilliseconds > 0
        ? player.duration.inMilliseconds.toDouble()
        : 1.0;
    final currentMs = (_dragMs ?? player.position.inMilliseconds.toDouble())
        .clamp(0.0, totalMs);

    return Container(
      height: 86,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: colors.sidebar,
        border: Border(top: BorderSide(color: colors.border, width: 0.8)),
      ),
      child: Row(
        children: [
          // Left: Track Info
          Expanded(
            flex: 3,
            child: track == null
                ? Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: colors.card,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Icons.music_note_rounded, color: colors.textMuted),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Ready to play on Spotizen',
                        style: TextStyle(color: colors.textSecondary, fontSize: 13),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      GestureDetector(
                        onTap: () => openNowPlayingPage(context, appState),
                        child: SpotizenArtwork(
                          url: track.artworkUrl,
                          size: 54,
                          appState: appState,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            Text(
                              track.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: colors.textSecondary, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Favorite',
                        icon: Icon(
                          player.isFavorite(track.id)
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 20,
                          color: player.isFavorite(track.id)
                              ? colors.accent
                              : colors.textSecondary,
                        ),
                        onPressed: () => player.toggleFavorite(track),
                      ),
                    ],
                  ),
          ),

          // Center: Controls + Progress
          Expanded(
            flex: 5,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Shuffle',
                      icon: Icon(
                        Icons.shuffle_rounded,
                        size: 19,
                        color: player.shuffleEnabled ? colors.accent : colors.textSecondary,
                      ),
                      onPressed: player.toggleShuffle,
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Previous (Ctrl+Left)',
                      icon: const Icon(Icons.skip_previous_rounded, size: 26),
                      onPressed: player.previous,
                    ),
                    const SizedBox(width: 6),
                    Material(
                      color: colors.accent,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: player.togglePlayPause,
                        child: SizedBox(
                          width: 38,
                          height: 38,
                          child: player.isLoadingOrBuffering
                              ? const Padding(
                                  padding: EdgeInsets.all(10),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  player.isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Next (Ctrl+Right)',
                      icon: const Icon(Icons.skip_next_rounded, size: 26),
                      onPressed: player.next,
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Repeat',
                      icon: Icon(
                        player.repeatMode == SpotizenRepeatMode.one
                            ? Icons.repeat_one_rounded
                            : Icons.repeat_rounded,
                        size: 19,
                        color: player.repeatMode == SpotizenRepeatMode.off
                            ? colors.textSecondary
                            : colors.accent,
                      ),
                      onPressed: player.cycleRepeatMode,
                    ),
                  ],
                ),
                Row(
                  children: [
                    Text(
                      _fmt(Duration(milliseconds: currentMs.round())),
                      style: TextStyle(fontSize: 11, color: colors.textMuted),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: Theme.of(context).sliderTheme.copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                              overlayShape: const RoundSliderOverlayShape(overlayRadius: 11),
                            ),
                        child: Slider(
                          value: currentMs,
                          min: 0,
                          max: totalMs,
                          onChangeStart: (v) => setState(() => _dragMs = v),
                          onChanged: (v) => setState(() => _dragMs = v),
                          onChangeEnd: (v) {
                            setState(() => _dragMs = null);
                            player.seek(Duration(milliseconds: v.round()));
                          },
                        ),
                      ),
                    ),
                    Text(
                      _fmt(player.duration),
                      style: TextStyle(fontSize: 11, color: colors.textMuted),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Right: Queue, Volume, Full Player
          Expanded(
            flex: 3,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Queue',
                  icon: const Icon(Icons.queue_music_rounded, size: 20),
                  onPressed: () => showQueueSheet(context, appState),
                ),
                IconButton(
                  tooltip: 'Mute (Ctrl+M)',
                  icon: Icon(
                    player.isMuted || player.volume == 0
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    size: 20,
                  ),
                  onPressed: player.toggleMute,
                ),
                SizedBox(
                  width: 96,
                  child: SliderTheme(
                    data: Theme.of(context).sliderTheme.copyWith(
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                        ),
                    child: Slider(
                      value: player.volume,
                      onChanged: player.setVolume,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Full Player',
                  icon: const Icon(Icons.open_in_full_rounded, size: 18),
                  onPressed: track == null ? null : () => openNowPlayingPage(context, appState),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
