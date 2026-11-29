import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spitizen_theme.dart';

class SpitizenLogo extends StatelessWidget {
  final double size;
  final bool showWordmark;
  final Color accent;

  const SpitizenLogo({
    super.key,
    this.size = 30,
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
          painter: _SpitizenMarkPainter(accent),
        ),
        if (showWordmark) ...[
          const SizedBox(width: 10),
          Text(
            'Spitizen',
            style: TextStyle(
              fontSize: size * 0.68,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              color: Colors.white,
            ),
          ),
        ],
      ],
    );
  }
}

class _SpitizenMarkPainter extends CustomPainter {
  final Color accent;
  const _SpitizenMarkPainter(this.accent);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    canvas.drawCircle(center, radius, Paint()..color = accent);
    canvas.drawCircle(center, radius * 0.78, Paint()..color = const Color(0xFF0A0A0C));

    void drawWave(double yFactor, double widthFactor, Color color, double strokeFactor) {
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = size.width * strokeFactor;
      final rect = Rect.fromCenter(
        center: Offset(center.dx, center.dy + size.height * yFactor),
        width: size.width * widthFactor,
        height: size.height * 0.34,
      );
      canvas.drawArc(rect, -math.pi * 0.78, math.pi * 0.56, false, paint);
    }

    drawWave(0.02, 0.92, accent, 0.085);
    drawWave(0.14, 0.76, Colors.white, 0.075);
    drawWave(0.26, 0.58, accent, 0.065);
  }

  @override
  bool shouldRepaint(covariant _SpitizenMarkPainter oldDelegate) =>
      oldDelegate.accent != accent;
}

class SpitizenArtwork extends StatelessWidget {
  final String? url;
  final double size;
  final BorderRadius? borderRadius;
  final bool circular;
  final AppState appState;
  final IconData fallbackIcon;

  const SpitizenArtwork({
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
    final colors = SpitizenColors.fromSettings(appState.settings);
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
