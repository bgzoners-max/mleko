import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/constants.dart';
import '../core/design_system.dart';
import '../core/responsive.dart';
import '../models/product_model.dart';
import '../models/home_products_data.dart';
import '../providers/app_settings_provider.dart';
import '../providers/app_state.dart';
import '../providers/categories_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/location_provider.dart';
import '../services/services.dart';

import '../utils/image_precache_utils.dart';
import '../widgets/sticky_search_header_delegate.dart';
import '../widgets/home/home_location_widgets.dart';
import '../widgets/home/home_mobile_app_bar.dart';
import '../widgets/home/home_wide_layout.dart';
import '../widgets/home/desktop_hero_banner.dart';
import '../widgets/home/home_narrow_top_section.dart';
import '../widgets/home/home_narrow_products_sliver.dart';
import '../widgets/home/seller_dashboard_sliver.dart';
import '../widgets/home/market_mode_switcher.dart';
import '../widgets/beta_announcement_banner.dart';
import '../widgets/app_footer.dart';
import '../widgets/skeletons/product_skeletons.dart';
import 'classifieds/classifieds_feed_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // MarketMode se vise ne cuva lokalno — citamo ga iz AppSettingsProvider
  final _refreshController = StreamController<void>.broadcast();
  ProductsService? _productsService;
  OrdersService? _ordersService;
  Stream<HomeProductsData>? _homeProductsStream;
  StreamSubscription<HomeProductsData>? _homeProductsSubscription;
  HomeProductsData? _latestHomeData;
  Future<SellerStats>? _sellerStatsFuture;
  String? _lastSellerId;
  final Set<String> _preloadedCarouselImages = <String>{};

  void _warmupCarouselImages(List<ProductModel> products) {
    warmupProductImages(
      context: context,
      products: products,
      preloadedUrls: _preloadedCarouselImages,
      isMounted: () => mounted,
      topCountWithSecondary: 4,
      maxTotalUrls: 8,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _productsService ??= context.read<ProductsService>();
    _ordersService ??= context.read<OrdersService>();
    context.read<CategoriesProvider>().load();
    final user = context.read<AppState>().user;
    if (user != null && user.isSeller && user.id != _lastSellerId) {
      _lastSellerId = user.id;
      _sellerStatsFuture = _ordersService!.getSellerStats(user.id);
    }
    final loc = Provider.of<LocationProvider>(context, listen: false);
    if (_homeProductsStream == null) {
      _homeProductsStream = _productsService!.getHomeProducts(
        regionNotifier: loc.regionNotifier,
        refreshTrigger: _refreshController.stream,
      );
      _homeProductsSubscription?.cancel();
      _homeProductsSubscription = _homeProductsStream!.listen((data) {
        if (!mounted) return;
        setState(() => _latestHomeData = data);
      });
    }
  }

  @override
  void dispose() {
    _homeProductsSubscription?.cancel();
    _refreshController.close();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    final categories = context.read<CategoriesProvider>();
    _refreshController.add(null);
    await categories.refresh();
    await Future.delayed(const Duration(milliseconds: 400));
  }

  @override
  Widget build(BuildContext context) {
    final selectedRegion =
        context.select<LocationProvider, String?>((p) => p.selectedRegion);
    final isTwoPaneLayout = Breakpoints.useTwoPaneLayout(context);
    final topCategories = context.select<CategoriesProvider, List>((p) =>
        isTwoPaneLayout ? p.topCategories : p.topCategories.take(8).toList());
    final isGuest = context.select<AppState, bool>(
        (s) => s.user == null || s.user!.isGuest);
    final isSeller =
        context.select<AppState, bool>((s) => s.user?.isSeller ?? false);
    final unreadCount =
        context.select<AppState, int>((s) => s.unreadNotificationCount);
    final cartCount = context.select<CartProvider, int>((cart) => cart.count);

    final isWide = isTwoPaneLayout;
    final isTablet = Breakpoints.isTablet(context);
    final isSmallTablet = Breakpoints.isSmallTablet(context);
    final isLargeTablet = Breakpoints.isLargeTablet(context);
    final isTabletLayout = isTablet && !isWide;

    final outerHorizontalPadding =
        isWide ? 16.0 : (isLargeTablet ? 12.0 : (isSmallTablet ? 10.0 : 8.0));
    final sectionSpacing = isWide ? 16.0 : (isTabletLayout ? 12.0 : 8.0);
    const compactSpacing = 6.0;
    final sidePanelSpacing = isWide ? 14.0 : 10.0;
    final productGridExtent = isWide
        ? 290.0
        : (isLargeTablet ? 295.0 : (isSmallTablet ? 285.0 : 265.0));

    final stream = _homeProductsStream;
    if (stream == null) {
      return Scaffold(
        appBar: AppBar(
            title: const Text(AppConstants.appName,
                style: TextStyle(color: Colors.white))),
        body: const ProductListSkeleton(itemCount: 6),
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktopWeb = Breakpoints.isDesktop(context);

    return Scaffold(
      extendBodyBehindAppBar: false,
      backgroundColor: AmazonColors.getCanvas(context),
      appBar: isDesktopWeb
          ? null
          : HomeMobileAppBar(
              isDark: isDark,
              isGuest: isGuest,
              unreadCount: unreadCount,
              cartCount: cartCount,
              onLocationTap: () => showHomeLocationPicker(context),
            ),
      body: SafeArea(
        top: !isDesktopWeb,
        child: Column(
          children: [
            if (!isDesktopWeb) const BetaAnnouncementBanner(),
            if (!isDesktopWeb)
              MarketModeSwitcher(
                currentMode: context.select<AppSettingsProvider, MarketMode>(
                    (s) => s.marketMode),
                onModeChanged: (m) =>
                    context.read<AppSettingsProvider>().setMarketMode(m),
              ),
            Expanded(
              child: !isDesktopWeb &&
                      context.select<AppSettingsProvider, MarketMode>(
                              (s) => s.marketMode) ==
                          MarketMode.classifieds
                  ? const ClassifiedsFeedScreen(isEmbedded: true)
                  : ColoredBox(
                      color: AmazonColors.getCanvas(context),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: isTwoPaneLayout
                                ? Breakpoints.dataContentWidth(context)
                                : Breakpoints.maxContentWidth(context),
                          ),
                          child: RefreshIndicator(
                            onRefresh: _onRefresh,
                            child: CustomScrollView(
                              scrollCacheExtent:
                                  const ScrollCacheExtent.pixels(600.0),
                              physics: const AlwaysScrollableScrollPhysics(),
                              slivers: [
                                if (!isWide) _buildStickySearch(context),
                                if (isWide)
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        outerHorizontalPadding,
                                        14,
                                        outerHorizontalPadding,
                                        8,
                                      ),
                                      child: DesktopHeroBanner(
                                        onExploreFood: () =>
                                            context.push('/search'),
                                        onExploreClassifieds: () {
                                          context
                                              .read<AppSettingsProvider>()
                                              .setMarketMode(
                                                  MarketMode.classifieds);
                                          context.go('/classifieds');
                                        },
                                        onSearchTag: (tag) {
                                          if (tag.startsWith('classifieds:')) {
                                            final slug = tag.substring(
                                              'classifieds:'.length,
                                            );
                                            context
                                                .read<AppSettingsProvider>()
                                                .setMarketMode(
                                                    MarketMode.classifieds);
                                            context.go(
                                              '/classifieds?category=$slug',
                                            );
                                          } else {
                                            context.push(
                                              '/search?category=${Uri.encodeComponent(tag)}',
                                            );
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                if (selectedRegion != null)
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        outerHorizontalPadding,
                                        6,
                                        outerHorizontalPadding,
                                        0,
                                      ),
                                      child: HomeRegionBanner(
                                        selectedRegion: selectedRegion,
                                        isDark: isDark,
                                        onChangeTap: () =>
                                            showHomeLocationPicker(context),
                                      ),
                                    ),
                                  ),
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      outerHorizontalPadding,
                                      12,
                                      outerHorizontalPadding,
                                      4,
                                    ),
                                    child: isWide
                                        ? HomeWideLayout(
                                            topCategories: topCategories,
                                            isSeller: isSeller,
                                            sellerStatsFuture:
                                                _sellerStatsFuture,
                                            stream: stream,
                                            latestHomeData: _latestHomeData,
                                            selectedRegion: selectedRegion,
                                            refreshController:
                                                _refreshController,
                                            warmupCarouselImages:
                                                _warmupCarouselImages,
                                            productGridExtent:
                                                productGridExtent,
                                            compactSpacing: compactSpacing,
                                            sectionSpacing: sectionSpacing,
                                            sidePanelSpacing: sidePanelSpacing,
                                            categoryHeader:
                                                _buildCategoryHeader(context),
                                            onSearchTap: () =>
                                                _openSearch(context),
                                          )
                                        : HomeNarrowTopSection(
                                            topCategories: topCategories,
                                            isTabletLayout: isTabletLayout,
                                            isLargeTablet: isLargeTablet,
                                            compactSpacing: compactSpacing,
                                            sectionSpacing: sectionSpacing,
                                            stream: stream,
                                            latestHomeData: _latestHomeData,
                                            isSeller: isSeller,
                                            selectedRegion: selectedRegion,
                                            categoryHeader:
                                                _buildCategoryHeader(context),
                                          ),
                                  ),
                                ),
                                if (!isWide && isSeller)
                                  SliverToBoxAdapter(
                                    child: RepaintBoundary(
                                      child: SellerDashboardSliver(
                                          statsFuture: _sellerStatsFuture),
                                    ),
                                  ),
                                if (!isWide)
                                  const SliverToBoxAdapter(
                                      child: SizedBox(height: 12)),
                                if (!isWide)
                                  HomeNarrowProductsSliver(
                                    stream: stream,
                                    latestHomeData: _latestHomeData,
                                    refreshController: _refreshController,
                                    warmupCarouselImages: _warmupCarouselImages,
                                    isTabletLayout: isTabletLayout,
                                    isLargeTablet: isLargeTablet,
                                    sectionSpacing: sectionSpacing,
                                    compactSpacing: compactSpacing,
                                    selectedRegion: selectedRegion,
                                    onSearchTap: () => _openSearch(context),
                                  ),
                                AppFooter.sliver(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryHeader(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Kategorije hrane',
          style: AppFonts.display(
            isDark ? AmazonColors.darkTextPrimary : AmazonColors.textPrimary,
          ),
        ),
        TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: () => context.push('/categories'),
          child: Text(
            'Vidi sve',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).brightness == Brightness.dark
                  ? AmazonColors.lightGreen
                  : AmazonColors.link,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStickySearch(BuildContext context) {
    return SliverPersistentHeader(
      pinned: false,
      delegate: StickySearchHeaderDelegate(
        isWide: false,
        onTapSearch: () => _openSearch(context),
      ),
    );
  }

  void _openSearch(BuildContext context) {
    context.push('/search');
  }
}
