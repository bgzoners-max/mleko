import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mleko/core/serbian_city_coordinates.dart';
import 'package:mleko/widgets/home/mobile_hero_strip.dart';

void main() {
  group('SerbianCityCoordinates', () {
    test('resolves exact Serbian cities with diacritics', () {
      final sjenica = SerbianCityCoordinates.resolve('Sjenica');
      expect(sjenica, isNotNull);
      expect(sjenica!.lat, closeTo(43.27, 0.05));

      final pozarevac = SerbianCityCoordinates.resolve('Požarevac');
      expect(pozarevac, isNotNull);
      expect(pozarevac!.lat, closeTo(44.62, 0.05));

      final nis = SerbianCityCoordinates.resolve('Niš');
      expect(nis, isNotNull);
      expect(nis!.lng, closeTo(21.89, 0.05));
    });

    test('resolves Cyrillic city names without storing Cyrillic literals', () {
      // Glogonj (Cyrillic)
      final glogonj = SerbianCityCoordinates.resolve(
        '\u0413\u043B\u043E\u0433\u043E\u045A',
      );
      expect(glogonj, isNotNull);
      expect(glogonj!.lat, closeTo(44.99, 0.05));

      // Beograd (Cyrillic)
      final beograd = SerbianCityCoordinates.resolve(
        '\u0411\u0435\u043E\u0433\u0440\u0430\u0434',
      );
      expect(beograd, isNotNull);
      expect(beograd!.lat, closeTo(44.82, 0.05));
    });

    test('resolves composite location strings and prefers longest match', () {
      final gm = SerbianCityCoordinates.resolve('Gornji Milanovac Klatičevo');
      expect(gm, isNotNull);
      expect(gm!.lat, closeTo(44.02, 0.05));

      final prokuplje = SerbianCityCoordinates.resolve('Prokuplje/Kondzelj');
      expect(prokuplje, isNotNull);
      expect(prokuplje!.lat, closeTo(43.23, 0.05));

      final nbg = SerbianCityCoordinates.resolve('Novi Beograd');
      final bg = SerbianCityCoordinates.resolve('Beograd');
      expect(nbg, isNotNull);
      expect(bg, isNotNull);
      expect(nbg!.lng, isNot(equals(bg!.lng)));
    });

    test('returns null for empty or unknown locations', () {
      expect(SerbianCityCoordinates.resolve(null), isNull);
      expect(SerbianCityCoordinates.resolve('   '), isNull);
      expect(SerbianCityCoordinates.resolve('Nepoznato Selo XYZ'), isNull);
    });
  });

  group('MobileHeroStrip', () {
    testWidgets('renders cleanly at 360px width without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.all(12),
              child: MobileHeroStrip(),
            ),
          ),
        ),
      );

      expect(find.text('Direktno sa srpskih gazdinstava'), findsOneWidget);
      expect(find.text('Mapa'), findsOneWidget);
      expect(find.text('Sir & Kajmak'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
