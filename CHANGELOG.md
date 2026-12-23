# Changelog

Sve značajne promene na projektu **Domaći Market** (`mleko`) dokumentuju se u ovom fajlu.
Format prati [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [Nepotpisano] - 2026-12-23 — Paket A (P0), Paket B (P1), Paket C (P2) & Paket D (P3)

### Added
- **Upozorenje na ekstremnu cenu pri objavi proizvoda (`C4`)** (`product_form_validator.dart`, `product_publish_helpers.dart`, `add_edit_product_screen.dart`): neblokirajući dijalog potvrde kada osnovna cena ili cena varijante prelazi `5.000 RSD` po jedinici mere, radi sprečavanja greške „nula viška” (npr. `16.000` umesto `1.600` din/kg).
- **Admin kontrola dostupnosti na stranici proizvoda (`C4`)** (`product_admin_moderation_bar.dart`, `product_detail_screen.dart`): administratorima se na detaljima proizvoda prikazuje traka za trenutno skrivanje spornog proizvoda iz prodaje (`available_now = false`) i vraćanje u prodaju jednim klikom.

### Changed
- **Usklađivanje `Roboto` težina fontova sa bundle-ovanim TTF assetima (`D1`)** (`theme.dart`, `profile_screen.dart`, `seller_settings_screen.dart`): uklonjeni pozivi `GoogleFonts.roboto(fontWeight: FontWeight.w600)` koji su tražili nepostojeći `Roboto-SemiBold.ttf` na mreži i u testovima, u korist bundle-ovanih `w500` i `w700` težina.
- **Unifikacija Realtime pretplata i memoizacija mape (`D2`)** (`favorites_service.dart`, `favorite_farms_list.dart`, `map_tiles.dart`, `check_coverage.dart`, `coverage_ratchet.json`): uklonjen 30s polling iz `FavoritesService.streamFavoriteProducts` i ručno upravljanje kanalom u `FavoriteFarmsList` prelaskom na ref-counted `RealtimeChannelManager`; memoizovan `Future` u `_SerbiaContourLayer` i zaključani per-folder coverage pragovi za `lib/models` i `lib/providers`.

### Security & Hardening
- **Očvršćavanje `search_products_fts` i live RLS revizor (`C2`)** (`20261223180000_paket_c_fts_limits_and_escape.sql`, `tool/audit_rls_security.dart`): ograničen `p_limit` na `[1, 100]` i `p_offset >= 0`, escapovani `%`/`_`/`\` džokeri u `ILIKE` grani, a `audit_rls_security.dart` unapređen da prati efektivno aktivno stanje polisa i funkcija (potvrđeno 86/86 aktivnih polisa sa `(SELECT auth.uid())` i 98/98 `SECURITY DEFINER` funkcija sa `search_path`).
- **Nepromenjivost `order_count` / `review_count` / `avg_rating` na `products`** (`20261223160000_paket_a_aggregates_guard_and_order_item_variants.sql`): novi `BEFORE INSERT OR UPDATE` okidač `protect_product_aggregate_columns()` blokira direktno klijentsko (`anon`/`authenticated`) menjanje denormalizovanih brojača kroz PostgREST (gde je table-level `GRANT` prethodno nadjačavao kolonski `REVOKE`), dok `SECURITY DEFINER` okidači nastavljaju da ih ažuriraju.
- **Popravka `profiles` kolonskih `GRANT SELECT` migracija i `_assertAdmin()`**: u `20261220100000` i `20261221100000` zadržane javne pravne kolone (`legal_type`, `pib`, `legal_liability_accepted_at`), a `ClassifiedsService._assertAdmin()` prebačen sa direktnog `.from('profiles').select('is_admin')` na `rpc('is_admin')`.

### Fixed
- **Očuvanje keša slika za goste pri startu aplikacije (`C1`)** (`auth_session_provider.dart`): `ImageCacheService().clearAllCaches()` i `ChatService().cleanUp()` sada se izvršavaju samo pri stvarnoj odjavi prijavljenog korisnika, a ne pri svakom `initialSession` događaju za neprijavljene posetioce.
- **Cloudflare SSR bot keš i R2 brisanje `_400` sličica (`C3`)** (`bot-ssr-cache.ts`, `_middleware.ts`, `upload.ts`, `product_publish_helpers.dart`): `serveBotCachedHtml` više ne kešira `5xx` greške, uklanja `utm_*`/`fbclid`/`gclid` parametre iz ključa keša i pokriva preview rute proizvoda, oglasa i prodavaca; R2 `DELETE` na serveru atomski briše i `_400` thumbnail, a forma izmene proizvoda kešira već otpremljene nove slike u sesiji i čisti uklonjene stare R2 URL-ove.
- **Atomski offline multi-item checkout (`B1`)** (`order_queue_service.dart`, `order_sync_service.dart`, `checkout_multi_form.dart`, `pending_orders_banner.dart`): `PendingOrder` sada čuva kompletnu listu `items` i jedinstveni UUID `clientOrderId`, čime se višekoličinska porudžbina u offline režimu čuva i sinhronizuje kao jedna porudžbina umesto cepanja na $N$ porudžbina i dupliranja dostave/notifikacija.
- **Ispravka decimalnih podjedinica i varijanti na `/checkout/:productId` (`B2`)** (`checkout_screen.dart`, `router.dart`): otklonjeno zaokruživanje `0.25` kg na `"0.3"` (`toStringAsFixed(1)`), podrazumevana količina vezana za `minOrderKg`, omogućeno do 3 decimale, dodato razrešavanje varijanti (`variantId` / `cartKey`) i `clientOrderId` idempotentnost.
- **Doživotni `products.order_count` pri retention čišćenju (`B3`)** (`20261223170000_paket_b_retention_lifetime_order_count.sql`): `handle_order_retention()` više ne umanjuje zarađeni `order_count` („Popularno” bedž) kada obriše istekle arhivirane porudžbine, dok direktno/administrativno brisanje porudžbine i dalje skida brojač za `-1`.
- **Više varijanti istog proizvoda u jednoj porudžbini + „Ponovi porudžbinu”** (`20261223160000_paket_a_aggregates_guard_and_order_item_variants.sql`): dodate kolone `variant_id` i `variant_label` na `public.order_items`, uklonjen stari `UNIQUE(order_id, product_id)` u korist `idx_order_items_order_product_variant_uniq`, ažurirani `create_order_with_items` i `maintain_order_items_summary` (DISTINCT brojanje po proizvodu), kao i `supabase/types/database.types.ts` i integracioni/jedinični testovi.
- **Cloudflare Pages produkcijska grana (`--branch master`)**: usklađeni `package.json`, `.github/workflows/deploy-cloudflare.yml`, `.agents/rules/deployment.md` i `docs/DEPLOYMENT.md` sa produkcijskom granom `master`.
- **Dark Mode kontrast kontejnera i chat oblačića** (`lib/core/theme.dart`, `lib/widgets/chat/*`, `lib/screens/chat_screen.dart`): `primaryContainer`/`onPrimaryContainer` u tamnoj temi promenjeni sa narandžasto-na-zelenom (`#E89844` na `#005223`, kontrast ~4.0:1) na zagasitu šumsku zelenu i toplu belu (`#F1F5F2` na `#174E2E`, WCAG AAA ~9.8:1), a `secondaryContainer`/`onSecondaryContainer` na `#1E3A28`/`#E2F3E6` (>8.5:1). Pročitane poruke (`✓✓`) dobile jasno izdvojenu toplo-zlatnu boju (`#FFE082`), polja unosa tamnu `inputDecorationTheme` paletu, a kontekstne kartice u razgovoru tamne okvire i formatiranje cena sa separatorom hiljada (`17.000 RSD/kg`). Dodati regresioni testovi kontrasta i čitljivosti (`test/chat_dark_theme_readability_test.dart`).

## [Nepotpisano] - 2026-12-19 — Denormalizacija product agregata (performanse, krug 3)

### Changed
- **`order_count` / `review_count` / `avg_rating` sada kolone na `products`** (`20261219120000_denormalize_product_aggregates.sql`): brojači socijalnog dokaza održavani su triggerima direktno na tabeli proizvoda pod **jednom kanonskom listom brojanih statusa** (`accepted, shipped, delivered, archived, arhivirano` — nova helper funkcija `is_order_counted_status()`). `products_with_ratings` view, `get_home_products`, `search_products_fts`, `get_product_stats` i legacy `get_product_order_count` čitaju kolone bez JOIN-ova na dve summary side-tabele — „Popularno" bedž je konačno identičan na home feedu i kategorijama. Summary tabele `product_order_summary` i `product_review_summary` su uklonjene (jedan izvor istine, manje RLS površine, duplo manje upisa po promeni porudžbine/recenzije). Dodat indeks `products (order_count DESC, created_at DESC)` kojim `ORDER BY order_count` kroz view sada može da se servira indeksom umesto in-memory sortom.
- **`ReviewsService`/`reviews_repository`**: `getAverageRatingForProduct` čita denormalizovane kolone sa `products` umesto summary tabele (fallback na `get_product_stats` RPC zadržan).

### Security & Hardening
- **Column-level REVOKE** na `products(order_count, review_count, avg_rating)` za `anon`/`authenticated` — klijenti ne mogu da inflate-uju brojače kroz PostgREST INSERT/UPDATE (paritet sa starom REVOKE+RLS zaštitom summary tabela); kolone se popunjavaju isključivo triggerima (SECURITY DEFINER).

## [Nepotpisano] - 2026-12-08 — Bezbednosna revizija baze (profiles.role, products INSERT)

### Security & Hardening
- **`profiles.role` input normalizacija** (`20261208100000_profile_role_input_normalization.sql`): `handle_new_user()` sada normalizuje `role` iz signup/OAuth metapodataka — nevalidna vrednost (npr. `role:'admin'` poslata direktno na GoTrue API) više ne obara CHECK constraint i celu registraciju, nego se mapira na `'buyer'`. `protect_profile_sensitive_columns()` dobija defense-in-depth normalizaciju na INSERT i UPDATE putanji. Legitimna UI promena moda `buyer <-> seller` ostaje dozvoljena; admin status i dalje čuva zaštićena kolona `is_admin`.
- **`products` INSERT zahteva seller status** (`20261208110000_products_insert_requires_seller.sql`): polisa "Authenticated users can create products" sada zahteva `profiles.role = 'seller'`, čime direktan PostgREST INSERT više ne može da zaobiđe becoming-seller tok (ranije enforced isključivo klijentskim router guard-om). UI tok ostaje identičan.

### Changed
- **`ProductCacheService` higijena disk keša**: novo `removeExpiredDiskEntries()` (i jednom-po-sesiji `ensureSessionDiskCleanup()` hook na read putanji) uklanja istekle i korumpirane `mleko_cache_*` zapise — dotad su zapisi pretrage koje niko više ne pročita ostajali u `SharedPreferences` zauvek. `searchKey` je sada case-insensitive sa kolapsom razmaka (`Med i sir` ≡ `med_i_sir`), čime se deli isti keš unos.
- **Flush korpe pri background**: `AppLifecycleListener(onHide:)` u bootstrapu forsira `CartProvider.flush()` — 100 ms debounce prozor više ne gubi poslednju mutaciju korpe pri brzom gašenju aplikacija/tab-a.
- **Upload rate limiting** (`functions/api/upload.ts`): per-user sliding window (20 POST / 5 min, in-isolate best-effort — globalne kvote zahtevaju KV binding) sa 429 odgovorom; DELETE ostaje nelimitiran.
- **Centralizovana email validacija**: novi `lib/utils/email_validator.dart` koriste `AuthService.registerWithEmail` i `RegisterForm` (uklonjen privatni duplikat regexa u formi).

### Fixed
- **Tihi `catch (_) {}` blokovi** (8 fajlova, 17 lokacija): svi sada loguju preko `LoggerService`. Najznačajnije: `add_edit_product_screen` (pravno prihvaranje odgovornosti nakon prvog objavljivanja), `secure_local_storage` (neuspeh čuvanja sesije = tihi gubitak sesije pri restartu), `cart_provider` (korumpiran korpa-JSON se tiho briše), `auth_session_provider` (guest cleanup), `analytics_service` (5×), `realtime_channel_manager`/`unread_notifications_provider`/`favorite_farms_list` (removeChannel).
- **`CartProvider` dispose-sigurnost**: svih 11 golih `notifyListeners()` poziva posle `await`-ova zamenjeno sa `_safeNotifyListeners()` — eliminisan rizik „used after dispose" pri brzom dispose-u tokom async operacija.
- **`auth-confirm.ts`**: uklonjen mrtav `GET` export koji je pozivao `handleAuthConfirm` bez `env`-a (u Workers runtime-u bi uvek vraćao „konfiguracija nije dostupna").
- **`AppState.dispose`**: uklonjen dupli `ChatService().cleanUp()` poziv (`AuthSessionProvider.dispose` već vrši cleanup sa logovanjem).

## [1.1.7+17] - 2026-11-15

### Added
- **Varijante i podjedinice proizvoda**: podrška za višestruke varijante pakovanja/ukusa/vrsta sa cenama po varijanti (`g`/`ml` odvojeno od `kg`/`L`) i ujednačeno formatiranje zaliha.
- **Registracija i mapa**: istaknuti `Registruj se` pozivi kroz aplikaciju sa tabovima `Registruj se | Prijava` na `/login`, deljenje URL-ova proizvoda i profila prodavaca, `5x4` desktop mreža kategorija i zvanična GeoJSON kontura Republike Srbije (uključujući KiM) preko OSM mape.
- **R2 custom CDN domen (`cdn.domacimarket.rs`)**: primarni javni domen za R2 slike u `functions/api/upload.ts` i `StorageService.r2PublicBaseUrl` prebačen sa testnog `r2.dev` na `https://cdn.domacimarket.rs` (sa podrškom za `R2_PUBLIC_BASE_URL` env override), uz očuvanu podršku za postojeće `r2.dev` URL-ove u CSP-u (`web/_headers`) i `StorageService.isR2PublicUrl`.

### Changed
- **Upload otpornost**: R2 upload timeout u `StorageService` podignut sa `15s` na `60s` (`StorageService.r2UploadTimeout`) radi pouzdanijeg rada na sporijim mobilnim vezama.
- **Kontrola brisanja medija**: `StorageService.deleteFileByBucket` i `deleteFileByPublicUrl` sada vraćaju `Future<bool>`, proveravaju HTTP status kod R2 `DELETE` poziva i loguju greške preko `LoggerService.warning` umesto tihog gutanja izuzetaka.
- **Sinhronizacija statusa i CI-a**: `tool/generate_status.dart` automatski sinhronizuje Coverage badge u `README.md`, a prag `--min-coverage` u `ci.yml` podignut je sa `32.0` na `41.5` u skladu sa ratchet baseline-om (`42.41%`).

### Security & Hardening
- Zaključavanje `functions/api/upload.ts` (CORS allowlist, magic bytes, granica veličine i vlasništvo putanje), `router` `returnTo` zaštita, DB RLS/indeksi i SSR/SEO obogaćivanje za prodavce i proizvode.

## [Nepotpisano] - 2026-10-30 — Uklanjanje Vercel legacy stacka (hosting konsolidacija)

### Removed
- **`api/` direktorijum (Vercel serverless funkcije)** — 6 fajlova koji su
  duplikat novije Cloudflare Pages varijante u `functions/api/` (koja je
  nadskup: sadrži i `static-seo-pages.ts` i `upload.ts`) i već su **divergirali**
  (npr. `sitemap.ts`). Vercel deploy je ionako bio onemogućen
  (`"deploymentEnabled": false`), pa je ovo bio mrtav kod sa rizikom drift-a.
- **`vercel.json`** — sva bezbednosna zaglavlja (CSP, HSTS, X-Frame-Options...)
  već žive u `web/_headers` za Cloudflare Pages, koja je **nadskup** (uključuje
  i R2 storage domen u CSP-u kojeg vercel.json nije imao). Cache pravila su
  identična.
- **`.vercelignore`** — bez funkcije bez Vercel deploja.

### Changed
- **Jezička strategija (l10n odluka — samo srpski `sr-RS`)**: formalizovana odluka da platforma koristi isključivo srpski jezik (`sr-RS`, latinica direktno u kodu bez `.arb` i `AppLocalizations` sloja). Pojednostavljen `functions/api/_shared/locales.ts`, uklonjen prazan `lib/l10n/` direktorijum, dokumentovano pravilo u `CONTRIBUTING.md` i arhiviran nacrt višejezične SEO strategije u `docs/archive/SEO_GLOBALNI_PREDLOZI.md`.
- **Refaktor velikih ekrana (#6)**: razbijeno 6 najvećih ekrana (`about_screen`, `seller_guide_screen`, `classifieds_feed_screen`, `classified_ad_detail_screen`, `home_screen`, `search_screen`) u 10 modularnih vidžeta i ispražnjena `ignoreFiles` lista u `tool/check_file_size.dart`.
- **`tsconfig.json`**: `include` sada pokriva samo `functions/**/*.ts`.
- **CI (`ci.yml`)**: korak preimenovan u „TypeScript type-check (Cloudflare
  Pages functions)" (bilo „Vercel edge functions").
- **`web-preview.yml`**: uklonjen `push` trigger na master — Firebase Hosting
  deploy se sada dešava **samo za PR-ove** (channel `pr-<broj>`). Time je
  uklonjen neočekivani treći „produkcioni" deploy na Firebase `live` kanal
  koji je bio van smoke testa i rollback procedure iz `docs/DEPLOYMENT.md`.
  Produkciona verzija ide isključivo kroz `deploy-cloudflare.yml`.
- **`.gitignore`**: uklonjena dupla `.vercel` stavka.
- **Dokumentacija**: `docs/SECURITY.md` (zaglavlja sada u `web/_headers`),
  `docs/STAGING_ENVIRONMENT.md` (označeno zastarelim — staging treba graditi
  na Cloudflare stacku), `docs/DEPLOYMENT.md` (dopuna o PR-only preview deployu).

### Fixed
- **Ćirilični karakteri u poštanskim brojevima (pre-existing CI break):** 9 unosa u
  `lib/constants/serbian_postal_codes_data_*.dart` je sadržalo ćirilično slovo
  č (U+0447) umesto latiničnog č (U+010D) (npr. `Lipnički Šor`, `Čačak`,
  `Dubočane`, `Novi Bračin`) —
  komit `fd4ab97` je time lomio CI korak „Enforce cyrillic-free code”
  (`tool/check_cyrillic_strings.dart`). Zamenjeno svih 9 pojavljivanja;
  `test/serbian_postal_codes_test.dart` (9 testova) prolazi.

### Added
- **Identifikacija proizvođača hrane (BPG / PIB), pravna odgovornost i bedž poverenja**:
  - Migracija `20261030170000_seller_bpg_pib_and_liability.sql`: kolone `legal_type` (`rpg` / `company`), `bpg` (12 cifara), `pib` (9 cifara + ISO 7064 MOD 11-10 kontrolna cifra preko `public.is_valid_serbian_pib`), `legal_liability_accepted_at` i zaštita punog BPG broja u `public_profiles` (`bpg_masked`).
  - Validator `SellerRegistrationValidator` + 9 jediničnih testova u `test/seller_registration_validator_test.dart`.
  - UI izbor RPG (BPG) / Pravno lice (PIB) i obavezna potvrda sanitarne i poreske odgovornosti na `BecomingSellerScreen`, `SellerSettingsScreen` (`SellerLegalRegistrationSection`) i `AddEditProductScreen`.
  - Javni bedž „Verifikovano gazdinstvo (BPG)" / „Registrovani proizvođač (PIB)" na profilu prodavca i stranici proizvoda + dopunjen Član 4 u `web/uslovi-koriscenja.html` (status informatičkog posrednika po čl. 16–20. Zakona o elektronskoj trgovini).
- **Testovi kritičnih putanja (repositories + cart widgeti, 36 novih testova):**
  - `test/repositories/orders_repository_test.dart` (18): `SupabaseOrdersRepository`
    kroz MockHttpHandlerClient obrazac — `getOrderById`/`getOrderItems`/
    `getOrderStatusAuditLogs`/stats mapiranje; **sve validacije**
    `createOrderWithItems` (prazne stavke, nepostojeći proizvod, seller
    mismatch, količina van `order_step`) + happy put sa proverom
    `create_order_with_items` RPC parametara; arhiviranje (PATCH filteri po
    buyer/seller, `archive_order` RPC) i `confirmOrderReceivedByBuyer`
    (uspeh/odbitak).
  - `test/repositories/products_repository_test.dart` (13):
    `getProduct` happy put iz view-a, **fallback na `products` tabelu kad view
    pukne (500)**, null kada ne postoji; `getProductsByIds`/`getProductsByCategories`
    (prazni ulazi bez ijednog HTTP poziva, `hasMore` semantika); `createProduct`/
    `updateProduct`/`deleteProduct` (INSERT/PATCH/DELETE + `toDbMap` bez `id`/`created_at`).
  - `test/cart_widgets_test.dart` (5): `CartGuestBanner` (prikaz + onDismiss),
    `CartItemTile` (naziv/količina/izračunata cena + onRemove) i
    `CartSellerGroupCard` (render grupe, navigacija „Naruči" na
    `/checkout-seller/:id`, uklanjanje stavke uz `onRefresh` i animaciju).
- **Schema snapshot drift guard**: `tool/squash_migrations.dart --check` —
  regeneriše očekivani sadržaj `supabase/schema.sql` u memoriji (bez pisanja
  na disk) i poredi ga sa commitovanom verzijom (ignoriše `-- Generated at`
  oznaku i CRLF razlike). Novi CI korak „Verify schema.sql snapshot sync" u
  `ci.yml` garantuje da snapshot ne može tiho da zastari ili bude ručno
  izmenjen bez uočavanja. Prilikom refaktora alata očišćena su sva 10 info
  nalaza analyzer-a (`prefer_final_locals`, `cascade_invocations`) — fajl je
  sada čist pod `--fatal-infos` pravilima.

## [Nepotpisano] - 2026-10-24 — Testiranje i CI/CD (tačka 7 hardening audita)

### Added
- **Unit testovi za `ErrorHandlerService`** (`test/error_handler_service_test.dart`, 13 testova): notifikacija listenera, retry semantika (`shouldRetry` override, non-retryable greške, centralno `handleError` po iscrpljenju pokušaja) i `Result` tip semantika.
- **Golden testovi za `ProductCard`** (`test/golden/product_card_golden_test.dart`, 4 goldena): svetla/tamna tema, statusni bedževi (RASPRODATO/NOVO/PROVERENO/25+ PRODAJA) i omiljeni (puno srce). Deterministički — bez mrežnih poziva (`RusticImagePlaceholder`).
- **Deljeni golden helper** (`test/golden/golden_test_helpers.dart`): `TolerantGoldenFileComparator` izdvojen iz `theme_toggle_switch_golden_test.dart` radi reuse-a u budućim golden testovima.
- **Unit testovi za Repository delegaciju u `OrdersService`** (`test/orders_service_repository_delegation_test.dart`, 11 testova): mock `OrdersRepository` snima sve pozive; pokriveno svih 23 delegirajućih metoda + `forTesting`/factory semantika.
- **Deno unit testovi za `send-push` Edge funkciju** (`supabase/functions/send-push/push_helpers.test.ts`, 15 testova): `shortId`, `redactText`, `getLockscreenBody` (normalizacija razmake, sečenje na granici reči), `resolveLogLevel`, `isLogLevelEnabled`.
- CI korak `deno test` za Edge function helper testove u `db-integration-checks` job-u.

### Changed
- **Stroži analyzer gate u CI**: `flutter analyze --no-fatal-infos` → `flutter analyze --fatal-infos` — svaki budući info nalaz je sada fatalan. Uz to je povučen `cascade_invocations` lint (sistematski narušavan na 40+ fajlova, 73 info nalaza; forsiranje kaskada uvodilo rizik regresija bez koristi).
- **Refaktor `send-push/index.ts`**: čisti helperi (log-level logika, PII redakcija, lockscreen body) izdvojeni u `push_helpers.ts` bez promene ponašanja — omogućava unit-testiranje bez pokretanja servera.
- Coverage ratchet podignut: ukupno **35.42% → 36.04%**, `lib/services/orders` **55.27% → 58.76%**.

### Changed (dopuna 2026-10-24 — cascade cleanup)
- **`cascade_invocations` lint vraćen i SVIH 75 nalaza očišćeno** u kaskade (45 u `lib/`, 30 u `test/`+`integration_test/`): painter grupe u `rustic_illustration.dart`/`rustic_image_placeholder.dart`/`google_icon.dart`, `clear/addAll` parovi u `CartProvider`, `toList()..sort()` obrasci, provider filter kaskade, `AppState` test setup-i i `FakeProductsService` mock setup-i. Ponašanje nepromenjeno — 133 testa izmenjenih fajlova + integration E2E prolaze; pokrivenost stabilna na 36.04%.

### Added (dopuna 2026-10-24 — tačka 10: Dokumentacija)
- **`supabase/functions/send-push/README.md`** — API ugovor Edge funkcije: autorizacioni model (service_role/authenticated-samo-sebi), oba oblika zahteva (direktni + trigger `body.record`), tabela svih response kodova, auto-personalizacija naslova, ponašanje po platformi (Android kanali, iOS APNs), env secrets i primer curl poziva.
- **`docs/INCIDENT_RUNBOOK.md`** — operativni runbook: 5 scenarija (push ne stiže → dijagnoza po `push_health_summary`/`push_delivery_logs`; pg_net stalled; Edge redeploy + smoke test; reset FCM tokena sa verifikacijom kroz `send_push_notification` RPC; chat/Realtime; RLS revizija sa `pg_policies` upitima i repo alatima) + redosled eskalacije i preventivne provere.
- README.md tabela dokumentacije + `PUSH_SETUP.md` povezani sa novim dokumentima.

### Added (dopuna 2026-10-24 — tačka 9: DevOps & Deploy)
- **`docs/DEPLOYMENT.md`** — deploy & rollback vodič: Cloudflare Pages pipeline, `/health.json` smoke test sa 5 pokušaja u CI, rollback procedura (re-deploy prethodnog commita), pre-commit githook, preview deploy (Firebase PR kanali).
- **Statički `/health.json`** — generiše se u `tool/prepare_cloudflare_deploy.dart` sa `status`, `version`, `commit` i `built_at`; servira se kao statički fajl bez pokretanja app koda. Pravilo u `web/_headers` (`application/json`, `s-maxage=60`).
- **Post-deploy smoke test** u `.github/workflows/deploy-cloudflare.yml` — 5 pokušaja × 20s provere da je `domacimarket.rs/health.json` dostupan i `status == "ok"`; inače workflow pada i signalizuje rollback.
- **Pre-commit githook** (`.githooks/pre-commit` + `scripts/setup_githooks.dart`) — pokreće `check_no_committed_secrets.dart` i `dart analyze --fatal-infos` pre svakog commita.

### Stats
- Test fajlovi: 127 → **134**; test slučajevi: **815 prolazi** (0 padova).

## [1.1.6+16] - 2026-10-09

### Added
- Cloudflare `<!--email_off-->` direktive oko svih `mailto:` linkova radi sprečavanja greške 404 na `/cdn-cgi/l/email-protection`.
- Vercel fallback preusmeravanje sa `/cdn-cgi/l/email-protection(.*)` na početnu stranu.
- Automatska invalidacija keša pretrage (`ProductCacheService.invalidateSearchCache()`) pri promenama proizvoda i realtime događajima.
- Skraćeni TTL za keširanje rezultata pretrage (5 minuta).
- Logovanje upozorenja (`LoggerService.warning`) u `QuantityEngine.resolveStep` ukoliko nedostaje eksplicitni `order_step`.
- Jasan offline status i obaveštenje za porudžbine u `CheckoutMultiForm`.

### Changed
- Uklonjen kompletan mrtvi `l10n` sistem (`lib/l10n/`, `l10n.yaml`, `generate: true` u `pubspec.yaml`), pošto je aplikacija 100% na srpskoj latinici sa punom podrškom za dijakritike (č, ć, ž, š, đ).
- Potvrđeno korišćenje standardnog logičkog operatora `||` u `OrderStatusFlowRules.isAllowedTransition`.
- Ažurirana dokumentacijska tabela u `README.md` sa vezama ka `SUPABASE_DATABASE.md` i `CHANGELOG.md`.

## [1.1.5] - 2026-10-08

### Added
- Nova verzija logotipa `domaci_market_logo_v2.png` sa transparentnom pozadinom.
- Podešavanja boje dugmadi u tamnoj temi (`#ffe082`).
- Nova struktura hijerarhije kategorija i integrisana podrška za male oglase.
