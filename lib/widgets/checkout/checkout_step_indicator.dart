import 'package:flutter/material.dart';

import '../../constants/amazon_theme.dart';

/// Kompaktni 3-koračni indikator napretka kroz naručivanje:
/// 1. Stavke → 2. Dostava i kontakt → 3. Potvrda (bez izmišljenog koraka naplate).
class CheckoutStepIndicator extends StatelessWidget {
  /// 0 = Stavke, 1 = Dostava i kontakt, 2 = Spremno za potvrdu
  final int activeStep;

  const CheckoutStepIndicator({super.key, required this.activeStep});

  static const _steps = ['Stavke', 'Dostava i kontakt', 'Potvrda'];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColor = AmazonColors.getAmber(context);
    final doneColor = isDark ? AmazonColors.lightGreen : AmazonColors.green;
    final muted = isDark ? AmazonColors.darkTextSecondary : Colors.grey.shade600;
    final divider = isDark ? AmazonColors.darkBorder : Colors.grey.shade300;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? AmazonColors.darkCard : const Color(0xFFFAF8F3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: divider),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _steps.length; i++) ...[
            if (i > 0)
              Expanded(
                child: Container(
                  height: 2,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: i <= activeStep ? doneColor : divider,
                ),
              ),
            _StepDot(
              index: i + 1,
              label: _steps[i],
              isDone: i < activeStep,
              isActive: i == activeStep,
              activeColor: activeColor,
              doneColor: doneColor,
              mutedColor: muted,
              isDark: isDark,
            ),
          ],
        ],
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  final int index;
  final String label;
  final bool isDone;
  final bool isActive;
  final Color activeColor;
  final Color doneColor;
  final Color mutedColor;
  final bool isDark;

  const _StepDot({
    required this.index,
    required this.label,
    required this.isDone,
    required this.isActive,
    required this.activeColor,
    required this.doneColor,
    required this.mutedColor,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final badgeBg = isDone
        ? doneColor
        : isActive
            ? activeColor
            : (isDark ? Colors.white12 : Colors.grey.shade200);
    final badgeFg = (isDone || isActive)
        ? (isActive && !isDark ? AmazonColors.darkNavy : Colors.white)
        : mutedColor;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: badgeBg, shape: BoxShape.circle),
          child: isDone
              ? Icon(Icons.check_rounded, size: 14, color: badgeFg)
              : Text(
                  '$index',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: badgeFg,
                  ),
                ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isActive || isDone ? FontWeight.w700 : FontWeight.w500,
            color: isActive
                ? (isDark ? AmazonColors.amberLight : AmazonColors.darkNavy)
                : isDone
                    ? doneColor
                    : mutedColor,
          ),
        ),
      ],
    );
  }
}
