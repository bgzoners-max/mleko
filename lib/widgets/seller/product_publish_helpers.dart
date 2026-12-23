import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../models/product_model.dart';
import '../../services/media/storage_service.dart';
import '../../utils/product_form_validator.dart';

/// Prikazuje neblokirajući dijalog potvrde kada uneta cena prelazi uobičajeni prag
/// (npr. > 5.000 RSD), kako bi prodavac odmah uočio eventualnu nulu viška.
Future<bool> showHighProductPriceConfirmDialog({
  required BuildContext context,
  required double price,
  required String unitType,
  String? variantLabel,
}) async {
  final formattedPrice = ProductFormValidator.formatRsdWithThousands(price);
  final unitLabel = switch (unitType) {
    ProductModel.unitG => 'pakovanju (g)',
    ProductModel.unitMl => 'pakovanju (ml)',
    ProductModel.unitPiece => 'komadu',
    ProductModel.unitVeza => 'vezi',
    ProductModel.unitPak => 'pakovanju',
    ProductModel.unitL => 'L',
    _ => 'kg',
  };
  final targetDesc = variantLabel != null && variantLabel.isNotEmpty
      ? ' za opciju „$variantLabel”'
      : '';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(
        Icons.warning_amber_rounded,
        color: Colors.orange,
        size: 36,
      ),
      title: const Text('Proverite unetu cenu'),
      content: Text(
        'Uneli ste cenu od $formattedPrice din. po $unitLabel$targetDesc.\n\n'
        'Da li ste sigurni da cena nije slučajno uneta sa nulom viška?',
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Ispravi cenu'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Da, cena je tačna'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Otprema nove slike proizvoda uz sesijsko keširanje već otpremljenih bajtova
/// (sprečava duple R2 siročiće ako DB upis padne pa korisnik ponovo klikne Sačuvaj).
Future<List<String>> uploadProductImagesWithSessionCache({
  required StorageService storageService,
  required String userId,
  required List<String> existingImageUrls,
  required List<Uint8List> newImageBytes,
  required Map<Uint8List, String> sessionUploadCache,
}) async {
  final imageUrls = List<String>.from(existingImageUrls);
  if (newImageBytes.isNotEmpty) {
    final uploadFutures = newImageBytes.asMap().entries.map((entry) async {
      final index = entry.key;
      final bytes = entry.value;
      final cachedUrl = sessionUploadCache[bytes];
      if (cachedUrl != null) {
        return MapEntry(index, cachedUrl);
      }
      final url = await storageService.uploadProductImage(
        userId,
        bytes,
        imageUrls.length + index,
        compress: false,
      );
      sessionUploadCache[bytes] = url;
      return MapEntry(index, url);
    }).toList();

    final uploadedEntries = await Future.wait(uploadFutures);
    uploadedEntries.sort((a, b) => a.key.compareTo(b.key));
    imageUrls.addAll(uploadedEntries.map((e) => e.value));
  }
  return imageUrls.take(AppConstants.maxProductImages).toList();
}

/// Best-effort brisanje starih R2 slika koje je prodavac uklonio prilikom izmene proizvoda.
void cleanupRemovedProductR2Images({
  required StorageService storageService,
  required Iterable<String> initialImageUrls,
  required Iterable<String> finalImageUrls,
}) {
  final keptSet = finalImageUrls.toSet();
  for (final oldUrl in initialImageUrls) {
    if (!keptSet.contains(oldUrl) && StorageService.isR2PublicUrl(oldUrl)) {
      unawaited(storageService.deleteFileByPublicUrl(oldUrl));
    }
  }
}
