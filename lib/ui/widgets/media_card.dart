import 'package:flutter/material.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spotizen_theme.dart';
import 'spotizen_artwork.dart';

class MediaCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? artworkUrl;
  final AppState appState;
  final bool circular;
  final VoidCallback onTap;
  final VoidCallback? onPlay;
  final IconData fallbackIcon;

  const MediaCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.artworkUrl,
    required this.appState,
    required this.onTap,
    this.onPlay,
    this.circular = false,
    this.fallbackIcon = Icons.music_note_rounded,
  });

  @override
  Widget build(BuildContext context) {
    final colors = SpotizenColors.fromSettings(appState.settings);
    final cardWidth = appState.settings.compactMode ? 142.0 : 158.0;

    return SizedBox(
      width: cardWidth,
      child: Material(
        color: colors.card,
        borderRadius: BorderRadius.circular(12),
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.45),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border, width: 0.6),
            ),
            child: Column(
              crossAxisAlignment:
                  circular ? CrossAxisAlignment.center : CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    SpotizenArtwork(
                      url: artworkUrl,
                      size: cardWidth - 20,
                      circular: circular,
                      appState: appState,
                      fallbackIcon: fallbackIcon,
                    ),
                    if (onPlay != null)
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: Material(
                          color: colors.accent,
                          shape: const CircleBorder(),
                          elevation: 4,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: onPlay,
                            child: const Padding(
                              padding: EdgeInsets.all(8),
                              child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: colors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
