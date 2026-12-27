import 'package:flutter/material.dart';

import '../../core/design_system.dart';
import '../../models/classified_ad_model.dart';
import '../app_network_image.dart';
import '../product_card_parts.dart';

/// Vizuelna medijska komponenta za karticu oglasa:
/// - Prikaz slike uz suptilan hover zum
/// - Oznake za istaknute, hitne, nove oglase i tip transakcije
/// - Brojač slika i brza hover akcija
class ClassifiedAdCardMedia extends StatelessWidget {
  final ClassifiedAdModel ad;
  final bool isHovered;
  final bool isDark;

  const ClassifiedAdCardMedia({
    super.key,
    required this.ad,
    required this.isHovered,
    required this.isDark,
  });

  Color _getTransactionBadgeColor(String transactionType) {
    switch (transactionType.toLowerCase().trim()) {
      case 'izdavanje':
        return const Color(0xFF0284C7); // Sky blue
      case 'na_dan':
      case 'stan_na_dan':
        return const Color(0xFF0F766E); // Teal
      case 'prodaja':
      default:
        return AmazonColors.navNavy; // Navy
    }
  }

  String _getTransactionBadgeLabel(String transactionType) {
    switch (transactionType.toLowerCase().trim()) {
      case 'izdavanje':
        return 'IZDAVANJE';
      case 'na_dan':
      case 'stan_na_dan':
        return 'STAN NA DAN';
      case 'prodaja':
      default:
        return 'PRODAJA';
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = ad.images.isNotEmpty;
    final imageUrl = hasImage ? ad.images.first : null;
    final animate = !MediaQuery.disableAnimationsOf(context);
    final warmEmptyBg =
        isDark ? AmazonColors.darkCard : const Color(0xFFF0EDE5);

    return AspectRatio(
      aspectRatio: 1.25,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppDesign.radiusL - 1),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Slika sa blagim hover zumom
            AnimatedScale(
              scale: isHovered ? 1.06 : 1.0,
              duration: animate
                  ? const Duration(milliseconds: 300)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              child: hasImage && imageUrl != null
                  ? AppNetworkImage.thumbnail(
                      imageUrl: imageUrl,
                      fit: BoxFit.cover,
                      placeholder: const ProductImageLoadingPlaceholder(),
                      errorWidget: Container(
                        color: warmEmptyBg,
                        child: Center(
                          child: Icon(
                            Icons.broken_image_outlined,
                            size: 28,
                            color: isDark
                                ? Colors.white38
                                : AmazonColors.textSecondary
                                    .withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                    )
                  : Container(
                      color: warmEmptyBg,
                      child: Center(
                        child: Icon(
                          Icons.inventory_2_outlined,
                          size: 32,
                          color: isDark
                              ? Colors.white38
                              : AmazonColors.textSecondary
                                  .withValues(alpha: 0.5),
                        ),
                      ),
                    ),
            ),

            // Gornji suptilni senčeni sloj za bolji kontrast bedževa
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 40,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.4),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // Oznaka "PRODATO"
            if (ad.isSold)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.72),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AmazonColors.badgeRed,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'PRODATO',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // Donji tamni scrim za dubinu i čitljivost CTA-a na hover
            ProductCardBottomScrim(visible: isHovered, animate: animate),

            // Bedževi stanja, isticanja i hitnosti
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  if (ad.isCurrentlyFeatured)
                    _buildEnamelBadge(
                      background: AmazonColors.amber,
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.star_rounded,
                            size: 11,
                            color: AmazonColors.darkNavy,
                          ),
                          SizedBox(width: 2),
                          Text(
                            'ISTAKNUTO',
                            style: TextStyle(
                              color: AmazonColors.darkNavy,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (ad.isUrgent)
                    _buildEnamelBadge(
                      background: AmazonColors.badgeRed,
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.bolt_rounded,
                            size: 11,
                            color: Colors.white,
                          ),
                          SizedBox(width: 1),
                          Text(
                            'HITNO',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (ad.showConditionBadge)
                    _buildEnamelBadge(
                      background: ad.condition == 'new'
                          ? AmazonColors.green
                          : AmazonColors.navNavy,
                      child: Text(
                        ad.conditionLabel.toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  if (ad.isRealEstate && ad.realEstateTransactionType != null)
                    _buildEnamelBadge(
                      background: _getTransactionBadgeColor(
                        ad.realEstateTransactionType!,
                      ),
                      child: Text(
                        _getTransactionBadgeLabel(
                          ad.realEstateTransactionType!,
                        ),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Broj slika (ako ih ima više od 1)
            if (ad.images.length > 1)
              Positioned(
                bottom: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: AmazonColors.darkNavy.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.18),
                      width: 0.6,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.photo_camera_outlined,
                        size: 10.5,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${ad.images.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Brza akcija na hover (desktop)
            Positioned(
              bottom: 8,
              left: 8,
              child: IgnorePointer(
                child: AnimatedSlide(
                  offset: isHovered ? Offset.zero : const Offset(0, 0.35),
                  duration: animate
                      ? const Duration(milliseconds: 220)
                      : Duration.zero,
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: isHovered ? 1.0 : 0.0,
                    duration: animate
                        ? const Duration(milliseconds: 200)
                        : Duration.zero,
                    curve: Curves.easeOutCubic,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AmazonColors.amberHover,
                            AmazonColors.amberDark,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                          width: 0.7,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AmazonColors.amberDark
                                .withValues(alpha: 0.4),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Detalji oglasa',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.2,
                            ),
                          ),
                          SizedBox(width: 3),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEnamelBadge({
    required Color background,
    required Widget child,
  }) {
    final lighter = Color.lerp(background, Colors.white, 0.14)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            lighter.withValues(alpha: 0.96),
            background.withValues(alpha: 0.96),
          ],
        ),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 0.6,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
      child: child,
    );
  }
}
