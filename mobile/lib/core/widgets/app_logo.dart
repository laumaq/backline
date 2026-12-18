import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';

/// Logo ampli + wordmark « BACKLINE ».
class AppLogo extends StatelessWidget {
  final double size;
  final bool withWordmark;
  const AppLogo({super.key, this.size = 56, this.withWordmark = true});

  @override
  Widget build(BuildContext context) {
    final amp = SvgPicture.asset(
      'assets/logo/backline.svg',
      width: size,
      height: size,
    );
    if (!withWordmark) return amp;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        amp,
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'BACKLINE',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'SpaceGrotesk',
                  fontSize: size * 0.34,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                  color: AppColors.onSurface,
                  height: 1,
                ),
              ),
              SizedBox(height: size * 0.08),
              Text(
                'GESTION DE GROUPE',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: size * 0.15,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 3,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
