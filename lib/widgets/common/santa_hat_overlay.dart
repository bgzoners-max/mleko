import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Praznični prozor: 15. decembar – 15. januar (Nova godina, Božić i Srpska Nova godina).
bool isHolidaySeason([DateTime? now]) {
  final d = now ?? DateTime.now();
  return (d.month == 12 && d.day >= 15) || (d.month == 1 && d.day <= 15);
}

/// Diskretno postavlja vektorsku Deda Mrazovu kapu na gornji ugao reči „Domaći”
/// (ili logoa) tokom prazničnog perioda (15. dec – 15. jan), bez dodatnih slika.
class SantaHatLogoOverlay extends StatelessWidget {
  final Widget child;
  final double logoSize;
  final bool? forceShow;
  final double? topOffset;
  final double? leftOffset;

  const SantaHatLogoOverlay({
    super.key,
    required this.child,
    required this.logoSize,
    this.forceShow,
    this.topOffset,
    this.leftOffset,
  });

  @override
  Widget build(BuildContext context) {
    final show = forceShow ?? isHolidaySeason();
    if (!show) return child;

    final hatWidth = logoSize;
    final hatHeight = hatWidth * 0.72;

    return Tooltip(
      message: 'Srećni praznici!',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          Positioned(
            top: topOffset ?? -hatHeight * 0.56,
            left: leftOffset ?? -hatWidth * 0.24,
            child: IgnorePointer(
              child: Transform.rotate(
                angle: -16 * math.pi / 180,
                child: SizedBox(
                  width: hatWidth,
                  height: hatHeight,
                  child: const CustomPaint(
                    painter: _SantaHatPainter(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SantaHatPainter extends CustomPainter {
  const _SantaHatPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Blaga senka ispod kape da se lepo odvoji i na beloj i na tamnoj pozadini
    final brimRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.06, h * 0.64, w * 0.70, h * 0.24),
      Radius.circular(h * 0.12),
    );
    canvas.drawRRect(
      brimRect.shift(Offset(0, h * 0.04)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );

    // 2. Crveno telo kape (savijeni vrh udesno)
    final hatPath = Path()
      ..moveTo(w * 0.12, h * 0.68)
      ..cubicTo(w * 0.16, h * 0.16, w * 0.56, h * 0.02, w * 0.84, h * 0.36)
      ..quadraticBezierTo(w * 0.90, h * 0.44, w * 0.86, h * 0.50)
      ..quadraticBezierTo(w * 0.76, h * 0.42, w * 0.68, h * 0.48)
      ..quadraticBezierTo(w * 0.68, h * 0.60, w * 0.72, h * 0.68)
      ..close();

    final hatGradient = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color(0xFFE53935),
        Color(0xFFC62828),
        Color(0xFF9E1C1C),
      ],
    ).createShader(Rect.fromLTWH(0, 0, w, h));

    canvas.drawPath(
      hatPath,
      Paint()
        ..shader = hatGradient
        ..style = PaintingStyle.fill,
    );

    // Suptilan sjaj na levoj krivini kape
    final highlightPath = Path()
      ..moveTo(w * 0.22, h * 0.58)
      ..quadraticBezierTo(w * 0.28, h * 0.24, w * 0.52, h * 0.18);
    canvas.drawPath(
      highlightPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.045
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.24),
    );

    // 3. Beli krzneni obod (sa diskretnom ivicom da bude oštar i na belom headeru)
    final furFill = Paint()
      ..color = const Color(0xFFFFFDF9)
      ..style = PaintingStyle.fill;
    final furBorder = Paint()
      ..color = const Color(0xFFD8D4CC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;

    canvas
      ..drawRRect(brimRect, furFill)
      ..drawRRect(brimRect, furBorder);

    // 4. Bela pufna na vrhu kape
    final pomCenter = Offset(w * 0.87, h * 0.49);
    final pomRadius = h * 0.145;
    canvas
      ..drawCircle(
        pomCenter.translate(0, h * 0.03),
        pomRadius,
        Paint()..color = Colors.black.withValues(alpha: 0.18),
      )
      ..drawCircle(pomCenter, pomRadius, furFill)
      ..drawCircle(pomCenter, pomRadius, furBorder);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
