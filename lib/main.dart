import 'dart:async';
import 'dart:ui' show PlatformDispatcher, PointerDeviceKind;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb, kReleaseMode;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart' as p_provider;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'constants/serbian_postal_codes.dart';
import 'core/app_providers.dart';
import 'core/router.dart';
import 'core/theme.dart';
import 'core/url_strategy.dart';
import 'firebase_options.dart';
import 'providers/app_settings_provider.dart';
import 'providers/app_state.dart';
import 'services/communication/communication_services.dart';
import 'services/core/crash_reporting_service.dart';
import 'services/core/logger_service.dart';
import 'services/core/notification_handler_service.dart';
import 'services/core/secure_local_storage.dart';
import 'widgets/common/app_error_widget.dart';
import 'providers/cart_provider.dart';
import 'providers/categories_provider.dart';
import 'providers/favorites_provider.dart';
import 'providers/location_provider.dart';
import 'providers/classifieds_provider.dart';
import 'services/auth/auth_services.dart';
import 'services/catalog/catalog_services.dart';
import 'services/orders/order_services.dart';
import 'services/social/social_services.dart';
import 'services/classifieds/classifieds_service.dart';
import 'services/classifieds/classified_reports_service.dart';
import 'utils/image_precache_utils.dart';
import 'widgets/global_keyboard_scroll.dart';
import 'widgets/offline_indicator.dart';
import 'supabase_config.dart';

class GlobalScrollBehavior extends MaterialScrollBehavior {
  @override
  Widget buildScrollbar(
      BuildContext context, Widget child, ScrollableDetails details) {
    // Horizontalne liste (brzi tagovi, karuseli, čipovi, prodavci u blizini)
    // nikada ne prikazuju skrol bar — ni na mobilnom ni na desktopu.
    if (details.direction == AxisDirection.left ||
        details.direction == AxisDirection.right) {
      return child;
    }

    // Vertikalni scrollbar samo na pravim desktop platformama (Windows/macOS/Linux);
    // na mobilnim uređajima (nativni Android/iOS i mobilni web/PWA) ostaje skriven.
    final platform = Theme.of(context).platform;
    final isDesktopPlatform = platform == TargetPlatform.macOS ||
        platform == TargetPlatform.windows ||
        platform == TargetPlatform.linux;
    if (isDesktopPlatform) {
      return Scrollbar(
        controller: details.controller,
        thumbVisibility: true,
        thickness: 8.0,
        radius: const Radius.circular(8),
        child: child,
      );
    }
    return child;
  }

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

class _SyncFeedbackListener extends StatefulWidget {
  final Widget child;
  const _SyncFeedbackListener({required this.child});

  @override
  State<_SyncFeedbackListener> createState() => _SyncFeedbackListenerState();
}

class _SyncFeedbackListenerState extends State<_SyncFeedbackListener> {
  SyncManager? _syncManager;
  bool _wasSyncing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final manager = context.read<AppState>().syncManager;
    if (manager != _syncManager) {
      _syncManager?.removeListener(_onSyncChanged);
      _syncManager = manager;
      _syncManager!.addListener(_onSyncChanged);
    }
  }

  void _onSyncChanged() {
    final manager = _syncManager;
    if (manager == null) return;
    // Uhvati prethodnu vrednost SINHRONO, pre nego što se _wasSyncing ažurira,
    // jer se frame callback (koji čita stanje) izvršava tek posle ovog poziva.
    final wasSyncing = _wasSyncing;
    _wasSyncing = manager.isSyncing;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!wasSyncing && manager.isSyncing) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
                SizedBox(width: 12),
                Text('Slanje offline porudžbina...'),
              ],
            ),
            // 20s umesto 2 min: indikator ne sme da ostane "zaglavljen" ako se
            // izvrsavanje sinhronizacije prekine bez promene `isSyncing` stanja.
            // Sam zavrsetak sync-a i dalje potvrdjuje/uklanja SnackBar.
            duration: Duration(seconds: 20),
          ),
        );
      } else if (wasSyncing && !manager.isSyncing) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        if (manager.syncedCount > 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                manager.syncedCount == 1
                    ? 'Porudžbina je sinhronizovana.'
                    : '${manager.syncedCount} porudžbine sinhronizovane.',
              ),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    });
  }

  @override
  void dispose() {
    _syncManager?.removeListener(_onSyncChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

void main() async {
  configureAppUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  AppImageCache.configureMemoryLimits();

  // U release režimu za mobilne platforme isključujemo runtime fetching sa mreže radi offline rada.
  // Na webu dozvoljavamo runtime fallback kako nedostajuća varijanta fonta nikada ne bi
  // bacila fatalni Exception u browser konzolu koji ruši Lighthouse PageSpeed reviziju.
  if (kReleaseMode && !kIsWeb) {
    GoogleFonts.config.allowRuntimeFetching = false;
  }

  // Graceful fallback za sve greške u renderovanju widgeta
  ErrorWidget.builder = (details) {
    CrashReportingService.recordFlutterError(details);
    return AppErrorWidget(details: details);
  };

  FlutterError.onError = (details) {
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
    CrashReportingService.recordFlutterError(details, fatal: true);
    LoggerService.error(
      'Flutter error',
      details.exception,
      stackTrace: details.stack,
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    CrashReportingService.recordError(error, stack, fatal: true);
    LoggerService.error(
      'Uncaught async error',
      error,
      stackTrace: stack,
    );
    return true;
  };

  await bootstrapApp();
}

/// Guard protiv dvostrukog `Supabase.initialize` pri „Pokušaj ponovo" sa
/// bootstrap error ekrana — supabase_flutter SDK baca ako je klijent vec
/// inicijalizovan.
bool _supabaseInitialized = false;

Future<void> _initializeFirebaseServices() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // Push i Crashlytics zavise od Firebase app-a, ali su međusobno
    // nezavisni — paralelno pokretanje seče vreme podizanja na max umesto zbir.
    await Future.wait([
      PushService.initialize(),
      CrashReportingService.initialize(),
    ]);
  } catch (e) {
    LoggerService.warning(
      'Firebase initialization failed - push notifications or crash reporting disabled',
      extra: {'error': e.toString()},
    );
    if (kIsWeb) {
      try {
        await CrashReportingService.initialize();
      } catch (e, st) {
        // Ranije bi neuspeh ovde izašao van bootstrapApp-a kao nerešen async
        // error i aplikacija bi ostala zaglavljena na HTML loading ekranu;
        // sada se beleži i bootstrap sigurno nastavlja do runApp-a.
        LoggerService.warning(
          'Crashlytics fallback initialization failed',
          extra: {'error': e.toString(), 'stackTrace': st.toString()},
        );
      }
    }
  }
}

/// Podize Firebase, Supabase, servise i providere, pa pokrece [runApp].
///
/// Izdvojena iz [main] kako bi bootstrap error ekran mogao da je bezbedno
/// ponovo pozove („Pokušaj ponovo"):
/// - `Firebase.initializeApp` je idempotentna (vraca postojecu aplikaciju),
/// - `Supabase.initialize` je zasticena [_supabaseInitialized] guard-om,
/// - `PushRouter` vec ima `!= null` guard-e protiv dupliranja FCM pretplata,
/// - ponovni `runApp` po Flutter dokumentaciji menja prethodni widget tree.
Future<void> bootstrapApp() async {
  // Firebase, intl 'sr' simboli, AppSettings i Supabase su nezavisni —
  // pokrećemo ih paralelno umesto sekvencijalno. Na webu Firebase ne blokira
  // prvi frejm (`runApp`), jer Crashlytics nije aktivan na webu, a PushService
  // može da se registruje u pozadini.
  final firebaseReady = _initializeFirebaseServices();
  if (kIsWeb) {
    unawaited(firebaseReady);
  }
  final intlReady = initializeDateFormatting('sr', null);
  final appSettings = AppSettingsProvider();
  final appSettingsReady = appSettings.ensureLoaded();

  Object? supabaseInitError;
  if (!_supabaseInitialized) {
    try {
      SupabaseConfig.validateConfig();

      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.publishableKey,
        // Čuva sesiju (access + refresh token) u flutter_secure_storage
        // (Keystore/Keychain) umesto plaintext SharedPreferences / localStorage.
        authOptions: FlutterAuthClientOptions(
          localStorage: SecureLocalStorage(),
        ),
      );
      _supabaseInitialized = true;
    } catch (e, st) {
      supabaseInitError = e;
      LoggerService.error('Supabase initialization failed', e, stackTrace: st);
    }
  }

  if (!kIsWeb) {
    await firebaseReady;
  }

  try {
    await appSettingsReady;
  } catch (e, st) {
    LoggerService.warning(
      'AppSettings ensureLoaded failed',
      extra: {'error': e.toString(), 'stackTrace': st.toString()},
    );
  }

  if (supabaseInitError != null) {
    runApp(_BootstrapErrorApp(
      error: supabaseInitError,
      onRetry: () => unawaited(bootstrapApp()),
    ));
    return;
  }

  try {
    await intlReady;
  } catch (e, st) {
    // Bez 'sr' datuma UI i dalje radi (fallback formatiranje) — beležimo i
    // nastavljamo umesto da blokiramo podizanje aplikacije.
    LoggerService.warning(
      'sr date symbols load failed',
      extra: {'error': e.toString(), 'stackTrace': st.toString()},
    );
  }

  // Background sync nije kritičan za prvi frejm — izvršava se usparalelno sa
  // podizanjem providera i runApp-om. Greške se i dalje beleže warning-om
  // (isto ponašanje kao ranije, samo bez blokiranja startup-a).
  unawaited(() async {
    try {
      await BackgroundSyncService.initialize();
      await BackgroundSyncService.registerPeriodicOrderSync();
    } catch (e, st) {
      LoggerService.warning(
        'Background order sync setup failed',
        extra: {'error': e.toString(), 'stackTrace': st.toString()},
      );
    }
  }());

  final supabaseService = SupabaseService();
  final ordersService = OrdersService();
  final productsService = ProductsService();
  final chatService = ChatService();
  final reviewsService = ReviewsService();
  final usersService = UsersService();

  final appState = AppState(ordersService: ordersService);
  final cartProvider = CartProvider(productsService: productsService);
  // Flush keširanih izmena korpe pri prelasku aplikacije u background/hidden:
  // `_scheduleSave()` debounce od 100 ms inače znači da poslednja mutacija
  // korpe nestaje ako korisnik odmah zatvori aplikaciju ili tab.
  AppLifecycleListener(onHide: () => unawaited(cartProvider.flush()));
  final categoriesProvider = CategoriesProvider(service: supabaseService);
  final favoritesProvider = FavoritesProvider();
  final locationProvider = LocationProvider();
  final classifiedsService = ClassifiedsService();
  final classifiedReportsService = ClassifiedReportsService();
  final classifiedsProvider = ClassifiedsProvider();
  unawaited(
    classifiedsProvider.loadCategories().catchError((e, st) {
      LoggerService.error('Failed to load classified categories at startup', e, stackTrace: st);
    }),
  );
  // Poštanski brojevi (2043 unosa, ~117 KB JSON asset) lazy se učitavaju —
  // startujemo load čim je Supabase podignut da checkout/profil autocomplete i
  // sinhronizacija grad↔broj nikad ne čekaju na disk.
  unawaited(SerbianPostalCodes.ensureLoaded());
  final router = createRouter(appState);

  // Sinhronizacija omiljenih, korpe, praćenja oglasa i korisničkog ID-a za monitoring sa statusom prijave.
  // Guard protiv redundantnih poziva i trkačkih uslova (race conditions) pri brzoj odjavi/prijavi.
  String? lastSyncedUserId;
  int lastSyncedAuthVersion = -1;
  Future<void> syncChain = Future.value();

  appState.addListener(() {
    final user = appState.user;
    final userId = (user != null && !user.isGuest) ? user.id : null;
    final currentAuthVersion = appState.authEventVersion;

    if (userId == lastSyncedUserId && currentAuthVersion == lastSyncedAuthVersion) return;
    lastSyncedUserId = userId;
    lastSyncedAuthVersion = currentAuthVersion;

    syncChain = syncChain.then((_) async {
      // Provera da li je ovaj auth event još uvek aktuelan pre nego što počne sinhronizacija
      if (appState.authEventVersion != currentAuthVersion) return;

      if (userId != null) {
        await CrashReportingService.setUserIdentifier(userId);
        await cartProvider.setUser(userId);
        await appState.syncManager.setActiveUser(userId);
        if (appState.authEventVersion != currentAuthVersion) return;

        await Future.wait([
          favoritesProvider.load(userId),
          classifiedsProvider.loadSubscriptions(),
        ]);
      } else {
        await CrashReportingService.setUserIdentifier(null);
        await cartProvider.clearForLogout();
        await appState.syncManager.setActiveUser(null);
        favoritesProvider.clear();
        classifiedsProvider.clearSubscriptions();
      }
    }).catchError((e, st) {
      LoggerService.error('Auth state sync failed', e, stackTrace: st);
    });
  });

  // Notification handling
  unawaited(
    NotificationHandlerService(router: router, appState: appState)
        .initialize()
        .catchError((e, st) {
      LoggerService.error('Failed to initialize NotificationHandlerService', e, stackTrace: st);
    }),
  );

  runApp(
    AppProviders(
      appState: appState,
      appSettings: appSettings,
      cartProvider: cartProvider,
      categoriesProvider: categoriesProvider,
      favoritesProvider: favoritesProvider,
      locationProvider: locationProvider,
      classifiedsProvider: classifiedsProvider,
      ordersService: ordersService,
      productsService: productsService,
      chatService: chatService,
      reviewsService: reviewsService,
      usersService: usersService,
      classifiedsService: classifiedsService,
      classifiedReportsService: classifiedReportsService,
      child: _ThemedRouterApp(routerConfig: router),
    ),
  );
}

/// Izoluje [MaterialApp.router] tako da samo promene [ThemeMode], [compactMode]
/// i [fontScale] grade koren aplikacije, dok promene [marketMode], [animationsEnabled]
/// ili beta banera ne izazivaju full-tree rebuild niti realokaciju [ThemeData].
class _ThemedRouterApp extends StatefulWidget {
  final RouterConfig<Object> routerConfig;

  const _ThemedRouterApp({required this.routerConfig});

  @override
  State<_ThemedRouterApp> createState() => _ThemedRouterAppState();
}

class _ThemedRouterAppState extends State<_ThemedRouterApp> {
  bool? _cachedCompactMode;
  double? _cachedFontScale;
  ThemeData? _cachedLightTheme;
  ThemeData? _cachedDarkTheme;

  void _ensureThemes(bool compactMode, double fontScale) {
    if (_cachedLightTheme != null &&
        _cachedDarkTheme != null &&
        _cachedCompactMode == compactMode &&
        _cachedFontScale == fontScale) {
      return;
    }
    _cachedCompactMode = compactMode;
    _cachedFontScale = fontScale;
    _cachedLightTheme = buildAppTheme(
      compact: compactMode,
      fontScale: fontScale,
    );
    _cachedDarkTheme = buildAppDarkTheme(
      compact: compactMode,
      fontScale: fontScale,
    );
  }

  @override
  Widget build(BuildContext context) {
    return p_provider.Selector<AppSettingsProvider,
        ({ThemeMode themeMode, bool compactMode, double fontScale})>(
      selector: (_, s) => (
        themeMode: s.themeMode,
        compactMode: s.compactMode,
        fontScale: s.fontScale,
      ),
      builder: (_, themePrefs, __) {
        _ensureThemes(themePrefs.compactMode, themePrefs.fontScale);
        return MaterialApp.router(
          title: 'Domaći market',
          theme: _cachedLightTheme,
          darkTheme: _cachedDarkTheme,
          themeMode: themePrefs.themeMode,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('sr', 'RS'),
          ],
          locale: const Locale('sr', 'RS'),
          routerConfig: widget.routerConfig,
          scrollBehavior: GlobalScrollBehavior(),
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(themePrefs.fontScale),
              ),
              child: GlobalKeyboardScroll(
                child: OfflineIndicator(
                  child: _SyncFeedbackListener(
                    child: child ??
                        const Scaffold(
                          body: Center(
                            child: CircularProgressIndicator(),
                          ),
                        ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _BootstrapErrorApp extends StatefulWidget {
  final Object error;
  final VoidCallback onRetry;

  const _BootstrapErrorApp({required this.error, required this.onRetry});

  @override
  State<_BootstrapErrorApp> createState() => _BootstrapErrorAppState();
}

class _BootstrapErrorAppState extends State<_BootstrapErrorApp> {
  bool _retrying = false;

  void _handleRetry() {
    if (_retrying) return;
    setState(() => _retrying = true);
    widget.onRetry();
    // Uspesan bootstrap menja ceo ekran novim `runApp` stablom. Ako opet
    // ne uspe, bootstrap postavlja novu _BootstrapErrorApp instancu (flag je
    // resetovan); 30s fallback pokriva samo izgubljeni odgovor.
    Future<void>.delayed(const Duration(seconds: 30), () {
      if (mounted) setState(() => _retrying = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Domaći market',
      theme: buildAppTheme(),
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.cloud_off_rounded,
                    size: 56,
                    color: Colors.redAccent,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Aplikacija trenutno ne može da se poveže sa serverom.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Proverite internet konekciju ili konfiguraciju i pokušajte ponovo.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                  if (kDebugMode) ...[
                    const SizedBox(height: 8),
                    Text(
                      widget.error.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.grey,
                        fontSize: 11,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: _retrying ? null : _handleRetry,
                    icon: _retrying
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded),
                    label: Text(
                      _retrying ? 'Povezivanje u toku...' : 'Pokušaj ponovo',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
