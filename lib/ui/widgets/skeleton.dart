import 'package:flutter/material.dart';
import '../../core/theme/spotizen_theme.dart';

/// Pulsing grey placeholders shown while the Home feed loads
/// (the same idea as the grey blocks YouTube shows on a slow connection).
class HomeSkeleton extends StatefulWidget {
  final SpotizenColors colors;
  const HomeSkeleton({super.key, required this.colors});

  @override
  State<HomeSkeleton> createState() => _HomeSkeletonState();
}

class _HomeSkeletonState extends State<HomeSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Widget _box({double? width, required double height, double radius = 8}) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (_, __) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Color.lerp(
            widget.colors.card,
            widget.colors.elevated,
            Curves.easeInOut.transform(_pulse.value),
          ),
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }

  Widget _quickRow() => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Expanded(child: _box(height: 56)),
            const SizedBox(width: 10),
            Expanded(child: _box(height: 56)),
          ],
        ),
      );

  Widget _carousel() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _box(width: 150, height: 20),
          const SizedBox(height: 14),
          SizedBox(
            height: 218,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 6,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, __) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _box(width: 156, height: 156, radius: 10),
                  const SizedBox(height: 10),
                  _box(width: 120, height: 13),
                  const SizedBox(height: 7),
                  _box(width: 80, height: 11),
                ],
              ),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _quickRow(),
        _quickRow(),
        _quickRow(),
        const SizedBox(height: 14),
        _carousel(),
        const SizedBox(height: 22),
        _carousel(),
      ],
    );
  }
}
