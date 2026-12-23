import 'dart:math' as math;

import 'package:mleko/models/category.dart';
import 'package:mleko/models/product_model.dart';

/// Poslovna logika za kreiranje i uređivanje proizvoda — izdvojena iz
/// `AddEditProductScreen` radi testabilnosti i čitljivosti.
class ProductFormValidator {
  const ProductFormValidator._();

  /// Prag iznad kojeg prodavac dobija neblokirajući dijalog potvrde cene
  /// radi sprečavanja slučajne greške „nula viška” (npr. 16.000 umesto 1.600 din/kg).
  static const double highUnitPriceWarningThresholdRsd = 5000.0;

  /// Vraća najveću cenu (osnovnu ili varijante) koja prelazi [threshold], ili `null`.
  static ({double price, String? variantLabel})? findHighPriceOutlier({
    required double basePrice,
    required List<ProductVariant> variants,
    double threshold = highUnitPriceWarningThresholdRsd,
  }) {
    double? maxOutlier;
    String? maxLabel;

    if (basePrice > threshold) {
      maxOutlier = basePrice;
    }
    for (final v in variants) {
      if (v.price > threshold && (maxOutlier == null || v.price > maxOutlier)) {
        maxOutlier = v.price;
        maxLabel = v.label.trim().isNotEmpty ? v.label.trim() : null;
      }
    }
    if (maxOutlier == null) return null;
    return (price: maxOutlier, variantLabel: maxLabel);
  }

  /// Formatira RSD iznos sa tačkom kao separatorom hiljada (npr. 16000 -> "16.000").
  static String formatRsdWithThousands(double value) {
    final hasDecimals = value % 1 != 0;
    final fixed =
        hasDecimals ? value.toStringAsFixed(2) : value.toStringAsFixed(0);
    final parts = fixed.split('.');
    final intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
    );
    return parts.length > 1 ? '$intPart,${parts[1]}' : intPart;
  }

  /// Vraća naziv prve selektovane kategorije iz grupa, ili `null` ako nema.
  static String? firstSelectableCategory(List<CategoryGroup>? groups) {
    if (groups == null) return null;
    for (final group in groups) {
      if (group.selectable.isNotEmpty) {
        return group.selectable.first.name;
      }
    }
    return null;
  }

  /// Razrešava `order_step` po istoj logici kao u ekranu:
  ///
  /// - ako je prosleđen eksplicitni korak > 0, koristi se on;
  /// - pojedinice pojedinim po jedinicama imaju podrazumevane korake;
  /// - za kg kategorije podrazumevani korak odgovara minimalnoj porudžbini;
  /// - konačni korak ne može biti veći od `minOrderKg`.
  static double resolveOrderStep({
    required String category,
    required String name,
    required String unitType,
    required double minOrderKg,
    double? parsedOrderStep,
  }) {
    if (parsedOrderStep != null && parsedOrderStep > 0) {
      return parsedOrderStep;
    }

    if (minOrderKg <= 0) {
      return 0.1;
    }

    final defaultStepByUnit = switch (unitType) {
      ProductModel.unitL => 1.0,
      ProductModel.unitMl => minOrderKg,
      ProductModel.unitG => 0.05,
      ProductModel.unitPiece => 1.0,
      ProductModel.unitVeza => 1.0,
      ProductModel.unitPak => 1.0,
      _ => minOrderKg,
    };

    return math.min(defaultStepByUnit, minOrderKg);
  }

  /// Formatira hint količinu za prikaz kupcu, ili `null` ako je unos nevažeći/prazan.
  static String? formatQuantityHint(String text, String unitType) {
    final raw = text.trim();
    if (raw.isEmpty) return null;
    if (unitType == ProductModel.unitKg) {
      final qty = ProductModel.parseQuantityKg(raw);
      if (qty > 0) {
        return 'Prikaz kupcima: ${ProductModel.formatQuantityWithUnit(qty, ProductModel.unitKg)}';
      }
    } else if (unitType == ProductModel.unitG) {
      final qty = ProductModel.parseQuantityG(raw);
      if (qty > 0) {
        return 'Prikaz kupcima: ${ProductModel.formatQuantityWithUnit(qty, ProductModel.unitKg)}';
      }
    } else if (unitType == ProductModel.unitL) {
      final qty = ProductModel.parseQuantityL(raw);
      if (qty > 0) {
        return 'Prikaz kupcima: ${ProductModel.formatQuantityWithUnit(qty, ProductModel.unitL)}';
      }
    } else if (unitType == ProductModel.unitMl) {
      final qty = ProductModel.parseQuantityMl(raw);
      if (qty > 0) {
        return 'Prikaz kupcima: ${ProductModel.formatQuantityWithUnit(qty, ProductModel.unitL)}';
      }
    }
    return null;
  }
}
