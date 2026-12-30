import 'package:flutter/material.dart';

import '../../core/design_system.dart';

/// Praznični prozor: 15. decembar – 15. januar (Nova godina, Božić i Srpska Nova godina).
bool isHolidaySeason([DateTime? now]) {
  final d = now ?? DateTime.now();
  return (d.month == 12 && d.day >= 15) || (d.month == 1 && d.day <= 15);
}

/// 3D Deda Mraz (renderovan u Blender Cycles) pored naslova „Domaći Market”.
/// Automatski je aktivan samo tokom praznika (15. dec – 15. jan).
class HolidaySantaHeaderBadge extends StatelessWidget {
  final double size;
  final bool? forceShow;

  const HolidaySantaHeaderBadge({
    super.key,
    this.size = 32,
    this.forceShow,
  });

  @override
  Widget build(BuildContext context) {
    final show = forceShow ?? isHolidaySeason();
    if (!show) return const SizedBox.shrink();

    return Tooltip(
      message: 'Srećni praznici!',
      child: Image.asset(
        'assets/images/santa_header_3d.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    );
  }
}

/// 3D Deda Mraz sa pletenom korpom domaćih proizvoda (med, mleko, sir, jabuke)
/// za desni deo desktop Hero banera tokom prazničnog perioda (15. dec – 15. jan).
class HolidaySantaHeroMascot extends StatelessWidget {
  final double size;
  final bool? forceShow;

  const HolidaySantaHeroMascot({
    super.key,
    this.size = 172,
    this.forceShow,
  });

  @override
  Widget build(BuildContext context) {
    final show = forceShow ?? isHolidaySeason();
    if (!show) return const SizedBox.shrink();

    return IgnorePointer(
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Topli zlatni oreol iza 3D figure za prirodno uklapanje u hero baner
          Container(
            width: size * 0.92,
            height: size * 0.92,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  AmazonColors.amberLight.withValues(alpha: 0.28),
                  AmazonColors.amber.withValues(alpha: 0.08),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.55, 1.0],
              ),
            ),
          ),
          Image.asset(
            'assets/images/santa_hero_3d.png',
            width: size,
            height: size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
