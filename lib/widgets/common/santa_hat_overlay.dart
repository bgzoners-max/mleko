import 'package:flutter/material.dart';

import '../../core/design_system.dart';

/// Praznični prozor: 15. decembar – 15. januar (Nova godina, Božić i Srpska Nova godina).
bool isHolidaySeason([DateTime? now]) {
  final d = now ?? DateTime.now();
  return (d.month == 12 && d.day >= 15) || (d.month == 1 && d.day <= 15);
}

/// Cela 3D figura nasmejanog Deda Mraza koji maše i drži zlatni fenjer
/// (renderovana u Blender Cycles). Aktivna 15. dec – 15. jan.
class HolidaySantaHeaderBadge extends StatelessWidget {
  final double height;
  final bool? forceShow;

  const HolidaySantaHeaderBadge({
    super.key,
    this.height = 40,
    this.forceShow,
  });

  @override
  Widget build(BuildContext context) {
    final show = forceShow ?? isHolidaySeason();
    if (!show) return const SizedBox.shrink();

    final width = height * 0.75; // 384x512 aspect ratio
    return Tooltip(
      message: 'Srećni praznici!',
      child: Image.asset(
        'assets/images/santa_full_3d.png',
        width: width,
        height: height,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    );
  }
}

/// Cela 3D figura Deda Mraza (maše + drži topli zlatni fenjer) za Hero baner
/// tokom prazničnog perioda (15. dec – 15. jan), sa blagim zlatnim oreolom.
class HolidaySantaHeroMascot extends StatelessWidget {
  final double height;
  final bool? forceShow;

  const HolidaySantaHeroMascot({
    super.key,
    this.height = 224,
    this.forceShow,
  });

  @override
  Widget build(BuildContext context) {
    final show = forceShow ?? isHolidaySeason();
    if (!show) return const SizedBox.shrink();

    final width = height * 0.75; // 384x512 portrait ratio
    return IgnorePointer(
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: width * 1.15,
            height: height * 0.92,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  AmazonColors.amberLight.withValues(alpha: 0.30),
                  AmazonColors.amber.withValues(alpha: 0.08),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.55, 1.0],
              ),
            ),
          ),
          Image.asset(
            'assets/images/santa_full_3d.png',
            width: width,
            height: height,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
