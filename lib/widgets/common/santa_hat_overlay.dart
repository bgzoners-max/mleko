import 'package:flutter/material.dart';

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
        'assets/images/santa_3d_2026.png',
        width: width,
        height: height,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    );
  }
}
