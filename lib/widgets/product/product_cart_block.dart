import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../constants/amazon_theme.dart';
import '../../core/haptic.dart';
import '../../models/product_model.dart';
import '../../providers/app_state.dart';
import '../../providers/cart_provider.dart';
import '../../services/services.dart';
import '../../utils/quantity_engine.dart';
import '../bounce_tap_button.dart';
import 'seller_chat_button.dart';
import 'seller_inline_cart_section.dart';

class ProductCartBlock extends StatefulWidget {
  final ProductModel product;
  final bool desktopMode;

  const ProductCartBlock({
    super.key,
    required this.product,
    this.desktopMode = false,
  });

  @override
  State<ProductCartBlock> createState() => _ProductCartBlockState();
}

class _ProductCartBlockState extends State<ProductCartBlock> {
  late double _quantity;
  bool _isAdding = false;

  @override
  void initState() {
    super.initState();
    _quantity = widget.product.minOrderKg > 0 ? widget.product.minOrderKg : 1.0;
  }

  @override
  void didUpdateWidget(covariant ProductCartBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.product.id != widget.product.id ||
        oldWidget.product.minOrderKg != widget.product.minOrderKg) {
      _quantity =
          widget.product.minOrderKg > 0 ? widget.product.minOrderKg : 1.0;
    }
  }

  Future<void> _addToCart() async {
    if (_isAdding) return;
    _isAdding = true;

    try {
      final user = context.read<AppState>().user;
      final isGuest = user == null || user.isGuest;
      if (!isGuest && user.id == widget.product.sellerId) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ne možete dodati sopstveni proizvod u korpu.'),
          ),
        );
        return;
      }

      final cart = context.read<CartProvider>();
      final result = await ErrorHandlerService().executeWithResult(
        'Add to cart',
        () => cart.addForSeller(
          sellerId: widget.product.sellerId,
          productId: widget.product.cartKey,
          quantity: _quantity,
          product: widget.product,
        ),
      );

      if (!mounted) return;

      if (result.isSuccess) {
        unawaited(AnalyticsService().logAddToCart(widget.product, _quantity));
        final isWideLayout = MediaQuery.of(context).size.width >= 800;
        final selectedVariant = widget.product.selectedVariant;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              selectedVariant != null
                  ? 'Dodato u korpu: ${selectedVariant.label} (${widget.product.formatQuantity(_quantity)}).'
                  : 'Dodato u korpu (${widget.product.formatQuantity(_quantity)}).',
            ),
            action: SnackBarAction(
              label: isGuest ? 'Korpa' : 'Pregled',
              onPressed: () => context.push(
                isGuest
                    ? '/cart'
                    : '/checkout-seller/${widget.product.sellerId}',
              ),
            ),
            behavior: isWideLayout
                ? SnackBarBehavior.floating
                : SnackBarBehavior.fixed,
            width: isWideLayout ? 420 : null,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.error?.getUserMessage() ?? 'Greška pri dodavanju u korpu.',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isAdding = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final product = widget.product;
    final isDesktop = widget.desktopMode;
    final totalPrice = product.totalPriceForQuantity(_quantity);
    final cartCount = context.select<CartProvider, int>((c) => c.count);

    final cartButton = SizedBox(
      height: 46,
      child: BounceTapButton(
        onPressed: () => withHaptic(() => _addToCart(), medium: true),
        builder: (onPressed) => ElevatedButton.icon(
          onPressed: onPressed,
          icon: const Icon(Icons.add_shopping_cart, size: 18),
          label: Text(
            'Dodaj u korpu (${totalPrice.toStringAsFixed(0)} RSD)',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AmazonColors.amberLight,
            foregroundColor: AmazonColors.darkNavy,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(
                color: AmazonColors.amberDark,
                width: 0.9,
              ),
            ),
          ),
        ),
      ),
    );

    final openCartButton = cartCount > 0
        ? SizedBox(
            height: 46,
            child: OutlinedButton.icon(
              onPressed: () => withHaptic(() => context.push('/cart')),
              icon: Icon(
                Icons.shopping_cart_outlined,
                size: 18,
                color: isDark ? AmazonColors.lightGreen : AmazonColors.green,
              ),
              label: Text(
                'Korpa ($cartCount)',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: isDark ? AmazonColors.lightGreen : AmazonColors.green,
                ),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                side: BorderSide(
                  color: isDark ? AmazonColors.lightGreen : AmazonColors.green,
                  width: 1.4,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          )
        : null;

    return Column(
      crossAxisAlignment:
          isDesktop ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (product.isAvailable)
          if (isDesktop)
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _ProductQuantityStepper(
                  quantity: _quantity,
                  minQuantity: product.minOrderKg,
                  maxQuantity: product.maxOrderQuantity,
                  step: product.quantityStep,
                  formattedQuantity: product.formatQuantity(_quantity),
                  onChanged: (newQuantity) =>
                      setState(() => _quantity = newQuantity),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 180,
                    maxWidth: 260,
                  ),
                  child: cartButton,
                ),
                if (openCartButton != null) openCartButton,
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _ProductQuantityStepper(
                      quantity: _quantity,
                      minQuantity: product.minOrderKg,
                      maxQuantity: product.maxOrderQuantity,
                      step: product.quantityStep,
                      formattedQuantity: product.formatQuantity(_quantity),
                      onChanged: (newQuantity) =>
                          setState(() => _quantity = newQuantity),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: cartButton),
                  ],
                ),
                if (openCartButton != null) ...[
                  const SizedBox(height: 8),
                  openCartButton,
                ],
              ],
            )
        else
          Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isDark ? AmazonColors.darkCard : Colors.grey.shade200,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Trenutno nedostupno za naručivanje',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
              ),
            ),
          ),
        if (product.isAvailable) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 13.5,
                color: AmazonColors.getGreen(context),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  'Bez plaćanja unapred · Direktno sa gazdinstva',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: AmazonColors.getTextSecondary(context),
                  ),
                ),
              ),
            ],
          ),
        ],
        if (!isDesktop) ...[
          const SizedBox(height: 10),
          SellerChatButton(
            productId: product.id,
            sellerId: product.sellerId,
          ),
        ],
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: SellerInlineCartSection(sellerId: product.sellerId),
        ),
      ],
    );
  }
}

class _ProductQuantityStepper extends StatelessWidget {
  final double quantity;
  final double minQuantity;
  final double maxQuantity;
  final double step;
  final String formattedQuantity;
  final ValueChanged<double> onChanged;

  const _ProductQuantityStepper({
    required this.quantity,
    required this.minQuantity,
    required this.maxQuantity,
    required this.step,
    required this.formattedQuantity,
    required this.onChanged,
  });

  void _decrease() {
    final next = quantity - step;
    final normalized = next < minQuantity
        ? minQuantity
        : QuantityEngine.normalizeQuantity(
            quantity: next,
            minQuantity: minQuantity,
            step: step,
          );
    onChanged(normalized);
  }

  void _increase() {
    final next = quantity + step;
    final normalized = next > maxQuantity
        ? maxQuantity
        : QuantityEngine.normalizeQuantity(
            quantity: next,
            minQuantity: minQuantity,
            step: step,
          );
    onChanged(normalized);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: isDark ? AmazonColors.darkCard : const Color(0xFFF7F8F9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark ? AmazonColors.darkBorder : AmazonColors.borderGray,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.remove, size: 16),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 46),
            onPressed: quantity <= minQuantity ? null : _decrease,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              formattedQuantity,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add, size: 16),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 46),
            onPressed: quantity >= maxQuantity ? null : _increase,
          ),
        ],
      ),
    );
  }
}
