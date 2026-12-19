/// Pomoćni alati za URL-ove slika u Supabase Storage-u.
///
/// Omogućavaju da kartice (thumbnaili) i ostali widgeti koriste server-side transformaciju
/// (`/storage/v1/render/image/public/...?width=...&quality=...`) umesto
/// preuzimanja originalnih fajlova pune rezolucije na svaki uređaj.
class ImageUrlUtils {
  /// Podrazumevano isključeno radi kompatibilnosti sa Supabase Free tier-om
  /// (sprečava 400/404 greške kada Image Transformation nije uključen na projektu).
  /// Može se uključiti ako je projekat nadograđen na Supabase Pro plan.
  static bool serverTransformsEnabled = false;

  static bool get kServerTransformsEnabled => serverTransformsEnabled;
  static set kServerTransformsEnabled(bool val) => serverTransformsEnabled = val;

  static const String _objectPublicPath = '/storage/v1/object/public/';
  static const String _renderImagePath = '/storage/v1/render/image/public/';

  /// Vraća URL transformisane slike, ili `null` ako transformacija nije moguća
  /// (URL nije iz Supabase Storage-a, već ima parametre, ili je globalno isključena).
  static String? transformUrl(
    String originalUrl, {
    int? width,
    int? height,
    int quality = 80,
    String? resize,
  }) {
    if (!kServerTransformsEnabled) return null;
    if (originalUrl.isEmpty) return null;

    final idx = originalUrl.indexOf(_objectPublicPath);
    if (idx < 0) return null;
    // Već ima parametre (signed URL / već transformisano) – ne diraj.
    if (originalUrl.contains('?')) return null;

    final before = originalUrl.substring(0, idx);
    final after = originalUrl.substring(idx + _objectPublicPath.length);

    final queryParams = <String>[];
    if (width != null) queryParams.add('width=$width');
    if (height != null) queryParams.add('height=$height');
    queryParams.add('quality=$quality');
    if (resize != null && resize.isNotEmpty) queryParams.add('resize=$resize');

    return '$before$_renderImagePath$after?${queryParams.join('&')}';
  }

  static bool _isR2Host(String host) {
    final clean = host.toLowerCase();
    return clean == 'cdn.domacimarket.rs' ||
        clean.endsWith('.r2.dev') ||
        clean.endsWith('.r2.cloudflarestorage.com');
  }

  static const String _r2ThumbSuffix = '_400';

  /// Izvodi URL thumbnail varijante koja se uploaduje uz original
  /// (`<stem>_400.<ext>` na istom hostu i putanji).
  ///
  /// Radi samo za javne Cloudflare R2 domene (custom CDN, r2.dev,
  /// cloudflarestorage) i NE zavisi od [serverTransformsEnabled] — thumb
  /// fizički postoji u R2 bucketu, pa nije potreban Supabase transform servis.
  /// Ako thumb ne postoji (legacy slike), `AppNetworkImage` ima spreman
  /// fallback na originalni URL (errorBuilder retry, jednom po instanci).
  /// URL-ovi sa query parametrima (npr. profile cache-bust `?t=`) vraćaju null.
  static String? r2ThumbnailUrl(String originalUrl) {
    if (originalUrl.isEmpty || originalUrl.contains('?')) return null;
    final uri = Uri.tryParse(originalUrl);
    if (uri == null || !uri.hasScheme || uri.path.isEmpty) return null;
    if (!_isR2Host(uri.host)) return null;

    final path = uri.path;
    final lastSlash = path.lastIndexOf('/');
    final lastDot = path.lastIndexOf('.');
    if (lastDot <= lastSlash) return null; // bez ekstenzije — nema konvencije

    final thumbPath =
        path.replaceRange(lastDot, lastDot, _r2ThumbSuffix);
    if (thumbPath == path) return null;
    return uri.replace(path: thumbPath).toString();
  }

  /// Thumbnail za kartice (podrazumevano 400px širina, kvalitet 80)
  static String? thumbnailUrl(
    String originalUrl, {
    int width = 400,
    int quality = 80,
  }) =>
      r2ThumbnailUrl(originalUrl) ??
      transformUrl(originalUrl, width: width, quality: quality);

  /// Za male ikone i avatare (podrazumevano 120px širina/visina)
  static String? iconUrl(
    String originalUrl, {
    int size = 120,
    int quality = 80,
  }) =>
      // R2 thumb (400px) je i za ikonce daleko manji od originala (1200px).
      r2ThumbnailUrl(originalUrl) ??
      transformUrl(originalUrl, width: size, height: size, quality: quality);

  /// Za veće prikaze na ekranu detalja (podrazumevano 800px širina)
  static String? detailUrl(
    String originalUrl, {
    int width = 800,
    int quality = 85,
  }) =>
      transformUrl(originalUrl, width: width, quality: quality);
}