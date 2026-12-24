import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/constants.dart';
import '../core/design_system.dart';
import '../core/haptic.dart';
import '../models/product_model.dart';
import '../providers/app_settings_provider.dart';
import '../utils/sales_counter_formatter.dart';
import 'app_network_image.dart';
import 'product_card_parts.dart';
import 'rustic_image_placeholder.dart';

class ProductCard extends StatefulWidget {
  final ProductModel product;
  final bool? isFavorite;
  final VoidCallback? onFavoriteToggle;
  final bool isPopular;
  final int? salesCount;
  final double? avgRating;
  final int? reviewCount;

  /// Da li je omogućen Hero prelaz. Podrazumevano `false` radi sprečavanja konflikta
  /// dupliranih Hero tagova kada se isti proizvod pojavi na više mesta na ekranu
  /// (npr. grid feed + "popularno" carousel).
  final bool enableHero;
  final String? heroTag;

  const ProductCard({
    super.key,
    required this.product,
    this.isFavorite,
    this.onFavoriteToggle,
    this.isPopular = false,
    this.salesCount,
    this.avgRating,
    this.reviewCount,
    this.enableHero = false,
    this.heroTag,
  });

  @override
  State<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<ProductCard> {
  bool _isHovered = false;
  bool _isPressed = false;

  bool get _isNew {
    final diff = DateTime.now().difference(widget.product.createdAt).inHours;
    return diff >= 0 && diff < AppConstants.newProductHours;
  }

  Widget _buildCard(BuildContext context, bool gridMode) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final animationsOn = (context.read<AppSettingsProvider?>()?.animationsEnabled ?? true) &&
        !MediaQuery.disableAnimationsOf(context);
    final cardBg = isDark ? AmazonColors.darkCard : AmazonColors.cardWhite;
    final borderColor = _isHovered
        ? AmazonColors.amber.withValues(alpha: 0.85)
        : (isDark ? AmazonColors.darkBorder : AmazonColors.borderGray);

    final hasValidImage = widget.product.imageUrls.isNotEmpty &&
        !widget.product.imageUrls.first.contains('placehold.co');

    final imageChild = !hasValidImage
        ? const RusticImagePlaceholder()
        : AppNetworkImage.thumbnail(
            imageUrl: widget.product.imageUrls.first,
            fit: BoxFit.cover,
            placeholder: const ProductImageLoadingPlaceholder(),
            errorWidget: const RusticImagePlaceholder(),
          );

    final effectiveHeroTag =
        widget.heroTag ?? 'product_image_${widget.product.id}_0';

    final image = Stack(
      fit: gridMode ? StackFit.expand : StackFit.loose,
      children: [
        HeroMode(
          enabled: widget.enableHero,
          child: Hero(
            tag: effectiveHeroTag,
            child: AnimatedScale(
              scale: _isHovered ? 1.06 : 1.0,
              duration: animationsOn
                  ? const Duration(milliseconds: 320)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              child: gridMode
                  ? SizedBox.expand(child: imageChild)
                  : AspectRatio(aspectRatio: 1.25, child: imageChild),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 38,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.3),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        // Badges top-left — blaga rotacija daje "ručno žigosan" pečat
        Positioned(
          top: 8,
          left: 8,
          child: Transform.rotate(
            angle: -0.035, // ≈ -2°: dovoljno da odiše zanatski, ne haotično
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                if (!widget.product.isAvailable)
                  const ProductCardBadge(
                    label: 'RASPRODATO',
                    backgroundColor: AmazonColors.slate,
                  ),
                if (_isNew)
                  const ProductCardBadge(
                    label: 'NOVO',
                    backgroundColor: AmazonColors.green,
                  ),
                if (formatSalesBadge(widget.salesCount ?? widget.product.orderCount) != null)
                  ProductCardBadge(
                    label: formatSalesBadge(widget.salesCount ?? widget.product.orderCount)!,
                    backgroundColor: AmazonColors.amber,
                    textColor: AmazonColors.darkNavy,
                  )
                else if (widget.isPopular)
                  const ProductCardBadge(
                    label: 'PREPORUKA',
                    backgroundColor: AmazonColors.amber,
                    textColor: AmazonColors.darkNavy,
                  ),
                if (widget.product.sellerIsVerified)
                  const ProductCardBadge(
                    label: 'PROVERENO',
                    backgroundColor: AmazonColors.link,
                  ),
              ],
            ),
          ),
        ),
        // Dubina + brza akcija na hover (desktop grid)
        if (gridMode) ...[
          ProductCardBottomScrim(visible: _isHovered, animate: animationsOn),
          ProductCardHoverCta(visible: _isHovered, animate: animationsOn),
        ],
        // Favorite button top-right
        if (widget.onFavoriteToggle != null)
          Positioned(
            top: 8,
            right: 8,
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: widget.isFavorite == true
                      ? (isDark
                          ? const Color(0xFF3A1F1C).withValues(alpha: 0.92)
                          : const Color(0xFFFFF0EE).withValues(alpha: 0.96))
                      : (isDark
                          ? const Color(0xFF1B241E).withValues(alpha: 0.85)
                          : Colors.white.withValues(alpha: 0.92)),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: isDark ? 0.06 : 0.7),
                    width: 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (widget.isFavorite == true
                              ? const Color(0xFFE04F44)
                              : Colors.black)
                          .withValues(alpha: 0.16),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: IconButton(
                  padding: EdgeInsets.zero,
                  iconSize: 18,
                  tooltip: widget.isFavorite == true
                      ? 'Ukloni iz omiljenih'
                      : 'Dodaj u omiljene',
                  icon: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: Icon(
                      widget.isFavorite == true
                          ? Icons.favorite
                          : Icons.favorite_border,
                      key: ValueKey(widget.isFavorite),
                      color: widget.isFavorite == true
                          ? const Color(0xFFE04F44)
                          : (isDark ? Colors.white70 : AmazonColors.textSecondary),
                      size: 18,
                    ),
                  ),
                  onPressed: () => withHaptic(widget.onFavoriteToggle),
                ),
              ),
            ),
          ),
      ],
    );

    final textContent = Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. Kategorija (warm forest moss / light green in dark mode)
          Text(
            widget.product.category.toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: isDark ? AmazonColors.lightGreen : AmazonColors.link,
              letterSpacing: 0.5,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),

          // 2. Naziv proizvoda + verifikovan nalog
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  widget.product.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    height: 1.25,
                    color: isDark
                        ? AmazonColors.darkTextPrimary
                        : AmazonColors.textPrimary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (widget.product.sellerIsVerified) ...[
                const SizedBox(width: 4),
                _VerifiedPulse(
                  child: Icon(
                    Icons.verified,
                    size: 14,
                    color: isDark ? AmazonColors.lightGreen : AmazonColors.link,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),

          // 3. Cena sa jasnom hijerarhijom + Ocena
          Builder(
            builder: (context) {
              // Bez string-parsiranja: broj, valuta i jedinica dolaze iz modela.
              final priceNum = widget.product.priceNumber;
              final priceUnit = widget.product.priceUnitSuffix;
              final animationsOn =
                  context.read<AppSettingsProvider?>()?.animationsEnabled ?? true;

              return Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    // Kada se cena osveži, iznos "tiho" klizne umesto da skoči.
                    child: AnimatedSwitcher(
                      duration: animationsOn
                          ? const Duration(milliseconds: 240)
                          : Duration.zero,
                      switchInCurve: Curves.easeOutCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, 0.30),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      // Ključ po formatiranoj ceni: animira se samo pri promeni.
                      child: Text.rich(
                        TextSpan(
                          children: [
                            if (widget.product.variants.length > 1 &&
                                widget.product.selectedVariant == null &&
                                !widget.product.hasUniformVariantPrice)
                              TextSpan(
                                text: 'od ',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? AmazonColors.darkTextSecondary
                                      : AmazonColors.textSecondary,
                                ),
                              ),
                            TextSpan(
                              text: priceNum,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                                color: isDark ? const Color(0xFFFF8B72) : AmazonColors.dealRed,
                              ),
                            ),
                            TextSpan(
                              text: ' ${ProductModel.priceCurrencyLabel}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: isDark ? const Color(0xFFFF8B72) : AmazonColors.dealRed,
                              ),
                            ),
                            TextSpan(
                              text: priceUnit,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: isDark
                                    ? AmazonColors.darkTextSecondary
                                    : AmazonColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        key: ValueKey(widget.product.priceFormatted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (widget.avgRating != null && (widget.reviewCount ?? 0) > 0)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 14,
                          color: AmazonColors.amber,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${widget.avgRating!.toStringAsFixed(1)} (${widget.reviewCount})',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AmazonColors.darkTextSecondary
                                : AmazonColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 4),

          // 4. Lokacija i minimalna porudžbina
          Row(
            children: [
              Icon(
                Icons.location_on_outlined,
                size: 12,
                color: isDark
                    ? AmazonColors.darkTextSecondary
                    : AmazonColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  widget.product.location,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark
                        ? AmazonColors.darkTextSecondary
                        : AmazonColors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isDark
                      ? AmazonColors.darkBorder.withValues(alpha: 0.5)
                      : const Color(0xFFF0ECE1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'min ${widget.product.minOrderFormatted}',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AmazonColors.darkTextSecondary
                        : AmazonColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),

          // 5. Ako nije grid (npr. lista), prikaži dugme
          if (!gridMode) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 34,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AmazonColors.amber,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () => withHaptic(
                    () => context.push('/product/${widget.product.id}')),
                child: const Text(
                  'Pogledaj ponudu',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(0, _isHovered ? -4.0 : 0, 0),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppDesign.radiusL),
        border: Border.all(
          color: borderColor,
          width: _isHovered ? 1.2 : 1.0,
        ),
        boxShadow: AmazonColors.getCardShadow(context, isHovered: _isHovered),
      ),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        enabled: true,
        label:
            'Proizvod ${widget.product.name}. Cena ${widget.product.priceFormatted}.',
        child: InkWell(
          onTap: () =>
              withHaptic(() => context.push('/product/${widget.product.id}')),
          onTapDown: (_) => setState(() => _isPressed = true),
          onTapUp: (_) => setState(() => _isPressed = false),
          onTapCancel: () => setState(() => _isPressed = false),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.max,
            children: [
              if (gridMode) Expanded(child: image) else image,
              textContent,
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final card = AnimatedScale(
      // Blagi "stisak" kartice pri pritisku — povratna informacija da je tap
      // registrovan (na webu se kombinuje sa hover lift-om iz _buildCard).
      scale: _isPressed ? 0.98 : 1.0,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final gridMode = constraints.maxHeight.isFinite;
          return _buildCard(context, gridMode);
        },
      ),
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: card,
    );
  }
}

/// Statički verified badge bez AnimationController-a i tickera po kartici.
/// Sprečava dženk na slabijim uređajima u gridovima sa mnogo kartica.
class _VerifiedPulse extends StatelessWidget {
  final Widget child;

  const _VerifiedPulse({required this.child});

  @override
  Widget build(BuildContext context) {
    return child;
  }
}

