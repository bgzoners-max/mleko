import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/design_system.dart';
import '../../core/haptic.dart';
import '../../core/responsive.dart';
import '../../models/product_model.dart';
import '../../models/product_reviews_data.dart';
import '../../models/user_model.dart';
import '../../providers/app_state.dart';
import '../../providers/favorites_provider.dart';
import '../../services/services.dart';
import '../app_share_sheet.dart';
import '../common/verified_badge.dart';
import 'product_cart_block.dart';
import 'product_description.dart';
import 'rating_summary_badge.dart';
import 'seller_chat_button.dart';

class ProductInfoSection extends StatefulWidget {
  final ProductModel product;
  final Future<ProductReviewsData> reviewsFuture;
  final VoidCallback onScrollToReviews;

  const ProductInfoSection({
    super.key,
    required this.product,
    required this.reviewsFuture,
    required this.onScrollToReviews,
  });

  @override
  State<ProductInfoSection> createState() => _ProductInfoSectionState();
}

class _ProductInfoSectionState extends State<ProductInfoSection> {
  ProductVariant? _selectedVariant;

  @override
  void initState() {
    super.initState();
    _syncSelectedVariant();
  }

  @override
  void didUpdateWidget(covariant ProductInfoSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.product.id != widget.product.id ||
        oldWidget.product.variants != widget.product.variants) {
      _syncSelectedVariant();
    }
  }

  void _syncSelectedVariant() {
    if (widget.product.variants.isNotEmpty) {
      _selectedVariant =
          widget.product.selectedVariant ?? widget.product.variants.first;
    } else {
      _selectedVariant = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = Breakpoints.isDesktop(context);
    final product = widget.product;
    final effectiveProduct = _selectedVariant != null
        ? product.withSelectedVariant(_selectedVariant)
        : product;

    return Container(
      padding: EdgeInsets.all(isDesktop ? 20 : 16),
      decoration: BoxDecoration(
        color: isDark ? AmazonColors.darkCard : AmazonColors.cardWhite,
        borderRadius: BorderRadius.circular(AppDesign.radiusL),
        border: Border.all(color: AmazonColors.getBorder(context)),
        boxShadow: AmazonColors.getCardShadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: _SellerBadgeHeader(
                  sellerId: product.sellerId,
                  isVerified: product.sellerIsVerified,
                ),
              ),
              const SizedBox(width: 8),
              Builder(builder: (ctx) {
                final user = ctx.select((AppState? s) => s?.user);
                final favorites = ctx.watch<FavoritesProvider?>();
                if (user == null || user.isGuest || favorites == null) {
                  return const SizedBox.shrink();
                }
                final isFavorite = favorites.isFavorite(product.id);
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Tooltip(
                    message: isFavorite ? 'Ukloni iz omiljenih' : 'Dodaj u omiljene',
                    child: OutlinedButton(
                      onPressed: () =>
                          withHaptic(() => favorites.toggle(user.id, product.id)),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        minimumSize: const Size(34, 32),
                        backgroundColor: isFavorite
                            ? const Color(0xFFE04F44).withValues(alpha: 0.12)
                            : null,
                        side: isFavorite
                            ? BorderSide(
                                color: const Color(0xFFE04F44)
                                    .withValues(alpha: 0.45),
                              )
                            : null,
                        padding:
                            const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Icon(
                        isFavorite ? Icons.favorite : Icons.favorite_border,
                        size: 16,
                        color: isFavorite ? const Color(0xFFE04F44) : null,
                      ),
                    ),
                  ),
                );
              }),
              Tooltip(
                message: 'Podeli proizvod',
                child: OutlinedButton.icon(
                  onPressed: () => withHaptic(() => shareProduct(context, product)),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: Icon(Icons.adaptive.share, size: 15),
                  label: const Text('Podeli',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
              ),
              if (isDesktop)
                SellerChatButton(
                  productId: product.id,
                  sellerId: product.sellerId,
                  isDesktop: true,
                  compact: true,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            product.baseName,
            style: AppFonts.display(
              AmazonColors.getTextPrimary(context),
              fontSize: isDesktop ? 24 : 20,
              fontWeight: FontWeight.w700,
              height: 1.22,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 8),
          _PriceAndAvailability(
            product: effectiveProduct,
            isDesktop: isDesktop,
          ),
          const SizedBox(height: 10),
          RatingSummaryBadge(
            reviewsFuture: widget.reviewsFuture,
            onTap: widget.onScrollToReviews,
          ),
          const SizedBox(height: 14),
          _ProductSpecsCard(product: effectiveProduct),
          if (product.variants.isNotEmpty) ...[
            const SizedBox(height: 16),
            _ProductVariantSelector(
              product: product,
              selectedVariant: _selectedVariant ?? product.variants.first,
              onSelect: (variant) {
                AppHaptics.selection();
                setState(() => _selectedVariant = variant);
              },
            ),
          ],
          const SizedBox(height: 16),
          ProductCartBlock(
            product: effectiveProduct,
            desktopMode: isDesktop,
          ),
          if (product.description.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            ProductDescription(description: product.description.trim()),
          ],
        ],
      ),
    );
  }
}

class _ProductVariantSelector extends StatelessWidget {
  final ProductModel product;
  final ProductVariant selectedVariant;
  final ValueChanged<ProductVariant> onSelect;

  const _ProductVariantSelector({
    required this.product,
    required this.selectedVariant,
    required this.onSelect,
  });

  IconData _resolveIcon(String groupTitle) {
    final lower = groupTitle.toLowerCase();
    if (lower.contains('ukus') ||
        lower.contains('nadev') ||
        lower.contains('aroma') ||
        lower.contains('sastav')) {
      return Icons.restaurant_menu_outlined;
    }
    if (lower.contains('vrst') || lower.contains('sort')) {
      return Icons.eco_outlined;
    }
    if (lower.contains('miris')) {
      return Icons.spa_outlined;
    }
    return Icons.inventory_2_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeBorderColor =
        isDark ? AmazonColors.lightGreen : AmazonColors.green;
    final activeBgColor = isDark
        ? AmazonColors.green.withValues(alpha: 0.25)
        : AmazonColors.green.withValues(alpha: 0.09);
    final isUniformPrice = product.hasUniformVariantPrice;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              _resolveIcon(product.variantGroupTitle),
              size: 16,
              color: isDark
                  ? AmazonColors.darkTextSecondary
                  : AmazonColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              product.variantSelectorPrompt,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? AmazonColors.darkTextPrimary
                    : AmazonColors.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: product.variants.map((variant) {
            final isSelected = variant.id == selectedVariant.id;
            final priceText =
                '${ProductFormattingUtils.formatDecimal(variant.price)} RSD';
            return InkWell(
              onTap: () => onSelect(variant),
              borderRadius: BorderRadius.circular(10),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? activeBgColor
                      : (isDark
                          ? AmazonColors.darkCard
                          : Colors.grey.shade50),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? activeBorderColor
                        : (isDark
                            ? AmazonColors.darkBorder
                            : Colors.grey.shade300),
                    width: isSelected ? 1.8 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isSelected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      size: 18,
                      color: isSelected
                          ? activeBorderColor
                          : (isDark
                              ? AmazonColors.darkTextSecondary
                              : Colors.grey.shade500),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      variant.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w600,
                        color: isDark
                            ? AmazonColors.darkTextPrimary
                            : AmazonColors.textPrimary,
                      ),
                    ),
                    if (!isUniformPrice) ...[
                      const SizedBox(width: 6),
                      Text(
                        '— $priceText',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: isSelected
                              ? (isDark
                                  ? AmazonColors.lightGreen
                                  : AmazonColors.dealRed)
                              : (isDark
                                  ? AmazonColors.darkTextSecondary
                                  : AmazonColors.textSecondary),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _SellerBadgeHeader extends StatefulWidget {
  final String sellerId;
  final bool isVerified;

  const _SellerBadgeHeader({
    required this.sellerId,
    required this.isVerified,
  });

  @override
  State<_SellerBadgeHeader> createState() => _SellerBadgeHeaderState();
}

class _SellerBadgeHeaderState extends State<_SellerBadgeHeader> {
  Future<UserModel?>? _sellerFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sellerFuture ??= context.read<UsersService>().getUser(widget.sellerId);
  }

  @override
  void didUpdateWidget(covariant _SellerBadgeHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sellerId != widget.sellerId) {
      _sellerFuture = context.read<UsersService>().getUser(widget.sellerId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UserModel?>(
      future: _sellerFuture,
      builder: (context, snapshot) {
        final seller = snapshot.data;
        final farmDisplayName =
            seller?.farmName ?? seller?.displayName ?? 'Domaćinstvo';

        final isDark = Theme.of(context).brightness == Brightness.dark;
        final linkColor = isDark ? AmazonColors.lightGreen : AmazonColors.link;

        return InkWell(
          onTap: () => context.push('/seller/${widget.sellerId}'),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.storefront_outlined,
                  size: 15,
                  color: linkColor,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    farmDisplayName,
                    style: TextStyle(
                      color: linkColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (widget.isVerified) ...[
                  const SizedBox(width: 4),
                  const Icon(Icons.verified, size: 14, color: Colors.blue),
                ],
                if (seller != null && seller.isRegisteredProducer) ...[
                  const SizedBox(width: 6),
                  VerifiedBadge(
                    size: 24,
                    tooltip: (seller.pib != null && seller.pib!.isNotEmpty)
                        ? 'PIB: ${seller.pib}'
                        : ((seller.bpgMasked != null &&
                                seller.bpgMasked!.isNotEmpty)
                            ? 'BPG: ${seller.bpgMasked}'
                            : 'Registrovano poljoprivredno gazdinstvo'),
                  ),
                ],
                Icon(
                  Icons.chevron_right,
                  size: 15,
                  color: linkColor,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PriceAndAvailability extends StatelessWidget {
  final ProductModel product;
  final bool isDesktop;

  const _PriceAndAvailability({
    required this.product,
    required this.isDesktop,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final badgeBackground = product.isAvailable
        ? (isDark ? const Color(0xFF1E3A2F) : const Color(0xFFE8F5E9))
        : (isDark ? const Color(0xFF3A2424) : const Color(0xFFFFEBEE));
    final badgeBorderColor = product.isAvailable
        ? (isDark ? const Color(0xFF2E7D32) : const Color(0xFF245938))
        : (isDark ? const Color(0xFFC62828) : const Color(0xFFEF9A9A));
    final badgeTextColor = product.isAvailable
        ? (isDark ? const Color(0xFF81C784) : const Color(0xFF2E7D32))
        : (isDark ? const Color(0xFFE57373) : const Color(0xFFC62828));
    final availabilityLabel = product.isAvailable
        ? (product.hasStockInfo
            ? 'Na stanju (${product.availableFormatted})'
            : 'Dostupno po porudžbini')
        : 'Rasprodato';

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 6,
      children: [
        Text(
          product.priceFormatted,
          style: TextStyle(
            color: isDark ? const Color(0xFFFF6B6B) : AmazonColors.dealRed,
            fontSize: isDesktop ? 24 : 21,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.4,
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
          decoration: BoxDecoration(
            color: badgeBackground,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: badgeBorderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                product.isAvailable
                    ? Icons.check_circle_outline
                    : Icons.cancel_outlined,
                size: 13,
                color: badgeTextColor,
              ),
              const SizedBox(width: 4),
              Text(
                availabilityLabel,
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: badgeTextColor),
              ),
            ],
          ),
        ),
        if (product.salesBadgeText != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF332A15) : const Color(0xFFFFF8E7),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: isDark ? const Color(0xFF8A6D2B) : const Color(0xFFFBD88B),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.local_fire_department_rounded,
                    size: 13, color: Color(0xFFE67E22)),
                const SizedBox(width: 4),
                Text(
                  product.salesBadgeText!,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? const Color(0xFFFFCC66)
                        : const Color(0xFFB7791F),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ProductSpecsCard extends StatelessWidget {
  final ProductModel product;
  const _ProductSpecsCard({required this.product});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedLocation =
        product.location.isNotEmpty ? product.location : 'Srbija';
    final resolvedPickup = product.pickupOptions.isNotEmpty
        ? product.pickupOptions.join(', ')
        : 'Dogovor';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E2024) : const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? AmazonColors.darkBorder : AmazonColors.borderGray,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _SpecTile(
                  icon: Icons.shopping_basket_outlined,
                  label: 'Minimalno',
                  value: product.minOrderFormatted,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SpecTile(
                  icon: Icons.tune,
                  label: 'Korak',
                  value: product.formatQuantity(product.quantityStep),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(
            height: 1,
            thickness: 1,
            color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _SpecTile(
                  icon: Icons.location_on_outlined,
                  label: 'Lokacija',
                  value: resolvedLocation,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SpecTile(
                  icon: Icons.local_shipping_outlined,
                  label: 'Preuzimanje',
                  value: resolvedPickup,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpecTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _SpecTile({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(
            icon,
            size: 15,
            color: isDark ? AmazonColors.darkTextPrimary : AmazonColors.textSecondary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? AmazonColors.darkTextPrimary : AmazonColors.textPrimary,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
