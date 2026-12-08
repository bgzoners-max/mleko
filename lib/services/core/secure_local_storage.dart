import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'logger_service.dart';

/// Bezbedno čuvanje Supabase sesije (access + refresh token) u
/// `flutter_secure_storage` umesto podrazumevanog `SharedPreferences`
/// (plaintext na mobilnim uređajima) ili `localStorage` (web).
///
/// - Android: Keystore-backed enkripcija
/// - iOS/macOS: Keychain
/// - Windows/Linux: libsecret
/// - Web: WebCrypto + localStorage (ograničena zaštita — vidi napomenu ispod)
///
/// Napomena o web-u: `flutter_secure_storage` na web-u i dalje koristi
/// `localStorage` kao backend (uz WebCrypto enkripciju), pa NE štiti od XSS-a
/// (napadač sa izvršavanjem JS-a može pročitati ključ i podatke). Za web je
/// jedina čvrsta zaštita sesije httpOnly cookie na serveru.
class SecureLocalStorage extends LocalStorage {
  SecureLocalStorage({this.persistSessionKey = 'supabase_session'});

  /// Ključ pod kojim se čuva serializovana sesija (ceo JSON: tokeni + user).
  final String persistSessionKey;

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  @override
  Future<void> initialize() async {
    // flutter_secure_storage se inicijalizuje lenjo pri prvom čitanju/pisanju,
    // pa ovde nema potrebe za eksplicitnom pripremom (za razliku od
    // SharedPreferences.getInstance()).
  }

  @override
  Future<bool> hasAccessToken() async {
    try {
      final value = await _storage.read(key: persistSessionKey);
      return value != null && value.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> accessToken() async {
    try {
      return await _storage.read(key: persistSessionKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> removePersistedSession() async {
    try {
      await _storage.delete(key: persistSessionKey);
    } catch (e) {
      LoggerService.warning(
        'Failed to remove persisted Supabase session',
        extra: {'error': e.toString()},
      );
    }
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    try {
      await _storage.write(key: persistSessionKey, value: persistSessionString);
    } catch (e) {
      // Tihi kvar ovde znači da korisnik neobjašnjivo gubi sesiju pri
      // restartu aplikacije — obavezno logovati radi dijagnostike.
      LoggerService.warning(
        'Failed to persist Supabase session to secure storage',
        extra: {'error': e.toString()},
      );
    }
  }
}
