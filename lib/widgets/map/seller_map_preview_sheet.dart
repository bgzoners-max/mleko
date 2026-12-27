import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/design_system.dart';
import '../../core/responsive.dart';
import '../app_network_image.dart';
import '../rustic_image_placeholder.dart';

/// Obogaćeni pregled gazdinstva iz mape: avatar, lokacija, verifikacija,
/// kratak opis i živi pregled do 3 aktivna proizvoda sa cenama.
class SellerMapPreviewSheet extends StatefulWidget {
  final Map<String, dynamic> seller;

  /// Opcioni loader za jedinične testove (podrazumevano čita iz Supabase-a).
  final Future<List<Map<String, dynamic>>> Function(String sellerId)?
      productsLoader;

  const SellerMapPreviewSheet({
    super.key,
    required this.seller,
    this.productsLoader,
  });

  @override
  State<SellerMapPreviewSheet> createState() => _SellerMapPreviewSheetState();
}

class _SellerMapPreviewSheetState extends State<SellerMapPreviewSheet> {
  late final Future<List<Map<String, dynamic>>> _productsFuture;

  @override
  void initState() {
    super.initState();
    final sellerId = (widget.seller['id'] ?? '').toString();
    _productsFuture = widget.productsLoader != null
        ? widget.productsLoader!(sellerId)
        : _fetchSellerProducts(sellerId);
  }

  Future<List<Map<String, dynamic>>> _fetchSellerProducts(
    String sellerId,
  ) async {
    if (sellerId.isEmpty) return const [];
    try {
      final rows = await Supabase.instance.client
          .from('products')
          .select('id, name, price_per_kg, unit_type, image_urls')
          .eq('seller_id', sellerId)
          .eq('available_now', true)
          .order('created_at', ascending: false)
          .limit(4);
      return List<Map<String, dynamic>>.from(rows as List);
    } catch (_) {
      return const [];
    }
  }

  String _formatPrice(dynamic raw) {
    final numVal = raw is num ? raw.toDouble() : double.tryParse('$raw');
    if (numVal == null) return '';
    final rounded = numVal.round().toString();
    return rounded.replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final seller = widget.seller;
    final farmName =
        (seller['farm_name'] ?? seller['location'] ?? 'Domaće gazdinstvo')
            .toString();
    final locationText = (seller['city'] ?? seller['location'] ?? '').toString();
    final imageUrl = seller['profile_image_url'] as String?;
    final isVerified = seller['is_verified'] == true;
    final story = (seller['seller_story'] as String?)?.trim() ?? '';
    final hasImage = imageUrl != null && imageUrl.isNotEmpty;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: Breakpoints.compactModalMaxWidth,
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AmazonColors.darkBorder
                          : AmazonColors.borderGray,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isVerified
                              ? AmazonColors.amber
                              : AmazonColors.getLink(context),
                          width: 2,
                        ),
                      ),
                      child: ClipOval(
                        child: hasImage
                            ? AppNetworkImage.profileSmall(
                                imageUrl: imageUrl,
                                width: 53,
                                height: 53,
                              )
                            : Container(
                                color: AmazonColors.darkNavy,
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.storefront_rounded,
                                  color: AmazonColors.amberLight,
                                  size: 26,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  farmName,
                                  style: AppFonts.display(
                                    AmazonColors.getTextPrimary(context),
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isVerified) ...[
                                const SizedBox(width: 5),
                                Icon(
                                  Icons.verified,
                                  size: 16,
                                  color: AmazonColors.getLink(context),
                                ),
                              ],
                            ],
                          ),
                          if (locationText.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 14,
                                  color: AmazonColors.getTextSecondary(context),
                                ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    locationText,
                                    style: TextStyle(
                                      color:
                                          AmazonColors.getTextSecondary(context),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (story.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    story,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: AmazonColors.getTextSecondary(context),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 14),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _productsFuture,
                  builder: (context, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const SizedBox(
                        height: 64,
                        child: Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      );
                    }
                    final items = snap.data ?? const [];
                    if (items.isEmpty) return const SizedBox.shrink();

                    final previewItems = items.take(3).toList();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'IZ PONUDE GAZDINSTVA',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: AmazonColors.getLink(context),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 76,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: previewItems.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final item = previewItems[index];
                              final urls = item['image_urls'] as List?;
                              final imgUrl = (urls != null && urls.isNotEmpty)
                                  ? urls.first.toString()
                                  : null;
                              final price = _formatPrice(item['price_per_kg']);
                              final unit = (item['unit_type'] ?? 'kg').toString();

                              return InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () {
                                  Navigator.pop(context);
                                  context.push('/product/${item['id']}');
                                },
                                child: Container(
                                  width: 168,
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? AmazonColors.darkCanvas
                                        : AmazonColors.canvasLight,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AmazonColors.getBorder(context),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: SizedBox(
                                          width: 56,
                                          height: 62,
                                          child: imgUrl != null &&
                                                  imgUrl.isNotEmpty
                                              ? AppNetworkImage.thumbnail(
                                                  imageUrl: imgUrl,
                                                  fit: BoxFit.cover,
                                                )
                                              : const RusticImagePlaceholder(),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              (item['name'] ?? '').toString(),
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    AmazonColors.getTextPrimary(
                                                  context,
                                                ),
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            if (price.isNotEmpty) ...[
                                              const SizedBox(height: 3),
                                              Text(
                                                '$price RSD/$unit',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                  color:
                                                      AmazonColors.getDealRed(
                                                    context,
                                                  ),
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                    );
                  },
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AmazonColors.amber, AmazonColors.amberHover],
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: AmazonColors.amber.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      context.push('/seller/${seller['id']}');
                    },
                    icon: const Icon(Icons.storefront_rounded, size: 18),
                    label: const Text(
                      'Pogledaj profil i kompletnu ponudu',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      shadowColor: Colors.transparent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
