import 'package:flutter/material.dart';

import '../../core/design_system.dart';
import '../../core/responsive.dart';
import '../../models/product_model.dart';
import '../app_network_image.dart';
import '../product_card_parts.dart';
import '../rustic_image_placeholder.dart';
import 'full_screen_image_viewer.dart';

class ProductImageGallery extends StatefulWidget {
  final ProductModel product;
  final double height;

  const ProductImageGallery({
    super.key,
    required this.product,
    required this.height,
  });

  @override
  State<ProductImageGallery> createState() => _ProductImageGalleryState();
}

class _ProductImageGalleryState extends State<ProductImageGallery> {
  late PageController _pageController;
  int _pageIndex = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasMultipleImages = widget.product.imageUrls.length > 1;
    final isTablet = Breakpoints.isTabletOrLarger(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final stageBg = isDark ? AmazonColors.darkCard : const Color(0xFFF3EFE5);

    return Column(
      children: [
        Container(
          decoration: BoxDecoration(
            color: stageBg,
            borderRadius: BorderRadius.circular(AppDesign.radiusL),
            border: Border.all(color: AmazonColors.getBorder(context)),
            boxShadow: AmazonColors.getCardShadow(context),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              SizedBox(
                height: widget.height,
                width: double.infinity,
                child: widget.product.imageUrls.isEmpty
                    ? const RusticImagePlaceholder()
                    : PageView.builder(
                        controller: _pageController,
                        onPageChanged: (i) => setState(() => _pageIndex = i),
                        itemCount: widget.product.imageUrls.length,
                        itemBuilder: (_, i) => _GalleryKeepAliveItem(
                          child: MouseRegion(
                            cursor: SystemMouseCursors.zoomIn,
                            child: GestureDetector(
                              onTap: () {
                                Navigator.of(context).push(
                                  PageRouteBuilder(
                                    opaque: false,
                                    barrierColor: Colors.black87,
                                    barrierDismissible: true,
                                    pageBuilder: (BuildContext context, _, __) {
                                      return FullScreenImageViewer(
                                        productId: widget.product.id,
                                        imageUrls: widget.product.imageUrls,
                                        initialIndex: i,
                                      );
                                    },
                                    transitionsBuilder: (context, animation,
                                        secondaryAnimation, child) {
                                      return FadeTransition(
                                          opacity: animation, child: child);
                                    },
                                  ),
                                );
                              },
                              child: Center(
                                child: i == 0
                                    ? Hero(
                                        tag:
                                            'product_image_${widget.product.id}_0',
                                        child: AppNetworkImage(
                                          imageUrl: widget.product.imageUrls[i],
                                          width: double.infinity,
                                          height: widget.height,
                                          fit: BoxFit.contain,
                                          memCacheWidth: 800,
                                          fadeInDuration: Duration.zero,
                                          placeholder:
                                              const ProductImageLoadingPlaceholder(),
                                          errorWidget:
                                              const RusticImagePlaceholder(),
                                        ),
                                      )
                                    : AppNetworkImage(
                                        imageUrl: widget.product.imageUrls[i],
                                        width: double.infinity,
                                        height: widget.height,
                                        fit: BoxFit.contain,
                                        memCacheWidth: 800,
                                        fadeInDuration: Duration.zero,
                                        placeholder:
                                            const ProductImageLoadingPlaceholder(),
                                        errorWidget:
                                            const RusticImagePlaceholder(),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
              if (widget.product.imageUrls.isNotEmpty)
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AmazonColors.darkNavy.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.fullscreen_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                          if (hasMultipleImages) ...[
                            const SizedBox(width: 5),
                            Text(
                              '${_pageIndex + 1} / ${widget.product.imageUrls.length}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              if (isTablet && hasMultipleImages) ...[
                Positioned(
                  left: 12,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _GalleryNavArrow(
                      icon: Icons.chevron_left_rounded,
                      tooltip: 'Prethodna slika',
                      enabled: _pageIndex > 0,
                      onPressed: () => _pageController.previousPage(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _GalleryNavArrow(
                      icon: Icons.chevron_right_rounded,
                      tooltip: 'Sledeća slika',
                      enabled: _pageIndex < widget.product.imageUrls.length - 1,
                      onPressed: () => _pageController.nextPage(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (hasMultipleImages) _buildGalleryThumbnails(widget.product),
      ],
    );
  }

  Widget _buildGalleryThumbnails(ProductModel product) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 180);

    return Container(
      height: 84,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              product.imageUrls.length,
              (i) {
                final isSelected = _pageIndex == i;
                return MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _pageController.animateToPage(
                      i,
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                    ),
                    child: AnimatedScale(
                      scale: isSelected ? 1.05 : 0.96,
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      child: AnimatedContainer(
                        duration: duration,
                        width: 58,
                        height: 58,
                        margin: EdgeInsets.only(
                          left: i == 0 ? 12 : 5,
                          right: i == product.imageUrls.length - 1 ? 12 : 5,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AmazonColors.darkCard
                              : const Color(0xFFF3EFE5),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: isSelected
                                ? AmazonColors.amber
                                : AmazonColors.getBorder(context),
                            width: isSelected ? 2.2 : 1.0,
                          ),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: AmazonColors.amber
                                        .withValues(alpha: 0.35),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ]
                              : null,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8.5),
                          child: AnimatedOpacity(
                            opacity: isSelected ? 1.0 : 0.72,
                            duration: duration,
                            child: AppNetworkImage.thumbnail(
                              imageUrl: product.imageUrls[i],
                              width: 58,
                              height: 58,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _GalleryNavArrow extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onPressed;

  const _GalleryNavArrow({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: enabled ? 1.0 : 0.35,
      duration: const Duration(milliseconds: 160),
      child: Container(
        decoration: BoxDecoration(
          color: AmazonColors.darkNavy.withValues(alpha: 0.72),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.22),
            width: 0.9,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: IconButton(
          icon: Icon(icon, color: Colors.white, size: 28),
          onPressed: enabled ? onPressed : null,
          tooltip: tooltip,
        ),
      ),
    );
  }
}

class _GalleryKeepAliveItem extends StatefulWidget {
  final Widget child;
  const _GalleryKeepAliveItem({required this.child});

  @override
  State<_GalleryKeepAliveItem> createState() => _GalleryKeepAliveItemState();
}

class _GalleryKeepAliveItemState extends State<_GalleryKeepAliveItem>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

