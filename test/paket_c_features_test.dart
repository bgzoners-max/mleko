import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mleko/models/product_model.dart';
import 'package:mleko/models/user_model.dart';
import 'package:mleko/providers/app_state.dart';
import 'package:mleko/services/catalog/products_service.dart';
import 'package:mleko/services/core/connectivity_service.dart';
import 'package:mleko/services/orders/orders_service.dart';
import 'package:mleko/utils/product_form_validator.dart';
import 'package:mleko/widgets/admin/product_admin_moderation_bar.dart';
import 'package:mleko/widgets/seller/product_publish_helpers.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeProductsService implements ProductsService {
  final List<({String id, bool availableNow, String? sellerId})> calls = [];

  @override
  Future<void> updateAvailableNow(
    String productId,
    bool availableNow, {
    String? sellerId,
  }) async {
    calls.add((id: productId, availableNow: availableNow, sellerId: sellerId));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOrdersService implements OrdersService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ProductModel _sampleProduct({bool availableNow = true}) => ProductModel(
      id: 'prod-sjenica-1',
      sellerId: 'seller-sjenica',
      category: 'Suhomesnato',
      name: 'Suvi svinjski vrat',
      pricePerKg: 17000,
      minOrderKg: 1,
      orderStep: 0.5,
      availableKg: 20,
      unitType: ProductModel.unitKg,
      description: 'Domaći suvi vrat',
      imageUrls: const [],
      pickupOptions: const ['Kurirska služba'],
      location: 'Sjenica',
      availableNow: availableNow,
      createdAt: DateTime(2026, 12, 1),
    );

void main() {
  group('C4: ProductFormValidator high price outlier check', () {
    test('returns null for normal prices up to 5000 RSD', () {
      expect(
        ProductFormValidator.findHighPriceOutlier(
          basePrice: 1600,
          variants: const [
            ProductVariant(id: 'v1', label: '500g', price: 900),
            ProductVariant(id: 'v2', label: '2kg', price: 5000),
          ],
        ),
        isNull,
      );
    });

    test('detects base price outlier (e.g. 16000 instead of 1600)', () {
      final outlier = ProductFormValidator.findHighPriceOutlier(
        basePrice: 16000,
        variants: const [],
      );
      expect(outlier, isNotNull);
      expect(outlier!.price, 16000);
      expect(outlier.variantLabel, isNull);
      expect(
        ProductFormValidator.formatRsdWithThousands(outlier.price),
        '16.000',
      );
    });

    test('detects variant price outlier and reports variant label', () {
      final outlier = ProductFormValidator.findHighPriceOutlier(
        basePrice: 1600,
        variants: const [
          ProductVariant(id: 'v1', label: 'Vakum 1kg', price: 17000),
        ],
      );
      expect(outlier, isNotNull);
      expect(outlier!.price, 17000);
      expect(outlier.variantLabel, 'Vakum 1kg');
    });
  });

  group('C4: High price confirmation dialog & Admin moderation bar', () {
    testWidgets('showHighProductPriceConfirmDialog lets seller fix or confirm price',
        (tester) async {
      bool? dialogResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  dialogResult = await showHighProductPriceConfirmDialog(
                    context: ctx,
                    price: 16000,
                    unitType: ProductModel.unitKg,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Proverite unetu cenu'), findsOneWidget);
      expect(find.textContaining('16.000 din. po kg'), findsOneWidget);

      await tester.tap(find.text('Ispravi cenu'));
      await tester.pumpAndSettle();
      expect(dialogResult, isFalse);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Da, cena je tačna'));
      await tester.pumpAndSettle();
      expect(dialogResult, isTrue);
    });

    testWidgets('ProductAdminModerationBar is hidden for regular users and toggles availability for admins',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fakeProducts = _FakeProductsService();
      final appState = AppState(
        ordersService: _FakeOrdersService(),
        connectivityService: ConnectivityService(),
      )..setUserForTesting(
          const UserModel(id: 'buyer-1', email: 'b@test.rs', isAdmin: false),
        );
      addTearDown(appState.dispose);

      var statusChangedCount = 0;

      Widget buildApp(ProductModel product) => MultiProvider(
            providers: [
              ChangeNotifierProvider<AppState>.value(value: appState),
              Provider<ProductsService>.value(value: fakeProducts),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: ProductAdminModerationBar(
                  product: product,
                  onStatusChanged: () => statusChangedCount++,
                ),
              ),
            ),
          );

      // 1. Regular user sees nothing
      await tester.pumpWidget(buildApp(_sampleProduct(availableNow: true)));
      expect(find.text('Privremeno sakrij iz prodaje'), findsNothing);

      // 2. Admin user sees moderation bar and can hide product
      appState.setUserForTesting(
        const UserModel(id: 'admin-1', email: 'admin@test.rs', isAdmin: true),
      );
      await tester.pump();

      expect(find.text('Privremeno sakrij iz prodaje'), findsOneWidget);
      await tester.tap(find.text('Privremeno sakrij iz prodaje'));
      await tester.pumpAndSettle();

      expect(find.text('Privremeno sakrij proizvod?'), findsOneWidget);
      await tester.tap(find.text('Sakrij iz prodaje'));
      await tester.pumpAndSettle();

      expect(fakeProducts.calls.length, 1);
      expect(fakeProducts.calls.first.id, 'prod-sjenica-1');
      expect(fakeProducts.calls.first.availableNow, isFalse);
      expect(statusChangedCount, 1);

      // 3. When hidden, admin can restore product with one click
      await tester.pumpWidget(buildApp(_sampleProduct(availableNow: false)));
      await tester.pump();

      expect(find.text('Vrati u prodaju'), findsOneWidget);
      await tester.tap(find.text('Vrati u prodaju'));
      await tester.pumpAndSettle();

      expect(fakeProducts.calls.length, 2);
      expect(fakeProducts.calls.last.availableNow, isTrue);
      expect(statusChangedCount, 2);
    });
  });
}
