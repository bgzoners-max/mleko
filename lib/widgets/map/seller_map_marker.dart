import 'package:flutter/material.dart';

import '../../core/design_system.dart';
import '../app_network_image.dart';

/// Moderan avatar-pin za gazdinstvo na interaktivnoj mapi:
/// - Čitljiva pilula sa nazivom prilagođena svetloj i tamnoj temi
/// - Kružni avatar gazdinstva (ili ikona tezge) u šumsko-zelenom prstenu
/// - Zlatni akcenat za verifikovana gazdinstva + strelica ka tačnoj koordinati
/// - Blago uvećanje na hover (desktop)
class SellerMapMarker extends StatefulWidget {
  final String farmName;
  final String? imageUrl;
  final bool isVerified;
  final VoidCallback onTap;

  const SellerMapMarker({
    super.key,
    required this.farmName,
    this.imageUrl,
    this.isVerified = false,
    required this.onTap,
  });

  @override
  State<SellerMapMarker> createState() => _SellerMapMarkerState();
}

class _SellerMapMarkerState extends State<SellerMapMarker> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final ringColor = widget.isVerified
        ? AmazonColors.amber
        : (isDark ? AmazonColors.lightGreen : AmazonColors.link);
    final pillBg = isDark
        ? AmazonColors.darkCard.withValues(alpha: 0.96)
        : Colors.white.withValues(alpha: 0.96);
    final pillBorder = _hovered
        ? AmazonColors.amber
        : (isDark ? AmazonColors.darkBorder : AmazonColors.borderGray);
    final hasImage =
        widget.imageUrl != null && widget.imageUrl!.trim().isNotEmpty;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Semantics(
        button: true,
        label: 'Gazdinstvo ${widget.farmName}',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedScale(
              scale: _hovered ? 1.08 : 1.0,
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              alignment: Alignment.bottomCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 132),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: pillBorder, width: 1),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.45 : 0.18,
                          ),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            widget.farmName,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? AmazonColors.darkTextPrimary
                                  : AmazonColors.textPrimary,
                              height: 1.15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (widget.isVerified) ...[
                          const SizedBox(width: 3),
                          Icon(
                            Icons.verified,
                            size: 11,
                            color: isDark
                                ? AmazonColors.lightGreen
                                : AmazonColors.link,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Container(
                  width: 36,
                  height: 36,
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ringColor,
                    border: Border.all(
                      color: Colors.white,
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AmazonColors.darkNavy.withValues(alpha: 0.35),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: hasImage
                        ? AppNetworkImage.profileSmall(
                            imageUrl: widget.imageUrl!,
                            width: 31,
                            height: 31,
                          )
                        : Container(
                            color: AmazonColors.darkNavy,
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.storefront_rounded,
                              size: 17,
                              color: AmazonColors.amberLight,
                            ),
                          ),
                  ),
                ),
                CustomPaint(
                  size: const Size(12, 7),
                  painter: _PinPointerPainter(color: ringColor),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _PinPointerPainter extends CustomPainter {
  final Color color;

  const _PinPointerPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PinPointerPainter oldDelegate) =>
      oldDelegate.color != color;
}
