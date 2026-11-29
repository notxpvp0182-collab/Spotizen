import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spotizen_theme.dart';

class SpotizenLogo extends StatelessWidget {
  final double size;
  final bool showWordmark;
  final Color accent;

  const SpotizenLogo({
    super.key,
    this.size = 32,
    this.showWordmark = true,
    this.accent = const Color(0xFFE50914),
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: Size.square(size),
          painter: _SpotifyRedLogoPainter(accent),
        ),
        if (showWordmark) ...[
          const SizedBox(width: 10),
          Text(
            'Spotizen',
            style: TextStyle(
              fontSize: size * 0.72,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.7,
              color: Colors.white,
            ),
          ),
        ],
      ],
    );
  }
}

class _SpotifyRedLogoPainter extends CustomPainter {
  final Color accent;
  const _SpotifyRedLogoPainter(this.accent);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // Red circle (Spotify style)
    final circlePaint = Paint()
      ..color = accent
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, circlePaint);

    // Slight clockwise tilt just like the iconic Spotify waves
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(8.5 * math.pi / 180.0);

    final wavePaint = Paint()
      ..color = const Color(0xFF070709)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Top wave (longest & thickest)
    wavePaint.strokeWidth = size.width * 0.095;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(0, radius * 0.72), radius: radius * 1.12),
      -math.pi * 0.68,
      math.pi * 0.36,
      false,
      wavePaint,
    );

    // Middle wave
    wavePaint.strokeWidth = size.width * 0.082;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(0, radius * 0.78), radius: radius * 0.90),
      -math.pi * 0.67,
      math.pi * 0.34,
      false,
      wavePaint,
    );

    // Bottom wave
    wavePaint.strokeWidth = size.width * 0.072;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(0, radius * 0.84), radius: radius * 0.68),
      -math.pi * 0.66,
      math.pi * 0.32,
      false,
      wavePaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SpotifyRedLogoPainter oldDelegate) =>
      oldDelegate.accent != accent;
}

class SpotizenArtwork extends StatelessWidget {
  final String? url;
  final double size;
  final BorderRadius? borderRadius;
  final bool circular;
  final AppState appState;
  final IconData fallbackIcon;

  const SpotizenArtwork({
    super.key,
    required this.url,
    required this.size,
    required this.appState,
    this.borderRadius,
    this.circular = false,
    this.fallbackIcon = Icons.music_note_rounded,
  });

  @override
  Widget build(BuildContext context) {
    final colors = SpotizenColors.fromSettings(appState.settings);
    final cachePx = appState.settings.targetArtworkCachePx;
    final cleanUrl = url?.trim();

    Widget placeholder() => Container(
          width: size,
          height: size,
          color: colors.elevated,
          alignment: Alignment.center,
          child: Icon(
            fallbackIcon,
            size: (size * 0.42).clamp(16, 48),
            color: colors.accent.withValues(alpha: 0.85),
          ),
        );

    Widget content;
    if (cleanUrl == null || cleanUrl.isEmpty) {
      content = placeholder();
    } else {
      content = CachedNetworkImage(
        imageUrl: cleanUrl,
        cacheManager: appState.storage.artworkCacheManager,
        width: size,
        height: size,
        fit: BoxFit.cover,
        memCacheWidth: cachePx,
        memCacheHeight: cachePx,
        fadeInDuration: appState.settings.animDuration,
        placeholder: (_, __) => placeholder(),
        errorWidget: (_, __, ___) => placeholder(),
      );
    }

    if (circular) {
      return ClipOval(child: SizedBox(width: size, height: size, child: content));
    }
    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.circular(8),
      child: SizedBox(width: size, height: size, child: content),
    );
  }
}
