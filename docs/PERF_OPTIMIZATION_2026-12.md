# Performanse — status i sledeći koraci (2026-12)

> Radni dokument: gde smo stali sa optimizacijama. Ažurirati pri svakom krugu.

## Završeno i validirano (krug 1 + krug 2)

Sve prošlo: `flutter analyze --fatal-infos` (0 nalaza) · `flutter test` (+1052, 0 fail) ·
`tsc --noEmit` (functions) · `flutter build web --release` · svi CI guard-i.

### Krug 1 — Web bundle i startup
| Izmena | Efekat |
|---|---|
| `assets/icon/` uklonjen iz pubspec `assets:` | −571 KB za sve web korisnike (fajl ostaje na disku za `flutter_launcher_icons`) |
| `bootstrapApp()` paralelizacija | Push+Crashlytics `Future.wait`; intl/AppSettings/Supabase paralelno; BackgroundSync fire-and-forget; web Crashlytics fallback dobija try/catch (pre je neuspeh ostavljao aplikaciju na HTML loading ekranu) |
| Statične slike → WebP (Pillow, jednokratno) | header_logo 299→62 KB, logo_v2 161→24 KB, hero 266→163 KB, kategorije 313→75 KB — ukupno **−714 KB**; reference ažurirane u 11 Dart fajlova; `optimize_assets` komentar objašnjava da `image` paket nema WebP enkoder |
| `Roboto-Light.ttf` obrisan | Nigde se ne koristi (nema `FontWeight.w300`); `bundled_fonts_test` ažuriran sa upozorenjem protiv vraćanja |
| Assets dir u bundle-u | 4,2 MB → 2,89 MB |

### Krug 2 — Thumbnail pipeline, postal JSON, Functions
| Izmena | Efekat |
|---|---|
| Multipart upload `file`+`thumb` (400px) na isti `/api/upload` (klijent ručno gradi multipart kroz `http.post` radi kompatibilnosti sa mock-ovima/testovima) | Jedan request po slici umesto dva; rate-limit (20/5min) nedirnut |
| Server (`functions/api/upload.ts`): multipart grana sa istim validacijama (magic bytes, 10 MB, path sanitizacija, `profiles` odbija thumb), `deriveThumbKey()`, paralelan R2 upis sa `immutable` headerima | Legacy single-file tok netaknut → stari klijenti rade bez izmena |
| Prikaz: `ImageUrlUtils.r2ThumbnailUrl()` izvodi `<stem>_400.<ext>` za R2 hostove, **nezavisno od `serverTransformsEnabled`**; `thumbnailUrl`/`iconUrl` kompozicija R2→Supabase render | Nove slike u gridu: ~25 KB umesto 120–150 KB (**5–8× manje prenoosa**); legacy slike padaju na original preko postojećeg `_useServerTransform` errorBuilder retry-a (jednom po instanci) |
| Brisanje originala → best-effort brisanje `_400` varijante (`_r2Delete` helper) | Nema orfana thumb-ova |
| Poštanski brojevi: 4 Dart konstantna fajla (~150 KB) → `assets/data/serbian_postal_codes.json` (77,5 KB, kompaktan) lazy učitan; `SerbianPostalCodes.ensureLoaded()` idempotentan, bootstrap hook u `main.dart` | `main.dart.js` **6,33 → 6,22 MB**; potvrđeno da su stringovi („Beograd Voždovac") nestali iz JS; JSON gzip-uje se na CDN-u; startup parsiranje 2043 objekata nestaje iz boot-a |
| `directory-ssr.ts`: modul-scope keš anonimnog Supabase klijenta po `URL|ANON_KEY` | SSR/bot zahtevi preskaču rekonstrukciju klijenta (isolate ostaje topao) |

### Ključne lekcije/napomene
- `flutter build web --no-pub` posle izmene pubspec `assets:` koristi STARI asset manifest → **uvek `flutter pub get` pre build-a** kad se menja pubspec.
- Lucide/CupertinoIcons/MaterialIcons fontovi već se tree-shake-uju pri release build-u (ne treba ručno subsetovati).
- Chat slike koriste privatni Supabase `chat-images` bucket sa signed URL-ovima — izvan R2 thumb konvencije (namerno).

## Sledeći koraci (po prioritetu)

1. **D) Denormalizacija `order_count` / `avg_rating` / `review_count` na `products`** — trenutno `products_with_ratings` view svaki upit plaća 2 agregacije preko `reviews`+`orders`; `get_home_products` RPC sort bez indeksa; **nekonzistentni statusi: view broji 5 statusa, RPC samo 2** („Popularno" bedž se razlikuje home vs kategorija!). Plan: kolone + trigeri na `reviews`/`orders`, view na kolone, ujednačiti status listu, indeks `(order_count DESC, created_at DESC)`. Posle migracije obavezno `dart run tool/squash_migrations.dart` (bez `--check`) da se regeneriše `supabase/schema.sql` snapshot, pa `supabase db push`.
2. **SSR bot keširanje** — u `functions/_middleware.ts` dodati `caches.default` (`waitUntil(ctx.cache.put(...))`) SAMO za bot grane (bot-only ključ npr. `?__botssr=1` da ljudski SPA tok nikad ne dobije keširani SSR HTML); TTL 300 s.
3. **WASM pilot** — `flutter build web --release --wasm` (JS fallback automatski); `web/_headers` već ima pravila za `main.dart.wasm`.
4. (Opciono) `ImageCodecs`/Canvas kompresija za web umesto `image` paketa u `ImageCompressionService` (conditional import `*_web.dart`/`*_io.dart`) — skida još ~1,5 MB iz JS bundla.
5. (Opciono) Cache-Control na SSR direktorijum odgovorima — pažljivo (vidi tačku 2, bezbednije kroz eksplicitni Cache API).

## Deploy napomene
- `functions/` izmene idu automatski prvim `npm run deploy:all` (wrangler čita root `./functions`).
- Klijent ↔ server potpuno unakrsno retrokompatibilni → redosled deploy-a nebitan.
- Vizuelno pregledati `assets/images/hero_farm_banner.webp` na desktop-u pre objave (lossy re-konverzija JPEG→WebP q80).
