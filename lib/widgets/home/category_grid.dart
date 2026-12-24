import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../constants/amazon_theme.dart';
import '../category_icon.dart';

class CategoryGrid extends StatelessWidget {
  final List topCategories;
  final bool isWide;

  const CategoryGrid({
    super.key,
    required this.topCategories,
    required this.isWide,
  });

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final scaledFontSize = textScaler.scale(12.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final int crossAxisCount;
        if (width >= 1100) {
          crossAxisCount = 5;
        } else if (width >= 820) {
          crossAxisCount = 4;
        } else if (width >= 540) {
          crossAxisCount = 3;
        } else {
          crossAxisCount = 2;
        }

        final double cardHeight;
        if (scaledFontSize >= 16.5) {
          cardHeight = 54.0;
        } else if (scaledFontSize >= 13.5) {
          cardHeight = 46.0;
        } else {
          cardHeight = 42.0;
        }

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            mainAxisExtent: cardHeight,
          ),
          itemCount: topCategories.length,
          itemBuilder: (context, index) =>
              _CategoryTile(category: topCategories[index]),
        );
      },
    );
  }
}

/// Pločica kategorije sa blagim tonom boje kategorije, hover "podizanjem" i
/// naglašenim okvirom u boji kategorije.
class _CategoryTile extends StatefulWidget {
  final dynamic category;

  const _CategoryTile({required this.category});

  @override
  State<_CategoryTile> createState() => _CategoryTileState();
}

class _CategoryTileState extends State<_CategoryTile> {
  bool _hovered = false;

  void _setHovered(bool value) {
    if (_hovered != value) setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final cat = widget.category;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final catColor = getFoodCategoryColor(cat.name);
    final surface = isDark ? AmazonColors.darkCard : AmazonColors.cardWhite;
    final tint = Color.alphaBlend(
      catColor.withValues(alpha: isDark ? 0.12 : 0.07),
      surface,
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 170);

    return Semantics(
      button: true,
      label: 'Kategorija ${cat.name}',
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _hovered ? -2.0 : 0, 0),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [tint, surface],
            stops: const [0.0, 0.85],
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: _hovered
                ? catColor.withValues(alpha: 0.6)
                : (isDark ? AmazonColors.darkBorder : AmazonColors.borderGray),
            width: 1.0,
          ),
          boxShadow: AmazonColors.getCardShadow(context, isHovered: _hovered),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onHover: _setHovered,
            onTap: () => context.push('/categories/${cat.id}', extra: cat),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  AnimatedScale(
                    scale: _hovered ? 1.1 : 1.0,
                    duration: duration,
                    curve: Curves.easeOutBack,
                    child: Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            catColor.withValues(alpha: 0.24),
                            catColor.withValues(alpha: 0.10),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: catColor.withValues(alpha: 0.28),
                          width: 0.8,
                        ),
                      ),
                      child: buildCategoryIcon(
                        cat.icon,
                        size: 15,
                        color: catColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      cat.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 11.5,
                        color: isDark
                            ? AmazonColors.darkTextPrimary
                            : AmazonColors.textPrimary,
                        height: 1.15,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
