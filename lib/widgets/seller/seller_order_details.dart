import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/order_item_model.dart';
import '../../models/product_model.dart';
import '../../services/orders/order_services.dart';

/// Status bedž porudžbine prodavca.
class SellerOrderStatusChip extends StatelessWidget {
  final String label;

  const SellerOrderStatusChip({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = switch (label) {
      'Na čekanju' => Colors.orange,
      'Poslato' => Colors.teal,
      'Prihvaćeno' => Colors.blue,
      'Odbijeno' => Colors.red,
      'Isporučeno' => Colors.green,
      'Arhivirano' => Colors.brown,
      _ => Colors.grey,
    };
    final fg = isDark ? base.shade200 : base.shade800;
    return Chip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
      backgroundColor: base.withValues(alpha: isDark ? 0.24 : 0.14),
      side: BorderSide(color: base.withValues(alpha: isDark ? 0.5 : 0.35)),
      visualDensity: VisualDensity.compact,
    );
  }
}

/// Jedan red detalja porudžbine (adresa, grad, telefon...).
class SellerOrderDetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Widget? trailing;

  const SellerOrderDetailRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.grey.shade600),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style:
                        TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                Text(value, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Stavke porudžbine (lazy load po orderId).
class SellerOrderItemsSection extends StatefulWidget {
  final String orderId;

  const SellerOrderItemsSection({super.key, required this.orderId});

  @override
  State<SellerOrderItemsSection> createState() =>
      _SellerOrderItemsSectionState();
}

class _SellerOrderItemsSectionState extends State<SellerOrderItemsSection> {
  late Future<List<OrderItemModel>> _itemsFuture;

  @override
  void initState() {
    super.initState();
    _itemsFuture = context.read<OrdersService>().getOrderItems(widget.orderId);
  }

  @override
  void didUpdateWidget(covariant SellerOrderItemsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderId != widget.orderId) {
      _itemsFuture =
          context.read<OrdersService>().getOrderItems(widget.orderId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<OrderItemModel>>(
      future: _itemsFuture,
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final items = snap.data!;
        final totalLabel = OrderItemModel.totalQuantityLabel(items);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (totalLabel.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  totalLabel,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                ),
              ),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.inventory_2,
                        size: 18, color: Colors.grey.shade600),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.productName,
                              style: Theme.of(context).textTheme.bodyMedium),
                          Text(
                            ProductModel.formatQuantityWithUnit(
                                item.quantityKg, item.unitType),
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
