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
          cardHeight = 128.0;
        } else if (scaledFontSize >= 13.5) {
          cardHeight = 116.0;
        } else {
          cardHeight = 104.0;
        }

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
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

/// Vizuelna karta kategorije: velika ikona u boji kategorije na vrhu,
/// naziv ispod, opcionalni broj proizvoda i zamireni hover efekat.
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

  int? _productCount(dynamic cat) {
    if (cat is Map) {
      final v = cat['productCount'] ?? cat['count'] ?? cat['products_count'];
      if (v != null) return int.tryParse(v.toString());
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cat = widget.category;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final catColor = getFoodCategoryColor(cat.name);
    final surface = isDark ? AmazonColors.darkCard : AmazonColors.cardWhite;
    final tint = Color.alphaBlend(
      catColor.withValues(alpha: isDark ? 0.10 : 0.06),
      surface,
    );
    final count = _productCount(cat);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 180);

    return Semantics(
      button: true,
      label:
          'Kategorija ${cat.name}${count != null ? ', $count proizvoda' : ''}',
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOutCubic,
        transformAlignment: Alignment.center,
        transform: Matrix4.diagonal3Values(
          _hovered ? 1.04 : 1.0,
          _hovered ? 1.04 : 1.0,
          1.0,
        ),
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _hovered
                ? catColor.withValues(alpha: 0.75)
                : (isDark ? AmazonColors.darkBorder : AmazonColors.borderGray),
            width: _hovered ? 1.4 : 1.0,
          ),
          boxShadow: AmazonColors.getCardShadow(context, isHovered: _hovered),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onHover: _setHovered,
            onTap: () => context.push('/categories/${cat.id}', extra: cat),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          catColor.withValues(alpha: 0.22),
                          catColor.withValues(alpha: 0.08),
                        ],
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: catColor.withValues(alpha: 0.30),
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: catColor.withValues(alpha: 0.18),
                          blurRadius: _hovered ? 12 : 8,
                          offset: Offset(0, _hovered ? 4 : 2),
                        ),
                      ],
                    ),
                    child: Center(
                      child: buildCategoryIcon(
                        cat.icon,
                        size: 22,
                        color: catColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    cat.name,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                      color: isDark
                          ? AmazonColors.darkTextPrimary
                          : AmazonColors.textPrimary,
                      height: 1.2,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (count != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      '$count proizvoda',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9.5,
                        color: isDark
                            ? AmazonColors.darkTextSecondary
                            : AmazonColors.textSecondary,
                        height: 1.1,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
