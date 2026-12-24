import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../constants/amazon_theme.dart';

/// Pomoćni vizuelni delovi za [ProductCard] (izdvojeni radi preglednosti i
/// ograničenja veličine fajla).

/// Bedž na slici kartice (NOVO, PROVERENO, RASPRODATO...).
///
/// Blagi dijagonalni preliv + tanak svetao rub daju "emajliran" izgled koji
/// ostaje čitljiv i preko tamnih i preko svetlih fotografija.
class ProductCardBadge extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color textColor;

  const ProductCardBadge({
    super.key,
    required this.label,
    required this.backgroundColor,
    this.textColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    final lighter = Color.lerp(backgroundColor, Colors.white, 0.14)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            lighter.withValues(alpha: 0.97),
            backgroundColor.withValues(alpha: 0.97),
          ],
        ),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 0.6,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 4,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: textColor,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

/// Topli shimmer umesto kružnog spinera dok se slika proizvoda učitava.
class ProductImageLoadingPlaceholder extends StatelessWidget {
  const ProductImageLoadingPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? const Color(0xFF1F2A23) : const Color(0xFFEDE8DA);
    final highlight =
        isDark ? const Color(0xFF2B3A30) : const Color(0xFFF9F6EE);
    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: highlight,
      period: const Duration(milliseconds: 1400),
      child: ColoredBox(color: base),
    );
  }
}

/// Meki tamni preliv pri dnu slike — daje dubinu i čitljivost CTA-u na hover.
class ProductCardBottomScrim extends StatelessWidget {
  final bool visible;
  final bool animate;

  const ProductCardBottomScrim({
    super.key,
    required this.visible,
    this.animate = true,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: 72,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: visible ? 1.0 : 0.0,
          duration: animate ? const Duration(milliseconds: 220) : Duration.zero,
          curve: Curves.easeOutCubic,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.42),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Pogledaj detalje" pilula koja izklizne sa dna slike na hover (desktop).
///
/// Gradijent `amberHover → amberDark` obezbeđuje dovoljan kontrast belog
/// teksta (> 4.5:1) iznad fotografije.
class ProductCardHoverCta extends StatelessWidget {
  final bool visible;
  final bool animate;

  const ProductCardHoverCta({
    super.key,
    required this.visible,
    this.animate = true,
  });

  @override
  Widget build(BuildContext context) {
    final duration =
        animate ? const Duration(milliseconds: 240) : Duration.zero;
    return Positioned(
      bottom: 10,
      left: 12,
      right: 12,
      child: IgnorePointer(
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, 0.4),
          duration: duration,
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: visible ? 1.0 : 0.0,
            duration: duration,
            curve: Curves.easeOutCubic,
            child: Container(
              height: 32,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AmazonColors.amberHover, AmazonColors.amberDark],
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.18),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AmazonColors.amberDark.withValues(alpha: 0.45),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Pogledaj detalje',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.2,
                      ),
                    ),
                    SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
