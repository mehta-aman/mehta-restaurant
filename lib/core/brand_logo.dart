import 'package:flutter/material.dart';
import 'theme.dart';

/// Displays the official Mehta Restaurant (Since 1955) heritage emblem.
class BrandLogo extends StatelessWidget {
  final double size;
  final bool showBackdrop;
  final double borderRadius;

  const BrandLogo({
    super.key,
    this.size = 44,
    this.showBackdrop = true,
    this.borderRadius = 12,
  });

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      AppConstants.logoAssetPath,
      semanticLabel: AppConstants.appName,
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
      filterQuality: FilterQuality.high,
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        return Icon(
          Icons.restaurant_rounded,
          color: AppColors.gold,
          size: size * 0.56,
        );
      },
    );

    if (!showBackdrop) {
      return SizedBox(width: size, height: size, child: image);
    }

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.06),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: AppColors.bronzeGold.withValues(alpha: 0.65),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.maroonDeep.withValues(alpha: 0.22),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: image,
    );
  }
}
