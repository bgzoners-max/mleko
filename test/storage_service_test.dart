import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:mleko/services/core/logger_service.dart';
import 'package:mleko/services/media/storage_service.dart';

class _MockStorageHttpClient extends http.BaseClient {
  _MockStorageHttpClient(this.handler);

  final Future<http.Response> Function(http.Request request, List<int> bodyBytes)
      handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final req = request as http.Request;
    final bodyBytes = req.bodyBytes;
    final res = await handler(req, bodyBytes);
    return http.StreamedResponse(
      Stream<List<int>>.fromIterable([res.bodyBytes]),
      res.statusCode,
      headers: res.headers,
      request: req,
    );
  }
}

void main() {
  group('StorageService.detectMimeAndExt', () {
    test('prepoznaje validan JPEG po magic bajtovima', () {
      final result =
          StorageService.detectMimeAndExt([0xFF, 0xD8, 0xFF, 0xE0, 0x00]);
      expect(result.ext, 'jpg');
      expect(result.mimeType, 'image/jpeg');
    });

    test('prepoznaje validan PNG po magic bajtovima', () {
      final result = StorageService.detectMimeAndExt([
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x00,
        0x00,
      ]);
      expect(result.ext, 'png');
      expect(result.mimeType, 'image/png');
    });

    test('prepoznaje validan WebP (RIFF....WEBP sa 0x50 za P)', () {
      final result = StorageService.detectMimeAndExt([
        0x52, 0x49, 0x46, 0x46, // RIFF
        0x24, 0x00, 0x00, 0x00, // veličina
        0x57, 0x45, 0x42, 0x50, // WEBP
      ]);
      expect(result.ext, 'webp');
      expect(result.mimeType, 'image/webp');
    });

    test('ne prepoznaje WEB@ (0x40) kao WebP već vraća fallback', () {
      final result = StorageService.detectMimeAndExt([
        0x52,
        0x49,
        0x46,
        0x46,
        0x24,
        0x00,
        0x00,
        0x00,
        0x57,
        0x45,
        0x42,
        0x40,
      ]);
      expect(result.mimeType, isNot('image/webp'));
    });
  });

  group('StorageService R2 konfiguracija i URL detekcija', () {
    test('podrazumevani javni R2 domen je produkcioni custom CDN', () {
      expect(StorageService.r2PublicBaseUrl, 'https://cdn.domacimarket.rs');
    });

    test('upload timeout je prilagodjen sporijim vezama (60s)', () {
      expect(StorageService.r2UploadTimeout, const Duration(seconds: 60));
    });

    test('isR2PublicUrl prepoznaje r2.dev, cloudflarestorage i custom CDN domen',
        () {
      expect(
        StorageService.isR2PublicUrl(
          'https://pub-2969918b7c1b48209c4865c154b4e51d.r2.dev/product-images/a.jpg',
        ),
        isTrue,
      );
      expect(
        StorageService.isR2PublicUrl(
          'https://cdn.domacimarket.rs/product-images/a.jpg',
        ),
        isTrue,
      );
      expect(
        StorageService.isR2PublicUrl(
          'https://bucket.account.r2.cloudflarestorage.com/product-images/a.jpg',
        ),
        isTrue,
      );
      expect(
        StorageService.isR2PublicUrl(
          'https://x.supabase.co/storage/v1/object/public/product-images/a.jpg?ref=r2.dev',
        ),
        isFalse,
      );
    });
  });

  group('StorageService.deriveR2ThumbPath', () {
    test('izvodi _400 sufiks pre ekstenzije', () {
      expect(StorageService.deriveR2ThumbPath('u1/abc.jpg'), 'u1/abc_400.jpg');
      expect(StorageService.deriveR2ThumbPath('u1/a/b.png'), 'u1/a/b_400.png');
      expect(StorageService.deriveR2ThumbPath('x.webp'), 'x_400.webp');
    });

    test('bez ekstenzije ili prazna putanja vraćaju null', () {
      expect(StorageService.deriveR2ThumbPath('u1/noext'), isNull);
      expect(StorageService.deriveR2ThumbPath(''), isNull);
    });
  });

  group('StorageService upload i brisanje', () {
    test('uploadProductImage salje JWT i vraca R2 URL kada server vrati 200',
        () async {
      http.Request? captured;
      final service = StorageService(
        apiBaseUrl: 'https://domacimarket.rs',
        accessTokenProvider: () => 'jwt-token-123',
        httpClient: _MockStorageHttpClient((req, body) async {
          captured = req;
          return http.Response(
            jsonEncode({
              'success': true,
              'url':
                  'https://cdn.domacimarket.rs/product-images/u1/test.jpg',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final url = await service.uploadProductImage(
        'u1',
        Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00]),
        0,
        compress: false,
      );

      expect(
        url,
        'https://cdn.domacimarket.rs/product-images/u1/test.jpg',
      );
      expect(captured?.method, 'POST');
      expect(captured?.headers['Authorization'], 'Bearer jwt-token-123');
      expect(captured?.url.path, '/api/upload');
    });

    test('uploadProductImage salje multipart sa file i thumb za realnu sliku',
        () async {
      http.Request? captured;
      final service = StorageService(
        apiBaseUrl: 'https://domacimarket.rs',
        accessTokenProvider: () => 'jwt-token-123',
        httpClient: _MockStorageHttpClient((req, body) async {
          captured = req;
          return http.Response(
            jsonEncode({
              'success': true,
              'url':
                  'https://cdn.domacimarket.rs/product-images/u1/real.jpg',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      // Realna JPEG slika umesto magic-only bajtova da kompresija (i thumb)
      // uspe — inače bi upload ostao legacy single-file bez thumb polja.
      final image = img.Image(width: 1600, height: 900);
      img.fill(image, color: img.ColorRgb8(120, 80, 40));
      final realBytes =
          Uint8List.fromList(img.encodeJpg(image, quality: 95));

      final url = await service.uploadProductImage('u1', realBytes, 0);

      expect(url, 'https://cdn.domacimarket.rs/product-images/u1/real.jpg');

      final contentTypeHeader =
          captured?.headers['Content-Type'] ?? captured?.headers['content-type'];
      expect(contentTypeHeader, contains('multipart/form-data'));

      final bodyText = latin1.decode(captured!.bodyBytes);
      expect(bodyText, contains('name="file"'));
      expect(bodyText, contains('name="thumb"'));
      expect(bodyText, contains(RegExp(r'filename="[^"]*_400\.jpg"')));
      // Original i thumb u telu: barem 2 JPEG magic zaglavlja (FF D8 FF).
      var jpegMagics = 0;
      final bytes = captured!.bodyBytes;
      for (var i = 0; i + 2 < bytes.length; i++) {
        if (bytes[i] == 0xFF && bytes[i + 1] == 0xD8 && bytes[i + 2] == 0xFF) {
          jpegMagics++;
        }
      }
      expect(jpegMagics, greaterThanOrEqualTo(2));
    });

    test('deleteFileByBucket vraca true za 200 OK na r2.dev i custom domenu',
        () async {
      final deletedPaths = <String?>[];
      final service = StorageService(
        apiBaseUrl: 'https://domacimarket.rs',
        accessTokenProvider: () => 'jwt-token-123',
        httpClient: _MockStorageHttpClient((req, _) async {
          deletedPaths.add(req.url.queryParameters['path']);
          return http.Response('{"success":true}', 200);
        }),
      );

      final r2Ok = await service.deleteFileByPublicUrl(
        'https://pub-2969918b7c1b48209c4865c154b4e51d.r2.dev/product-images/u1/a.jpg',
      );
      final cdnOk = await service.deleteFileByPublicUrl(
        'https://cdn.domacimarket.rs/product-images/u1/b.jpg?t=123',
      );

      // Uspesno brisanje originala pokrece i best-effort brisanje _400 thumba.
      expect(r2Ok, isTrue);
      expect(cdnOk, isTrue);
      expect(deletedPaths, [
        'product-images/u1/a.jpg',
        'product-images/u1/a_400.jpg',
        'product-images/u1/b.jpg',
        'product-images/u1/b_400.jpg',
      ]);
    });

    test('deleteFileByBucket vraca false i loguje WARNING pri HTTP 500 i izuzetku',
        () async {
      final failHttpService = StorageService(
        apiBaseUrl: 'https://domacimarket.rs',
        accessTokenProvider: () => 'jwt-token-123',
        httpClient: _MockStorageHttpClient((req, _) async {
          return http.Response('{"error":"boom"}', 500);
        }),
      );

      final httpResult = await failHttpService.deleteFileByPublicUrl(
        'https://pub-2969918b7c1b48209c4865c154b4e51d.r2.dev/product-images/u1/err.jpg',
      );
      expect(httpResult, isFalse);
      expect(
        LoggerService.recentLogs.last.level,
        'WARNING',
      );
      expect(
        LoggerService.recentLogs.last.extra?['statusCode'],
        500,
      );

      final throwService = StorageService(
        apiBaseUrl: 'https://domacimarket.rs',
        accessTokenProvider: () => 'jwt-token-123',
        httpClient: _MockStorageHttpClient((req, _) async {
          throw http.ClientException('Network down');
        }),
      );

      final throwResult = await throwService.deleteFileByPublicUrl(
        'https://cdn.domacimarket.rs/product-images/u1/offline.jpg',
      );
      expect(throwResult, isFalse);
      expect(LoggerService.recentLogs.last.level, 'WARNING');
      expect(
        LoggerService.recentLogs.last.extra?['path'],
        'product-images/u1/offline.jpg',
      );
    });
  });
}
