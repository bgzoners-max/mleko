import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design_system.dart';
import '../../core/utils/error_messages.dart';
import '../../models/product_model.dart';
import '../../providers/app_state.dart';
import '../../services/catalog/products_service.dart';

/// Kompaktna administratorska traka na stranici proizvoda koja omogućava
/// administratoru da jednim klikom privremeno skloni sporan proizvod iz prodaje
/// (`available_now = false`) ili ga vrati u prodaju, bez ulaska u SQL Editor.
class ProductAdminModerationBar extends StatefulWidget {
  final ProductModel product;
  final VoidCallback onStatusChanged;

  const ProductAdminModerationBar({
    super.key,
    required this.product,
    required this.onStatusChanged,
  });

  @override
  State<ProductAdminModerationBar> createState() =>
      _ProductAdminModerationBarState();
}

class _ProductAdminModerationBarState extends State<ProductAdminModerationBar> {
  bool _submitting = false;

  Future<void> _toggleAvailability() async {
    if (_submitting) return;
    final nextAvailable = !widget.product.availableNow;

    if (!nextAvailable) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Privremeno sakrij proizvod?'),
          content: Text(
            'Proizvod „${widget.product.name}” biće označen kao nedostupan, '
            'pa kupci neće moći da ga poruče dok prodavac ili administrator '
            'ne ispravi podatke i ponovo ga uključi.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Odustani'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Sakrij iz prodaje'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _submitting = true);
    try {
      await context.read<ProductsService>().updateAvailableNow(
            widget.product.id,
            nextAvailable,
            sellerId: widget.product.sellerId,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nextAvailable
                ? 'Proizvod je ponovo aktivan u prodaji.'
                : 'Proizvod je privremeno skriven iz prodaje.',
          ),
        ),
      );
      widget.onStatusChanged();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(friendlyError(e)),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin =
        context.select<AppState, bool>((s) => s.user?.isAdmin == true);
    if (!isAdmin) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final available = widget.product.availableNow;
    final bgColor = available
        ? (isDark ? AmazonColors.darkCard : const Color(0xFFFFF8E1))
        : (isDark ? const Color(0xFF3B1A1A) : const Color(0xFFFFEBEE));
    final borderColor = available
        ? (isDark
            ? AmazonColors.amber.withValues(alpha: 0.45)
            : AmazonColors.amber.withValues(alpha: 0.5))
        : (isDark
            ? AmazonColors.badgeRed.withValues(alpha: 0.7)
            : AmazonColors.badgeRed.withValues(alpha: 0.45));

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.admin_panel_settings_outlined,
                size: 20,
                color: available
                    ? AmazonColors.getAmber(context)
                    : AmazonColors.getDealRed(context),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  available
                      ? 'Admin: Proizvod je aktivan u prodaji'
                      : 'Admin: Proizvod je skriven iz prodaje (nedostupan)',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          FilledButton.tonalIcon(
            onPressed: _submitting ? null : _toggleAvailability,
            icon: _submitting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    available
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                  ),
            label: Text(
              available ? 'Privremeno sakrij iz prodaje' : 'Vrati u prodaju',
            ),
          ),
        ],
      ),
    );
  }
}
