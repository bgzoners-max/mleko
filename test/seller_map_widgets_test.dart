import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mleko/widgets/map/seller_map_marker.dart';
import 'package:mleko/widgets/map/seller_map_preview_sheet.dart';

void main() {
  group('SellerMapMarker', () {
    testWidgets('renders farm name, verified icon, and handles tap',
        (tester) async {
      var tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 140,
                height: 76,
                child: SellerMapMarker(
                  farmName: 'Sjenicka trpeza',
                  isVerified: true,
                  onTap: () => tapped = true,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Sjenicka trpeza'), findsOneWidget);
      expect(find.byIcon(Icons.verified), findsOneWidget);
      expect(find.byIcon(Icons.storefront_rounded), findsOneWidget);

      await tester.tap(find.byType(SellerMapMarker));
      expect(tapped, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('SellerMapPreviewSheet', () {
    testWidgets('displays farm info and active product preview cards',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SellerMapPreviewSheet(
              seller: const {
                'id': 'seller-1',
                'farm_name': 'Sjenicka trpeza',
                'city': 'Sjenica',
                'is_verified': true,
                'seller_story': 'Porodicno gazdinstvo sa Pestera.',
              },
              productsLoader: (_) async => const [
                {
                  'id': 'prod-1',
                  'name': 'Suvi svinjski vrat',
                  'price_per_kg': 1700,
                  'unit_type': 'kg',
                  'image_urls': <String>[],
                },
                {
                  'id': 'prod-2',
                  'name': 'Sjenicki sirevi',
                  'price_per_kg': 1300,
                  'unit_type': 'kg',
                  'image_urls': <String>[],
                },
              ],
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Sjenicka trpeza'), findsOneWidget);
      expect(find.text('Sjenica'), findsOneWidget);
      expect(find.text('IZ PONUDE GAZDINSTVA'), findsOneWidget);
      expect(find.text('Suvi svinjski vrat'), findsOneWidget);
      expect(find.text('1.700 RSD/kg'), findsOneWidget);
      expect(find.text('1.300 RSD/kg'), findsOneWidget);
      expect(find.text('Pogledaj profil i kompletnu ponudu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
