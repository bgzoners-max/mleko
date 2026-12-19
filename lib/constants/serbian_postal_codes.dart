import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;

import '../services/core/logger_service.dart';

/// Model za poštanski broj, mesto i opciono naselje/selo u Srbiji.
class PostalCodeEntry {
  final String code;
  final String city;
  final String settlement;
  final bool isPrimary;

  const PostalCodeEntry({
    required this.code,
    required this.city,
    this.settlement = '',
    this.isPrimary = true,
  });

  @override
  String toString() => '$code $city';
}

/// Centralizovani spisak svih 2043 poštanskih brojeva, mesta i sela u Srbiji.
///
/// Podaci se NE kompajliraju u aplikacioni JS/AOT bundle (~150 KB Dart
/// konstanti) već se lazy učitavaju iz `assets/data/serbian_postal_codes.json`
/// (~117 KB, gzip na CDN-u još manje): prvi poziv [ensureLoaded] — bootstrap
/// aplikacije ili prvi pristup autocomplete formi — ih učita za par
/// desetina milisekundi. Do tada sve metode bezbedno vraćaju prazne
/// rezultate (nema predloga / `null` za pretragu) umesto da padaju.
///
/// Kanonski izvor podataka je JSON asset (server-side referentna kopija
/// postoji u Supabase migraciji `20261027100000_serbian_postal_codes.sql`).
class SerbianPostalCodes {
  SerbianPostalCodes._();

  static const String _assetPath = 'assets/data/serbian_postal_codes.json';

  static List<PostalCodeEntry> _entries = const [];
  static Map<String, String> _byCode = const {};
  static Future<void>? _loading;

  /// Učitava poštanske brojeve iz JSON asset-a. Idempotentno: svi pozivi dele
  /// istu budućnost, pa je bezbedno zvati iz bootstrap-a i iz više widgeta.
  /// Greške se beleže i ne bacaju — metode ispod bezbedno rade sa praznim setom.
  static Future<void> ensureLoaded() {
    return _loading ??= _load();
  }

  static Future<void> _load() async {
    try {
      final raw = await rootBundle.loadString(_assetPath);
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final rawEntries = (decoded['entries'] as List?) ?? const [];
      final entries = <PostalCodeEntry>[];
      final byCode = <String, String>{};
      for (final rawEntry in rawEntries) {
        final row = rawEntry as List;
        if (row.length < 4) continue;
        final entry = PostalCodeEntry(
          code: row[0] as String,
          city: row[1] as String,
          settlement: row[2] as String,
          isPrimary: row[3] as bool,
        );
        entries.add(entry);
        if (entry.isPrimary) {
          byCode[entry.code] = entry.city;
        }
      }
      _entries = entries;
      _byCode = byCode;
    } catch (e, st) {
      LoggerService.warning(
        'Nije moguće učitati poštanske brojeve iz $_assetPath — autocomplete i '
        'validacija grada su privremeno bez predloga.',
        extra: {'error': e.toString(), 'stackTrace': st.toString()},
      );
    }
  }

  /// Spisak svih poštanskih unosa (prazan dok se [ensureLoaded] ne završi).
  static List<PostalCodeEntry> get all => _entries;

  /// Pronalazi matično mesto na osnovu tačnog poštanskog broja.
  static String? cityForCode(String code) {
    return _byCode[code.trim()];
  }

  /// Pronalazi poštanski broj za dati grad ili naselje.
  static String? codeForCity(String city) {
    final clean = _stripDiacritics(city.trim().toLowerCase());
    if (clean.isEmpty) return null;
    for (final entry in all) {
      if (_stripDiacritics(entry.city.toLowerCase()) == clean ||
          (entry.settlement.isNotEmpty && _stripDiacritics(entry.settlement.toLowerCase()) == clean)) {
        return entry.code;
      }
    }
    return null;
  }

  /// Vraća predloge na osnovu upita (cifre poštanskog broja, naziv grada ili naziv sela/naselja).
  /// Tolerantno na kvačice i velika/mala slova.
  static List<PostalCodeEntry> suggestions(String query, {int limit = 15}) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final isNumeric = RegExp(r'^[0-9]+$').hasMatch(trimmed);
    final cleanQuery = _stripDiacritics(trimmed.toLowerCase());

    final results = <PostalCodeEntry>[];
    for (final entry in all) {
      bool matches = false;
      if (isNumeric) {
        matches = entry.code.startsWith(trimmed);
      } else {
        final cleanCity = _stripDiacritics(entry.city.toLowerCase());
        matches = cleanCity.contains(cleanQuery) ||
            (entry.settlement.isNotEmpty && _stripDiacritics(entry.settlement.toLowerCase()).contains(cleanQuery)) ||
            entry.code.startsWith(trimmed);
      }

      if (matches) {
        results.add(entry);
        if (results.length >= limit) break;
      }
    }
    return results;
  }

  /// Test-only: resetuje učitene podatke i loading budućnost.
  @visibleForTesting
  static void resetForTesting() {
    _loading = null;
    _entries = const [];
    _byCode = const {};
  }

  static String _stripDiacritics(String text) {
    return text
        .replaceAll('č', 'c')
        .replaceAll('ć', 'c')
        .replaceAll('đ', 'dj')
        .replaceAll('š', 's')
        .replaceAll('ž', 'z')
        .replaceAll('Č', 'C')
        .replaceAll('Ć', 'C')
        .replaceAll('Đ', 'Dj')
        .replaceAll('Š', 'S')
        .replaceAll('Ž', 'Z');
  }
}