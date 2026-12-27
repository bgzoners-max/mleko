import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/design_system.dart';
import '../../core/utils/action_utils.dart';
import '../../core/utils/error_messages.dart';
import '../../models/product_model.dart';
import '../../models/seller_delivery_models.dart';
import '../../models/user_model.dart';
import '../../providers/app_state.dart';
import '../../providers/cart_provider.dart';
import 'package:mleko/services/services.dart';

class SellerOrderDraftBar extends StatefulWidget {
  final String sellerId;
  final UserModel seller;

  const SellerOrderDraftBar({super.key, required this.sellerId, required this.seller});

  @override
  State<SellerOrderDraftBar> createState() => _SellerOrderDraftBarState();
}

class _SellerOrderDraftBarState extends State<SellerOrderDraftBar> {
  String? _lastSellerId;
  String? _lastDraftKey;
  Future<List<({ProductModel product, double quantity})>>? _productsFuture;

  static String _buildDraftKey(Map<String, double> draft) {
    if (draft.isEmpty) return '';
    final entries = draft.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return entries.map((e) => '${e.key}:${e.value}').join('|');
  }

  Future<List<({ProductModel product, double quantity})>> _resolveFuture(
    BuildContext context,
    String draftKey,
  ) {
    if (_productsFuture == null ||
        _lastSellerId != widget.sellerId ||
        _lastDraftKey != draftKey) {
      _lastSellerId = widget.sellerId;
      _lastDraftKey = draftKey;
      _productsFuture =
          context.read<CartProvider>().getProductsBySeller(widget.sellerId);
    }
    return _productsFuture!;
  }

  @override
  Widget build(BuildContext context) {
    final sellerId = widget.sellerId;
    final seller = widget.seller;
    final user = context.select<AppState, UserModel?>((s) => s.user);
    final canContact = user != null && !user.isGuest && user.id != sellerId;

    final draft = context.select<CartProvider, Map<String, double>>(
      (cart) => cart.getSellerDraft(sellerId),
    );
    final hasDraft = draft.isNotEmpty;
    final draftKey = _buildDraftKey(draft);

    if (!canContact && !hasDraft) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: isDark ? AmazonColors.darkCard : theme.colorScheme.surface,
          border: Border(
            top: BorderSide(
              color: isDark ? AmazonColors.darkBorder : Colors.grey.shade300,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasDraft) ...[
                  FutureBuilder<List<({ProductModel product, double quantity})>>(
                    future: _resolveFuture(context, draftKey),
                    builder: (_, snap) {
                      final items = snap.data ?? [];
                      final totalRsd = items.fold<double>(
                        0,
                        (sum, e) => sum + (e.product.pricePerKg * e.quantity),
                      );
                      final formattedTotal = totalRsd > 0
                          ? formatRsdAmount(totalRsd)
                          : null;
                      final preview = items.isEmpty
                          ? null
                          : items.take(3).map((e) => e.product.name).join(', ');
                      final suffix =
                          items.length > 3 ? ' +${items.length - 3}' : '';
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${draft.length} proizvoda u porudžbini kod ovog prodavca',
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                              if (formattedTotal != null)
                                Text(
                                  formattedTotal,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? AmazonColors.lightGreen
                                        : AmazonColors.green,
                                  ),
                                ),
                            ],
                          ),
                          if (preview != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              '$preview$suffix',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () => context.push('/checkout-seller/$sellerId'),
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('Nastavi ka porudžbini'),
                  ),
                  if (canContact) const SizedBox(height: 8),
                ],
                if (canContact)
                  Builder(
                    builder: (context) {
                      final hasPhone = seller.phone?.trim().isNotEmpty == true;
                      final chatButton = OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () async {
                          if (user.id == sellerId) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'Ne možete započeti razgovor sa samim sobom.'),
                              ),
                            );
                            return;
                          }
                          try {
                            final convId = await context
                                .read<ChatService>()
                                .getOrCreateConversation(user.id, sellerId);
                            if (context.mounted) {
                              unawaited(context.push('/chat/$convId'));
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(friendlyError(e)),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.chat_outlined),
                        label: const Text('Pošalji poruku'),
                      );
                      if (hasPhone) {
                        return Row(
                          children: [
                            Expanded(child: SellerCallButton(seller: seller)),
                            const SizedBox(width: 8),
                            Expanded(child: chatButton),
                          ],
                        );
                      }
                      return chatButton;
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SellerCallButton extends StatelessWidget {
  final UserModel seller;

  const SellerCallButton({super.key, required this.seller});

  @override
  Widget build(BuildContext context) {
    final phone = seller.phone?.trim();
    if (phone == null || phone.isEmpty) return const SizedBox.shrink();

    return FilledButton.tonalIcon(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        minimumSize: const Size(48, 48),
      ),
      onPressed: () => ActionUtils.launchCall(context, seller.phone),
      icon: const Icon(Icons.phone, size: 18), 
      label: const Text('Pozovi'),
    );
  }
}
