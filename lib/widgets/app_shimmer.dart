import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import '../core/design_system.dart';

/// Centralizovan Shimmer efekat koji se prilagođava temi aplikacije.
class AppShimmer extends StatelessWidget {
  final Widget child;

  const AppShimmer({super.key, required this.child});

  static Color getBaseColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFF212C25) : const Color(0xFFE6E0D0);
  }

  static Color getHighlightColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFF2D3B32) : const Color(0xFFF8F5EC);
  }

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: getBaseColor(context),
      highlightColor: getHighlightColor(context),
      period: const Duration(milliseconds: 1500),
      child: child,
    );
  }
}

/// Jednostavan blok za skeleton loading.
class ShimmerBlock extends StatelessWidget {
  final double width;
  final double height;
  final double borderRadius;

  const ShimmerBlock({
    super.key,
    this.width = double.infinity,
    this.height = 16.0,
    this.borderRadius = AppDesign.radiusS,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }
}

/// Skeleton za ProductCard grid stavku — vizuelno identičan pravoj kartici
/// (isti radijus, okvir, senka i raspored), pa nema "skoka" pri učitavanju.
class ProductCardSkeleton extends StatelessWidget {
  const ProductCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AmazonColors.getCardSurface(context),
        borderRadius: BorderRadius.circular(AppDesign.radiusL),
        border: Border.all(color: AmazonColors.getBorder(context)),
        boxShadow: AmazonColors.getCardShadow(context),
      ),
      clipBehavior: Clip.antiAlias,
      child: const AppShimmer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: ShimmerBlock(borderRadius: 0)),
            Padding(
              padding: EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerBlock(width: 56, height: 9, borderRadius: 4),
                  SizedBox(height: 6),
                  ShimmerBlock(width: 128, height: 13, borderRadius: 5),
                  SizedBox(height: 8),
                  ShimmerBlock(width: 84, height: 16, borderRadius: 5),
                  SizedBox(height: 8),
                  ShimmerBlock(width: 104, height: 10, borderRadius: 4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton za listu stavki u korpi ili porudžbinama.
class ListItemSkeleton extends StatelessWidget {
  const ListItemSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: AppDesign.spaceL, vertical: AppDesign.spaceS),
      child: AppShimmer(
        child: Row(
          children: [
            ShimmerBlock(width: 50, height: 50, borderRadius: AppDesign.radiusS),
            AppDesign.boxM,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerBlock(width: 150, height: 14),
                  AppDesign.boxXS,
                  ShimmerBlock(width: 100, height: 12),
                ],
              ),
            ),
            ShimmerBlock(width: 60, height: 16),
          ],
        ),
      ),
    );
  }
}
