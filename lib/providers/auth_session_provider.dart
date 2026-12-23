import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, AuthState;
import '../models/user_model.dart';
import '../services/auth/auth_service.dart';
import '../services/communication/chat_service.dart';
import '../services/communication/push_service.dart';
import '../services/core/logger_service.dart';
import '../services/media/image_cache_service.dart';
import 'unread_notifications_provider.dart';

/// Izdvojeni provider za korisničku sesiju, autentifikaciju i stanje prijave.
class AuthSessionProvider extends ChangeNotifier {
  final AuthService _auth;
  final UnreadNotificationsProvider? _unreadNotifications;

  StreamSubscription? _authSubscription;
  int _authEventVersion = 0;

  UserModel? _user;
  bool _authChecked = false;
  bool _loading = false;
  bool _pendingEmailVerification = false;
  bool _justConfirmedEmail = false;
  bool _isDisposed = false;

  void _safeNotifyListeners() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  UserModel? get user => _user;
  bool get authChecked => _authChecked;
  bool get isLoading => _loading;
  bool get justConfirmedEmail => _justConfirmedEmail;
  AuthService get authService => _auth;

  void markPendingEmailVerification() {
    _pendingEmailVerification = true;
  }

  void clearJustConfirmedEmail() {
    _justConfirmedEmail = false;
    _safeNotifyListeners();
  }

  void setUserForTesting(UserModel? user) {
    _user = user;
    // Označi sesiju kao proverenu kako pozadinska auth provera iz
    // `_initAuth()` (Future.microtask + authStateChanges) ne bi prebrisala
    // test korisnika null vrednošću — u test okruženju nema Supabase sesije,
    // pa bi mikro-task koji se izvrši NAKON što test postavi user-a resetovao
    // `_user` na null, zbog čega bi padali svi e2e testovi koji računaju na
    // user-a (prefill checkout forme, offline red porudžbina, seller lokacija).
    _authChecked = true;
    _safeNotifyListeners();
  }

  int get authEventVersion => _authEventVersion;

  bool isCurrentAuthEvent(int authVersion, {required String? expectedUserId}) =>
      _isCurrentAuthEvent(authVersion, expectedUserId: expectedUserId);

  AuthSessionProvider({
    AuthService? authService,
    UnreadNotificationsProvider? unreadNotificationsProvider,
  })  : _auth = authService ?? AuthService(),
        _unreadNotifications = unreadNotificationsProvider {
    _initAuth();
  }

  void _initAuth() {
    if (_isDisposed) return;
    final initVersion = ++_authEventVersion;
    unawaited(_authSubscription?.cancel());
    _authSubscription = null;

    final initialSupabaseUser = _auth.currentSupabaseUser;
    if (initialSupabaseUser != null && !initialSupabaseUser.isAnonymous) {
      _user = UserModel(
        id: initialSupabaseUser.id,
        email: initialSupabaseUser.email,
        displayName:
            initialSupabaseUser.userMetadata?['display_name'] as String?,
        isGuest: false,
      );
      _authChecked = true;
    } else {
      // Ako nema sinhronog korisnika (web IndexedDB ili guest), proveravamo sesiju asinhrono
      // kako _authChecked ne bi ostao false ako authStateChanges ne emituje event.
      Future.microtask(() async {
        if (_isDisposed || _authChecked || initVersion != _authEventVersion) {
          return;
        }
        try {
          final currentUser = await _auth.getCurrentUser();
          if (_isDisposed || _authChecked || initVersion != _authEventVersion) {
            return;
          }
          _user = currentUser;
        } catch (_) {
          if (_isDisposed || _authChecked || initVersion != _authEventVersion) {
            return;
          }
          _user = null;
        } finally {
          if (!_isDisposed && !_authChecked && initVersion == _authEventVersion) {
            _authChecked = true;
            _safeNotifyListeners();
          }
        }
      });
    }

    _authSubscription =
        _auth.authStateChanges.listen((AuthState authState) async {
      if (_isDisposed) return;
      final authVersion = ++_authEventVersion;
      final sessionUserId = authState.session?.user.id;

      if (authState.session == null || authState.session?.user.isAnonymous == true) {
        final hadAuthenticatedUser = _user != null && !_user!.isGuest;
        final isExplicitSignOut = authState.event == AuthChangeEvent.signedOut;
        await _auth.ensureCleanSession();
        await PushService.clearRegistrationState();
        if (_isDisposed || !_isCurrentAuthEvent(authVersion, expectedUserId: null)) {
          return;
        }
        _user = null;
        _justConfirmedEmail = false;
        _pendingEmailVerification = false;
        _unreadNotifications?.unbind();
        if (hadAuthenticatedUser || isExplicitSignOut) {
          try {
            await ChatService().cleanUp();
          } catch (e) {
            LoggerService.warning(
              'ChatService cleanUp failed on logout',
              extra: {'error': e.toString()},
            );
          }
          // Očisti image cache samo pri stvarnoj odjavi prijavljenog korisnika,
          // ne i pri svakom pokretanju aplikacije za neprijavljene goste.
          await ImageCacheService().clearAllCaches();
          if (_isDisposed || !_isCurrentAuthEvent(authVersion, expectedUserId: null)) {
            return;
          }
        }
      } else {
        final isWebSignupCallback = kIsWeb &&
            (Uri.base.fragment.contains('type=signup') ||
                Uri.base.fragment.contains('type=email') ||
                Uri.base.queryParameters['type'] == 'signup' ||
                Uri.base.queryParameters['type'] == 'email' ||
                Uri.base.fragment.contains('type=email_change') ||
                Uri.base.path.contains('/auth/confirmed'));

        if ((_pendingEmailVerification || isWebSignupCallback) &&
            authState.event == AuthChangeEvent.signedIn) {
          _justConfirmedEmail = true;
          _pendingEmailVerification = false;
        }

        UserModel? resolvedUser;
        try {
          resolvedUser = await _auth.getCurrentUser();
        } catch (e) {
          LoggerService.warning(
            'Failed to load full user profile on auth change',
            extra: {'error': e.toString()},
          );
          if (sessionUserId != null) {
            final sessionUser = authState.session?.user;
            resolvedUser = UserModel(
              id: sessionUserId,
              email: sessionUser?.email,
              displayName: (sessionUser?.userMetadata?['display_name'] ??
                      sessionUser?.userMetadata?['full_name'] ??
                      sessionUser?.userMetadata?['name']) as String?,
              profileImageUrl: (sessionUser?.userMetadata?['avatar_url'] ??
                      sessionUser?.userMetadata?['picture']) as String?,
              isGuest: false,
            );
          }
        }

        if (_isDisposed ||
            !_isCurrentAuthEvent(authVersion, expectedUserId: sessionUserId)) {
          return;
        }

        _user = resolvedUser;
        if (_user != null && !_user!.isGuest) {
          _unreadNotifications?.bindUser(_user!.id);
          await PushService().registerToken(_user!.id);

          if (_isDisposed ||
              !_isCurrentAuthEvent(authVersion, expectedUserId: sessionUserId)) {
            return;
          }
        } else {
          await PushService.clearRegistrationState();
          if (_isDisposed ||
              !_isCurrentAuthEvent(authVersion, expectedUserId: sessionUserId)) {
            return;
          }
          _unreadNotifications?.unbind();
          try {
            await ChatService().cleanUp();
          } catch (e, st) {
            LoggerService.warning(
              'ChatService cleanUp failed on guest session cleanup',
              extra: {'error': e.toString(), 'stackTrace': st.toString()},
            );
          }
        }
      }
      _authChecked = true;
      _safeNotifyListeners();
    });
  }

  bool _isCurrentAuthEvent(int authVersion, {required String? expectedUserId}) {
    if (_isDisposed || authVersion != _authEventVersion) return false;
    final currentUserId = _auth.currentSupabaseUser?.id;
    return currentUserId == expectedUserId;
  }

  void setLoading(bool v) {
    _loading = v;
    _safeNotifyListeners();
  }

  Future<void> refreshUser() async {
    final version = _authEventVersion;
    final expectedUserId = _auth.currentSupabaseUser?.id;
    final user = await _auth.getCurrentUser();
    if (_isDisposed ||
        !_isCurrentAuthEvent(version, expectedUserId: expectedUserId)) {
      return;
    }
    _user = user;
    _safeNotifyListeners();
  }

  /// Ponovo inicijalizuje autentifikacioni prikaz stanja — korisno nakon greške
  /// ili kada se želi prisilno ponovo učitati korisnički profil iz sesije.
  /// Resetuje `_authChecked` i `_user`, a zatim ponovo proverava Supabase sesiju.
  Future<void> reload() async {
    if (_isDisposed) return;
    _authChecked = false;
    _user = null;
    _loading = false;
    _safeNotifyListeners();
    _initAuth();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _authEventVersion++;
    _authSubscription?.cancel();
    _authSubscription = null;
    unawaited(PushService.dispose());
    unawaited(
      ChatService().cleanUp().catchError((e, st) {
        LoggerService.warning(
          'ChatService cleanUp failed on dispose',
          extra: {'error': e.toString(), 'stackTrace': st.toString()},
        );
      }),
    );
    super.dispose();
  }
}
