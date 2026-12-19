import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../models/app_error.dart';
import '../core/logger_service.dart';
import 'image_compression_service.dart';

/// Storage za slike – podržava Cloudflare R2 (primarni sa 0$ egress troškovima)
/// sa automatskim fallback-om na Supabase Storage.
class StorageService {
  static final StorageService _instance = StorageService._internal();

  /// Podržava standardni singleton poziv `StorageService()` kao i opciono
  /// injektovanje zavisnosti u unit testovima.
  factory StorageService({
    http.Client? httpClient,
    SupabaseClient? supabaseClient,
    String? Function()? accessTokenProvider,
    String? apiBaseUrl,
  }) {
    if (httpClient != null ||
        supabaseClient != null ||
        accessTokenProvider != null ||
        apiBaseUrl != null) {
      return StorageService._(
        httpClient: httpClient,
        supabaseClient: supabaseClient,
        accessTokenProvider: accessTokenProvider,
        apiBaseUrl: apiBaseUrl,
      );
    }
    return _instance;
  }

  StorageService._internal()
      : _httpClient = null,
        _supabaseClient = null,
        _accessTokenProvider = null,
        _apiBaseUrlOverride = null;

  StorageService._({
    http.Client? httpClient,
    SupabaseClient? supabaseClient,
    String? Function()? accessTokenProvider,
    String? apiBaseUrl,
  })  : _httpClient = httpClient,
        _supabaseClient = supabaseClient,
        _accessTokenProvider = accessTokenProvider,
        _apiBaseUrlOverride = apiBaseUrl;

  final http.Client? _httpClient;
  final SupabaseClient? _supabaseClient;
  final String? Function()? _accessTokenProvider;
  final String? _apiBaseUrlOverride;

  static const _uuid = Uuid();
  static const _bucketProducts = 'product-images';
  static const _bucketProfiles = 'profiles';
  static const _bucketFarmGallery = 'farm-gallery';

  /// Maksimalna dozvoljena veličina slike za upload (10 MB)
  static const int maxUploadBytes = 10 * 1024 * 1024;

  /// Timeout za R2 upload (prilagođen ruralnim mobilnim vezama i fajlovima do 10 MB)
  static const Duration r2UploadTimeout = Duration(seconds: 60);

  /// Timeout za R2 brisanje fajla
  static const Duration r2DeleteTimeout = Duration(seconds: 15);

  /// Javni R2 custom domen za serviranje medija sa Cloudflare Anycast CDN-a
  static const r2PublicBaseUrl = 'https://cdn.domacimarket.rs';

  /// Proverava da li javni URL pripada Cloudflare R2 skladištu.
  static bool isR2PublicUrl(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase();
    if (host == null || host.isEmpty) return false;
    return host == 'cdn.domacimarket.rs' ||
        host.endsWith('.r2.dev') ||
        host.endsWith('.r2.cloudflarestorage.com');
  }

  /// Proverava da li javni URL pripada dozvoljenom skladištu aplikacije (R2 ili Supabase Storage).
  static bool isAllowedStorageUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme.toLowerCase() != 'https') return false;
    if (isR2PublicUrl(url)) return true;
    final host = uri.host.toLowerCase();
    return host.endsWith('.supabase.co') &&
        uri.path.contains('/storage/v1/object/');
  }

  /// Autoritativni bazni URL za pozivanje Cloudflare Pages funkcija
  String get _apiBaseUrl {
    if (_apiBaseUrlOverride != null) return _apiBaseUrlOverride;
    if (kIsWeb) {
      final origin = Uri.base.origin;
      if (!origin.contains('localhost') && !origin.contains('127.0.0.1')) {
        return origin;
      }
    }
    return 'https://domacimarket.pages.dev';
  }

  SupabaseClient get _effectiveSupabaseClient =>
      _supabaseClient ?? Supabase.instance.client;

  String? _resolveAccessToken() {
    if (_accessTokenProvider != null) {
      return _accessTokenProvider();
    }
    return _effectiveSupabaseClient.auth.currentSession?.accessToken;
  }

  /// Stroga detekcija ekstenzije i MIME tipa po „magic bytes“ zaglavlju.
  /// Vraća `null` za sve fajlove koji nisu validan JPEG, PNG ili WebP.
  static ({String ext, String mimeType})? tryDetectMimeAndExt(List<int> bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return (ext: 'jpg', mimeType: 'image/jpeg');
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return (ext: 'png', mimeType: 'image/png');
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return (ext: 'webp', mimeType: 'image/webp');
    }
    return null;
  }

  /// Detektuje ekstenziju i MIME tip na osnovu „magic bytes“ u zaglavlju fajla.
  static ({String ext, String mimeType}) detectMimeAndExt(List<int> bytes) {
    return tryDetectMimeAndExt(bytes) ?? (ext: 'jpg', mimeType: 'image/jpeg');
  }

  /// Validira veličinu i stvarni binarni format slike (JPEG/PNG/WebP, <= 10 MB).
  static ({String ext, String mimeType}) validateImageBytes(List<int> bytes) {
    if (bytes.isEmpty) {
      throw AppError(
        message: 'Empty image payload',
        userMessage: 'Fajl slike je prazan.',
        type: ErrorType.validation,
      );
    }
    if (bytes.length > maxUploadBytes) {
      throw AppError(
        message: 'Image exceeds maxUploadBytes (${bytes.length} > $maxUploadBytes)',
        userMessage: 'Slika je prevelika (maksimalno 10 MB).',
        type: ErrorType.validation,
      );
    }
    final detected = tryDetectMimeAndExt(bytes);
    if (detected == null) {
      throw AppError(
        message: 'Unsupported image magic bytes',
        userMessage:
            'Nepodržan format slike. Dozvoljeni su samo JPEG, PNG i WebP fajlovi.',
        type: ErrorType.validation,
      );
    }
    return detected;
  }

  /// Izvodi putanju thumbnail varijante: `u/abc.jpg` → `u/abc_400.jpg`.
  /// Vraća `null` ako putanja nema ekstenziju (nema konvencije za thumb).
  /// Preslikana je sa serverske logike u `functions/api/upload.ts`.
  static String? deriveR2ThumbPath(String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return null;
    final lastSlash = trimmed.lastIndexOf('/');
    final lastDot = trimmed.lastIndexOf('.');
    if (lastDot <= lastSlash) return null;
    return trimmed.replaceRange(lastDot, lastDot, '_400');
  }

  /// Gradi ručno standardno `multipart/form-data` telo sa `file` i `thumb`
  /// poljima. Koristi običan `http.post` + sirove bajtove (bez `MultipartRequest`)
  /// radi potpune kompatibilnosti sa postojećim http klijentom i testovima.
  static ({List<int> body, String contentType}) _buildMultipartBody({
    required List<int> original,
    required String originalMime,
    required List<int> thumbnail,
    required String thumbMime,
    required String fileName,
    required String thumbFileName,
  }) {
    final boundary =
        'mleko-${DateTime.now().microsecondsSinceEpoch}-${original.length}';
    const lb = '\r\n';
    final parts = <List<int>>[];

    void addFileField(
      String name,
      String filename,
      String mime,
      List<int> bytes,
    ) {
      parts
        ..add(ascii.encode(
          '--$boundary$lb'
          'Content-Disposition: form-data; name="$name"; filename="$filename"$lb'
          'Content-Type: $mime$lb$lb',
        ))
        ..add(bytes)
        ..add(ascii.encode(lb));
    }

    addFileField('file', fileName, originalMime, original);
    addFileField('thumb', thumbFileName, thumbMime, thumbnail);
    parts.add(ascii.encode('--$boundary--$lb'));

    final body = <int>[for (final p in parts) ...p];
    return (
      body: body,
      contentType: 'multipart/form-data; boundary=$boundary',
    );
  }

  /// Pomoćni metod za upload: pokušava Cloudflare R2, sa fallbackom na Supabase.
  ///
  /// Ako je dostupna [thumbnail] varijanta (400px), original i thumb šalju se u
  /// jednom multipart zahtevu — server upisuje `file` pod traženom putanjom i
  /// `thumb` pod `<stem>_400.<ext>` u istom direktorijumu. Ako multipart ne
  /// prođe (npr. starija serverska verzija), sledi klasičan single-file upload
  /// originala — mrežni tok radi kao i ranije, samo bez thumb koristi.
  Future<String> _uploadFile({
    required String bucket,
    required String subPath,
    required Uint8List data,
    required ({String ext, String mimeType}) mimeInfo,
    bool cacheBust = false,
    Uint8List? thumbnail,
  }) async {
    final fullPath = '$bucket/$subPath';

    // 1. Primarni upload na Cloudflare R2 preko Pages funkcije
    try {
      final uri = Uri.parse(
        '$_apiBaseUrl/api/upload?path=${Uri.encodeComponent(fullPath)}',
      );
      final accessToken = _resolveAccessToken();
      final headers = <String, String>{
        'Content-Type': mimeInfo.mimeType,
      };
      if (accessToken != null) {
        headers['Authorization'] = 'Bearer $accessToken';
      }

      List<int> body = data;
      if (thumbnail != null) {
        final multipart = _buildMultipartBody(
          original: data,
          originalMime: mimeInfo.mimeType,
          thumbnail: thumbnail,
          thumbMime: mimeInfo.mimeType,
          fileName: subPath.split('/').last,
          thumbFileName:
              deriveR2ThumbPath(subPath.split('/').last) ?? subPath,
        );
        headers['Content-Type'] = multipart.contentType;
        body = multipart.body;
      }

      final postFuture = _httpClient != null
          ? _httpClient.post(uri, headers: headers, body: body)
          : http.post(uri, headers: headers, body: body);
      final response = await postFuture.timeout(r2UploadTimeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final url = json['url'] as String? ?? '$r2PublicBaseUrl/$fullPath';
        if (cacheBust) {
          final ts = DateTime.now().millisecondsSinceEpoch;
          return '$url?t=$ts';
        }
        return url;
      }
      LoggerService.warning(
        'R2 upload vratio neočekivan HTTP status, prelazak na Supabase fallback',
        extra: {
          'statusCode': response.statusCode,
          'path': fullPath,
        },
      );
    } catch (e) {
      LoggerService.warning(
        'R2 upload nije uspeo, prelazak na Supabase fallback',
        extra: {
          'path': fullPath,
          'error': e.toString(),
        },
      );
    }

    // 2. Sigurnosni fallback na Supabase Storage
    final client = _effectiveSupabaseClient;
    await client.storage.from(bucket).uploadBinary(
      subPath,
      data,
      fileOptions: FileOptions(contentType: mimeInfo.mimeType, upsert: true),
    );
    final publicUrl = client.storage.from(bucket).getPublicUrl(subPath);
    if (cacheBust) {
      final ts = DateTime.now().millisecondsSinceEpoch;
      return '$publicUrl?t=$ts';
    }
    return publicUrl;
  }

  Future<String> uploadProfileImage(
    String userId,
    List<int> bytes, {
    bool compress = true,
  }) async {
    // Namerno BEZ thumbnail varijante: profilne slike su već male (512px,
    // 30–60 KB), menjaju se redovno i koriste cache-bust `?t=` koji onemogućava
    // izvođenje thumb URL-a (`r2ThumbnailUrl` vraća null za URL sa query-jem).
    final rawData = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    validateImageBytes(rawData);
    final data = compress
        ? await ImageCompressionService().compressProfileImage(rawData)
        : rawData;
    final mimeInfo = validateImageBytes(data);
    final subPath = '$userId.${mimeInfo.ext}';
    return _uploadFile(
      bucket: _bucketProfiles,
      subPath: subPath,
      data: data,
      mimeInfo: mimeInfo,
      cacheBust: true,
    );
  }

  Future<String> uploadProductImage(
    String userId,
    List<int> bytes,
    int index, {
    bool compress = true,
  }) async {
    final rawData = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    validateImageBytes(rawData);
    final data = compress
        ? await ImageCompressionService().compressImage(rawData)
        : rawData;

    // Thumbnail varijanta (400px) za grid kartice — izvodi se pri prikazu
    // [ImageUrlUtils.r2ThumbnailUrl] i pada na original ako ne postoji.
    final thumbCandidate =
        await ImageCompressionService().compressCardThumbnail(data);
    final thumbnail = thumbCandidate.length == data.length
        ? null // dekodiranje nije uspelo (klijent poslao ne-sliku) — nema thumb-a
        : thumbCandidate;

    final mimeInfo = validateImageBytes(data);
    final name = '${_uuid.v4()}.${mimeInfo.ext}';
    final subPath = '$userId/$name';
    return _uploadFile(
      bucket: _bucketProducts,
      subPath: subPath,
      data: data,
      mimeInfo: mimeInfo,
      cacheBust: false,
      thumbnail: thumbnail,
    );
  }

  Future<String> uploadFarmGalleryImage(
    String sellerId,
    List<int> bytes,
    int index, {
    bool compress = true,
  }) async {
    final rawData = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    validateImageBytes(rawData);
    final data = compress
        ? await ImageCompressionService().compressImage(rawData)
        : rawData;

    // Thumbnail varijanta (400px) za galeriju — slika konvencija kao kod proizvoda.
    final thumbCandidate =
        await ImageCompressionService().compressCardThumbnail(data);
    final thumbnail = thumbCandidate.length == data.length
        ? null
        : thumbCandidate;

    final mimeInfo = validateImageBytes(data);
    final name = '${_uuid.v4()}.${mimeInfo.ext}';
    final subPath = '$sellerId/$name';
    return _uploadFile(
      bucket: _bucketFarmGallery,
      subPath: subPath,
      data: data,
      mimeInfo: mimeInfo,
      cacheBust: false,
      thumbnail: thumbnail,
    );
  }

  /// Izdvaja storage putanju iz public URL-a (čista funkcija, testabilna).
  /// Vraća `null` ako URL ne pripada zadatom bucketu ili sadrži nedozvoljene segmente.
  /// Odbacuje query parametre (npr. `?t=...` cache-buster).
  static String? extractPathFromPublicUrl(String bucket, String url) {
    final marker = '/$bucket/';
    final idx = url.indexOf(marker);
    if (idx < 0) return null;
    var path = url.substring(idx + marker.length);
    final qIdx = path.indexOf('?');
    if (qIdx >= 0) path = path.substring(0, qIdx);
    if (path.isEmpty || path.startsWith('/') || path.contains('..')) {
      return null;
    }
    return path;
  }

  /// Briše fajl iz R2 upload funkcije za potpunu putanju (`bucket/user/file`).
  /// Vraća `true` kod 2xx, `false` inače (uz WARNING log kao i ranije).
  Future<bool> _r2Delete(String fullPath) async {
    try {
      final uri = Uri.parse(
        '$_apiBaseUrl/api/upload?path=${Uri.encodeComponent(fullPath)}',
      );
      final accessToken = _resolveAccessToken();
      final headers = <String, String>{};
      if (accessToken != null) {
        headers['Authorization'] = 'Bearer $accessToken';
      }
      final deleteFuture = _httpClient != null
          ? _httpClient.delete(uri, headers: headers)
          : http.delete(uri, headers: headers);
      final response = await deleteFuture.timeout(r2DeleteTimeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return true;
      }
      LoggerService.warning(
        'R2 brisanje fajla nije uspelo (HTTP status)',
        extra: {
          'path': fullPath,
          'statusCode': response.statusCode,
        },
      );
      return false;
    } catch (e) {
      LoggerService.warning(
        'R2 brisanje fajla nije uspelo',
        extra: {
          'path': fullPath,
          'error': e.toString(),
        },
      );
      return false;
    }
  }

  /// Briše fajl iz zadatog bucketa na osnovu public URL-a.
  /// Podržava i Cloudflare R2 (uključujući custom domen) i legacy Supabase Storage URL-ove.
  /// Vraća `true` ako je fajl uspešno obrisan, `false` ako brisanje nije uspelo ili putanja nije validna.
  Future<bool> deleteFileByBucket(String bucket, String url) async {
    if (!isAllowedStorageUrl(url)) {
      if (url.trim().isNotEmpty) {
        LoggerService.warning(
          'Preskočeno brisanje fajla: URL ne pripada dozvoljenom skladištu',
          extra: {'bucket': bucket, 'url': url},
        );
      }
      return false;
    }

    final path = extractPathFromPublicUrl(bucket, url);
    if (path == null) {
      if (url.trim().isNotEmpty) {
        LoggerService.warning(
          'Preskočeno brisanje fajla: URL ne pripada očekivanom bucketu',
          extra: {'bucket': bucket, 'url': url},
        );
      }
      return false;
    }

    if (isR2PublicUrl(url)) {
      if (!await _r2Delete('$bucket/$path')) {
        return false;
      }
      // Best-effort brisanje thumbnail varijante (`<stem>_400.<ext>`):
      // legacy slike je nemaju, pa se eventualni neuspeh ignoriše bez ikakvog
      // uticaja na rezultat brisanja originala.
      final thumbPath = deriveR2ThumbPath(path);
      if (thumbPath != null) {
        await _r2Delete('$bucket/$thumbPath');
      }
      return true;
    }

    // Supabase brisanje za starije slike ili fallback URL-ove
    try {
      final client = _effectiveSupabaseClient;
      await client.storage.from(bucket).remove([path]);
      return true;
    } catch (e) {
      LoggerService.warning(
        'Supabase brisanje fajla nije uspelo',
        extra: {
          'bucket': bucket,
          'path': path,
          'error': e.toString(),
        },
      );
      return false;
    }
  }

  /// Briše fajl iz `product-images` na osnovu public URL-a.
  Future<bool> deleteFileByPublicUrl(String url) =>
      deleteFileByBucket(_bucketProducts, url);
}
