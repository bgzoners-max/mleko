import 'url_strategy_stub.dart'
    if (dart.library.js_interop) 'url_strategy_web.dart' as impl;

/// Konfiguriše clean Path URL strategiju na Web-u (bez `/#/` fragmenta)
/// kako bi kopirani linkovi bili deljivi na mrežama i vidljivi Cloudflare SSR-u.
void configureAppUrlStrategy() => impl.configureAppUrlStrategy();
