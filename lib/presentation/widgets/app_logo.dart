import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Official Taka Tracker brand emblem backed by `assets/branding/taka_tracker_logo.png`.
///
/// Falls back gracefully to a styled `৳` badge if asset loading is unavailable
/// (e.g., isolated unit tests without an asset bundle).
class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    this.size = 64,
    this.borderRadius,
    this.showShadow = false,
    this.borderColor,
  });

  static const String assetPath = 'assets/branding/taka_tracker_logo.png';

  final double size;
  final double? borderRadius;
  final bool showShadow;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? (size * 0.24);
    final shapeRadius = BorderRadius.circular(radius);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: shapeRadius,
        border: borderColor != null
            ? Border.all(color: borderColor!, width: 1.5)
            : null,
        boxShadow: showShadow
            ? [
                BoxShadow(
                  color: AppColors.navy.withValues(alpha: 0.25),
                  blurRadius: size * 0.22,
                  offset: Offset(0, size * 0.08),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: shapeRadius,
        child: Image.asset(
          assetPath,
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
          semanticLabel: 'Taka Tracker logo',
          errorBuilder: (_, __, ___) => Container(
            color: AppColors.navy,
            alignment: Alignment.center,
            child: Text(
              '৳',
              style: TextStyle(
                color: Colors.white,
                fontSize: size * 0.52,
                fontWeight: FontWeight.w800,
                height: 1.0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
