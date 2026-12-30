import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/design_system.dart';
import '../../providers/app_settings_provider.dart';
import '../../providers/classifieds_provider.dart';
import '../../utils/animations.dart';
import '../common/santa_hat_overlay.dart';
import 'desktop_hero_badges.dart';

/// Inspirativan, topao i moderan Desktop Hero Banner za Domaći Market.
///
/// Prikazuje:
/// 1. Autentičnu seosku fotografiju u pozadini sa toplim šumskim prelivom
/// 2. Sezonski pečat (rotoirani tag u gornjem levom uglu)
/// 3. Eyebrow bedž sa garancijom domaćeg porekla
/// 4. Zanatski Bitter naslov i podnaslov misije platforme
/// 5. Primarna CTA dugmad (Istraži hranu, Mali oglasi, Mapa gazdinstava)
/// 6. 3 ključna stuba poverenja (100% Prirodno, Direktno od Proizvođača, Dostava/Preuzimanje)
/// 7. Brze tagove / prečice za najtraženije domaće proizvode
///
/// [scrollController] je opcionalan. Ako se prosledi, pozadinska slika
/// prati skrol sa subtilnim parallax efektom. Ako se ne prosledi, slika
/// ima subtilan auto-floating efekat.
class DesktopHeroBanner extends StatefulWidget {
  final VoidCallback? onExploreFood;
  final VoidCallback? onExploreClassifieds;
  final ValueChanged<String>? onSearchTag;
  final ScrollController? scrollController;

  const DesktopHeroBanner({
    super.key,
    this.onExploreFood,
    this.onExploreClassifieds,
    this.onSearchTag,
    this.scrollController,
  });

  @override
  State<DesktopHeroBanner> createState() => _DesktopHeroBannerState();
}

class _DesktopHeroBannerState extends State<DesktopHeroBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatController;
  late final Animation<double> _floatAnimation;
  double _scrollOffset = 0.0;
  bool _animationsDisabled = false;

  void _onScroll() {
    final controller = widget.scrollController;
    if (!mounted || controller == null || !controller.hasClients) return;
    final nextOffset = controller.offset;
    if ((nextOffset - _scrollOffset).abs() > 0.5) {
      setState(() => _scrollOffset = nextOffset);
    }
  }

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
    _floatAnimation = Tween<double>(begin: -6.0, end: 6.0).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );
    widget.scrollController?.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disabled = MediaQuery.disableAnimationsOf(context);
    if (disabled != _animationsDisabled ||
        (!disabled && !_floatController.isAnimating && widget.scrollController == null)) {
      _animationsDisabled = disabled;
      if (disabled || widget.scrollController != null) {
        _floatController.stop();
      } else {
        _floatController.repeat(reverse: true);
      }
    }
  }

  @override
  void didUpdateWidget(covariant DesktopHeroBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController?.removeListener(_onScroll);
      widget.scrollController?.addListener(_onScroll);
      if (widget.scrollController != null) {
        _floatController.stop();
      } else if (!_animationsDisabled && !_floatController.isAnimating) {
        _floatController.repeat(reverse: true);
      }
    }
  }

  @override
  void dispose() {
    widget.scrollController?.removeListener(_onScroll);
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isCompactDesktop = width < 1280;

    return FadeInSlide(
      delay: const Duration(milliseconds: 100),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AmazonColors.getBorder(context),
            width: 1.2,
          ),
          boxShadow: AmazonColors.getCardShadow(context),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // 1. Pozadinska fotografija sa parallax / floating efektom (blagi overscale da nema prazne ivice)
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _floatAnimation,
                builder: (context, child) {
                  final parallaxY = _animationsDisabled
                      ? 0.0
                      : (widget.scrollController != null
                          ? -(_scrollOffset * 0.2).clamp(-14.0, 14.0)
                          : _floatAnimation.value);
                  return Transform.scale(
                    scale: 1.08,
                    child: Transform.translate(
                      offset: Offset(0, parallaxY),
                      child: child,
                    ),
                  );
                },
                child: Image.asset(
                  'assets/images/hero_farm_banner.webp',
                  fit: BoxFit.cover,
                  alignment: Alignment.centerRight,
                  errorBuilder: (context, error, stackTrace) => Container(
                    color: AmazonColors.darkNavy,
                  ),
                ),
              ),
            ),

            // 2. Sezonski pečat u gornjem desnom uglu (ne preklapa eyebrow bedž levo)
            Positioned(
              top: isCompactDesktop ? 16 : 20,
              right: isCompactDesktop ? 16 : 24,
              child: const DesktopHeroSeasonalTag(),
            ),

            // 2a. 3D Deda Mraz sa korpom domaćih proizvoda u desnom delu banera (15. dec – 15. jan)
            if (width >= 1060)
              Positioned(
                right: isCompactDesktop ? 14 : 28,
                bottom: isCompactDesktop ? 10 : 14,
                child: HolidaySantaHeroMascot(
                  size: isCompactDesktop ? 144 : 176,
                ),
              ),

            // 3. Višeslojni preliv za maksimalnu čitljivost teksta
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Color(0xF7142419), // ~97% pokrivenosti levo
                      Color(0xE8142419), // ~91%
                      Color(0x9E142419), // ~62%
                      Color(0x28142419), // ~16% desno
                    ],
                    stops: [0.0, 0.40, 0.68, 1.0],
                  ),
                ),
              ),
            ),

            // 2b. Topli "izlazeće sunce" odsjaj u gornjem desnom uglu
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.85, -0.95),
                      radius: 0.95,
                      colors: [
                        AmazonColors.amberLight.withValues(alpha: 0.24),
                        AmazonColors.amber.withValues(alpha: 0.07),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.45, 1.0],
                    ),
                  ),
                ),
              ),
            ),

            // 3. Suptilni vertikalni preliv odozdo za stubove poverenja
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.45),
                    ],
                    stops: const [0.65, 1.0],
                  ),
                ),
              ),
            ),

            // 4. Glavni sadržaj banera
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isCompactDesktop ? 24 : 32,
                vertical: isCompactDesktop ? 18 : 22,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Eyebrow bedž — prvi u sekvenci (delay 0)
                  FadeInSlide(
                    delay: const Duration(milliseconds: 0),
                    child: _buildEyebrowBadge(),
                  ),
                  const SizedBox(height: 10),

                  // Glavni zanatski Bitter naslov (delay 150ms)
                  FadeInSlide(
                    delay: const Duration(milliseconds: 150),
                    offset: const Offset(0, 0.12),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isCompactDesktop ? 620 : 720,
                      ),
                      child: Text(
                        'Direktno sa srpskih gazdinstava na vašu trpezu',
                        style: AppFonts.display(
                          Colors.white,
                          fontSize: isCompactDesktop ? 24 : 30,
                          fontWeight: FontWeight.w700,
                          height: 1.18,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Podnaslov sa misijom (delay 250ms)
                  FadeInSlide(
                    delay: const Duration(milliseconds: 250),
                    offset: const Offset(0, 0.12),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isCompactDesktop ? 560 : 660,
                      ),
                      child: Text(
                        'Upoznaj porodična gazdinstva, podrži domaću proizvodnju. Uživajte u pravim ukusima!',
                        style: TextStyle(
                          fontSize: isCompactDesktop ? 13.0 : 14.0,
                          height: 1.4,
                          color: Colors.white.withValues(alpha: 0.92),
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Akciona dugmad (CTA) — pulse ring na primarnom dugmetu (delay 350ms)
                  FadeInSlide(
                    delay: const Duration(milliseconds: 350),
                    offset: const Offset(0, 0.1),
                    child: _buildActionButtons(context, isCompactDesktop: isCompactDesktop),
                  ),
                  const SizedBox(height: 14),

                  // Brzi tagovi / popularno (delay 450ms)
                  FadeInSlide(
                    delay: const Duration(milliseconds: 450),
                    offset: const Offset(0, 0.1),
                    child: _buildQuickTags(context),
                  ),
                  const SizedBox(height: 16),

                  // Linija razdvajanja
                  Container(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.15),
                  ),
                  const SizedBox(height: 14),

                  // 3 Stuba poverenja (Trust Badges) — poslednji (delay 550ms)
                  FadeInSlide(
                    delay: const Duration(milliseconds: 550),
                    offset: const Offset(0, 0.1),
                    child: DesktopHeroTrustBadges(
                      isCompactDesktop: isCompactDesktop,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Eyebrow Bedž ---
  Widget _buildEyebrowBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.28),
          width: 0.9,
        ),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.eco_rounded,
            size: 14,
            color: AmazonColors.amberLight,
          ),
          SizedBox(width: 6),
          Text(
            '100% DOMAĆA HRANA',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  // --- Akciona Dugmad (CTA) ---
  Widget _buildActionButtons(
    BuildContext context, {
    required bool isCompactDesktop,
  }) {
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Primarno dugme: Istraži ponudu hrane (medeni gradijent + sjaj + pulse ring)
        PulseAnimation(
          scale: 1.02,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AmazonColors.amber, AmazonColors.amberHover],
              ),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: AmazonColors.amber.withValues(alpha: 0.38),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ElevatedButton.icon(
          onPressed: () {
            if (widget.onExploreFood != null) {
              widget.onExploreFood!();
            } else {
              context.read<AppSettingsProvider>().setMarketMode(MarketMode.foodMarket);
              context.read<ClassifiedsProvider>().clearFilters();
              context.go('/');
            }
          },
          icon: const Icon(Icons.shopping_basket_outlined, size: 18),
          label: const Text(
            'Istraži ponudu hrane',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
              letterSpacing: 0.1,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            elevation: 0,
            shadowColor: Colors.transparent,
            padding: EdgeInsets.symmetric(
              horizontal: isCompactDesktop ? 18 : 22,
              vertical: isCompactDesktop ? 12 : 14,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        ),
        ),

        // Sekundarno dugme: Mali oglasi
        OutlinedButton.icon(
          onPressed: () {
            if (widget.onExploreClassifieds != null) {
              widget.onExploreClassifieds!();
            } else {
              context.read<AppSettingsProvider>().setMarketMode(MarketMode.classifieds);
              context.go('/classifieds');
            }
          },
          icon: const Icon(Icons.storefront_outlined, size: 18),
          label: const Text(
            'Mali oglasi',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
          style: OutlinedButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: 0.12),
            foregroundColor: Colors.white,
            side: BorderSide(
              color: Colors.white.withValues(alpha: 0.4),
              width: 1.1,
            ),
            padding: EdgeInsets.symmetric(
              horizontal: isCompactDesktop ? 16 : 20,
              vertical: isCompactDesktop ? 12 : 14,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),

        // Tercijarno dugme: Mapa gazdinstava
        TextButton.icon(
          onPressed: () => context.push('/sellers-map'),
          icon: const Icon(
            Icons.map_outlined,
            size: 17,
            color: AmazonColors.amberLight,
          ),
          label: const Text(
            'Interaktivna mapa gazdinstava',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: 13,
              decoration: TextDecoration.underline,
              decorationColor: AmazonColors.amberLight,
            ),
          ),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
        ),
      ],
    );
  }

  // --- Brzi Tagovi / Popularne Pretrage ---
  Widget _buildQuickTags(BuildContext context) {
    final tags = [
      {'emoji': '🧀', 'label': 'Sir & Kajmak', 'category': 'Sir i kačkavalj'},
      {'emoji': '🍯', 'label': 'Domaći med', 'category': 'Med'},
      {
        'emoji': '🥩',
        'label': 'Suvo meso & pršut',
        'category': 'Ostalo meso i mesni proizvodi',
      },
      {'emoji': '🫙', 'label': 'Zimnica & Ajvar', 'category': 'Ajvar i ljutenica'},
      {'emoji': '🍎', 'label': 'Domaće voće', 'category': 'Sveže voće'},
      {'emoji': '🚜', 'label': 'Traktori & delovi', 'category': 'classifieds:poljoprivreda'},
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          'Popularno:',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: Colors.white.withValues(alpha: 0.75),
          ),
        ),
        ...tags.map((t) {
          final label = t['label']!;
          final emoji = t['emoji']!;
          final category = t['category']!;

          return InkWell(
            onTap: () {
              if (widget.onSearchTag != null) {
                widget.onSearchTag!(category);
              } else {
                if (category.startsWith('classifieds:')) {
                  final slug = category.substring('classifieds:'.length);
                  context
                      .read<AppSettingsProvider>()
                      .setMarketMode(MarketMode.classifieds);
                  context.go('/classifieds?category=$slug');
                } else {
                  context.push(
                    '/search?category=${Uri.encodeComponent(category)}',
                  );
                }
              }
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.22),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(emoji, style: const TextStyle(fontSize: 12)),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.95),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
