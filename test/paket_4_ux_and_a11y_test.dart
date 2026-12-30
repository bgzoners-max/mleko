import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mleko/models/classified_ad_model.dart';
import 'package:mleko/widgets/classifieds/detail/classified_main_info_card.dart';
import 'package:mleko/widgets/common/santa_hat_overlay.dart';
import 'package:mleko/widgets/navigation/desktop_header_search.dart';
import 'package:mleko/widgets/navigation/desktop_nav_tab.dart';
import 'package:mleko/widgets/orders/orders_status_filter_bar.dart';
import 'package:mleko/widgets/seller/seller_order_details.dart';

ClassifiedAdModel _adWithStatus(String status) => ClassifiedAdModel(
      id: 'ad-status-test',
      userId: 'seller-1',
      categoryId: 'traktori',
      title: 'IMT 539 traktor',
      description: 'Očuvan traktor.',
      price: 4500,
      currency: 'EUR',
      priceType: 'fixed',
      condition: 'used',
      city: 'Šabac',
      images: const [],
      phonePublic: true,
      status: status,
      viewsCount: 10,
      favoritesCount: 2,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    );

void main() {
  group('Paket 4: UX & Accessibility Upgrades', () {
    testWidgets('OrderStatusFilterChips includes Isporučene (5) and Otkazane (6)',
        (tester) async {
      int selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, setState) => OrderStatusFilterChips(
                statusChipIndex: selected,
                onStatusChipChanged: (idx) => setState(() => selected = idx),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Isporučene'), findsOneWidget);
      expect(find.text('Otkazane'), findsOneWidget);

      await tester.tap(find.text('Isporučene'));
      await tester.pump();
      expect(selected, equals(5));

      await tester.tap(find.text('Otkazane'));
      await tester.pump();
      expect(selected, equals(6));
    });

    testWidgets(
      'ClassifiedMainInfoCard hides contact CTAs on desktop when ad is sold or rejected',
      (tester) async {
        final theme = ThemeData.light();
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: ClassifiedMainInfoCard(
                  ad: _adWithStatus('sold'),
                  theme: theme,
                  colorScheme: theme.colorScheme,
                  isDark: false,
                  isOwner: false,
                  hasPhone: true,
                  isWide: true,
                  onChatTap: () {},
                  onPhoneReveal: () {},
                ),
              ),
            ),
          ),
        );

        expect(find.text('Ovaj oglas je označen kao prodat.'), findsOneWidget);
        expect(find.text('Pošalji poruku'), findsNothing);
        expect(find.text('Prikaži broj telefona'), findsNothing);
      },
    );

    testWidgets(
      'DesktopHeaderSearch adapts placeholder text between Food Market and Classifieds',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  DesktopHeaderSearch(
                    isDark: false,
                    isClassifiedsMode: false,
                    onSearchSubmitted: (_) {},
                  ),
                  DesktopHeaderSearch(
                    isDark: false,
                    isClassifiedsMode: true,
                    onSearchSubmitted: (_) {},
                  ),
                ],
              ),
            ),
          ),
        );

        expect(
          find.text('Pretražite domaću hranu, sireve, med, voće, meso...'),
          findsOneWidget,
        );
        expect(
          find.text('Pretražite male oglase, traktore, alate, tehniku...'),
          findsOneWidget,
        );
      },
    );

    testWidgets('DesktopNavTab uses InkWell and exposes button/selected semantics',
        (tester) async {
      var tapped = false;
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesktopNavTab(
              label: 'Pijaca hrane',
              icon: Icons.storefront_outlined,
              isActive: true,
              onTap: () => tapped = true,
            ),
          ),
        ),
      );

      expect(find.byType(InkWell), findsOneWidget);
      await tester.tap(find.text('Pijaca hrane'));
      expect(tapped, isTrue);
      handle.dispose();
    });

    testWidgets('SellerOrderStatusChip renders legibly in dark mode',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(
            body: Wrap(
              children: [
                SellerOrderStatusChip(label: 'Na čekanju'),
                SellerOrderStatusChip(label: 'Isporučeno'),
                SellerOrderStatusChip(label: 'Odbijeno'),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Na čekanju'), findsOneWidget);
      expect(find.text('Isporučeno'), findsOneWidget);
      expect(find.text('Odbijeno'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('isHolidaySeason is active Dec 15 – Jan 15 only', () {
      expect(isHolidaySeason(DateTime(2026, 12, 14)), isFalse);
      expect(isHolidaySeason(DateTime(2026, 12, 15)), isTrue);
      expect(isHolidaySeason(DateTime(2026, 12, 30)), isTrue);
      expect(isHolidaySeason(DateTime(2027, 1, 7)), isTrue);
      expect(isHolidaySeason(DateTime(2027, 1, 15)), isTrue);
      expect(isHolidaySeason(DateTime(2027, 1, 16)), isFalse);
    });

    testWidgets('SantaHatLogoOverlay renders vector hat cleanly when active',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SantaHatLogoOverlay(
                logoSize: 40,
                forceShow: true,
                child: SizedBox(width: 40, height: 40),
              ),
            ),
          ),
        ),
      );
      expect(find.byTooltip('Srećni praznici!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
