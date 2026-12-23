// Keš SSR odgovora za botove (Googlebot, Viber, WhatsApp, Facebook itd.)
// u Cloudflare Cache API (caches.default).
//
// Kešira se IZLUČIVNO bot tok (isBot == true). Ključ sadrži __botssr=1
// markirajući da ovaj sadržaj nikad ne sme biti serviran ljudskom SPA toku.
// TTL je 300 sekundi po Cache-Control headeru na keširanom odgovoru.
//
// Primer ključa:
//   https://www.domacimarket.rs/classifieds?category=mleko&__botssr=1

export const BOT_SSR_CACHE_TTL_SECONDS = 300;
export const BOT_SSR_CACHE_TTL_STATIC_SECONDS = 3600; // 1h za statične javne strane

const TRACKING_QUERY_PARAMS = new Set([
  "fbclid",
  "gclid",
  "dclid",
  "msclkid",
  "twclid",
  "igshid",
  "mc_cid",
  "mc_eid",
  "_ga",
  "_gl",
  "ref",
]);

function isTrackingParam(key: string): boolean {
  const lower = key.toLowerCase();
  return lower.startsWith("utm_") || TRACKING_QUERY_PARAMS.has(lower);
}

export function getBotCacheKey(url: URL): string {
  const keyUrl = new URL(url.origin + url.pathname);
  const keptEntries: Array<[string, string]> = [];
  for (const [k, v] of url.searchParams.entries()) {
    if (k === "__botssr" || isTrackingParam(k)) continue;
    keptEntries.push([k, v]);
  }
  keptEntries.sort(([a], [b]) => a.localeCompare(b));
  for (const [k, v] of keptEntries) {
    keyUrl.searchParams.append(k, v);
  }
  keyUrl.searchParams.set("__botssr", "1");
  return keyUrl.toString();
}

function getCacheStorage(): Cache | undefined {
  return (globalThis as { caches?: { default?: Cache } }).caches?.default;
}

/**
 * Vrati keširani SSR HTML ako postoji, inace generira putem `generate`,
 * sačuva u caches.default sa TTL-om 300s i vrati generirani odgovor.
 *
 * `generate` mora vratiti Response sa adekvatnim headerima (content-type,
 * cache-control itd.). Keširana kopija dobija `cache-control: public,
 * max-age=300` tako da Cloudflare Cache API istogne keš posle 300s.
 */
/**
 * Vrati keširani SSR HTML ako postoji, inace generira putem `generate`,
 * sačuva u caches.default sa TTL-om 300s i vrati generirani odgovor.
 *
 * `generate` mora vratiti Response sa adekvatnim headerima (content-type,
 * cache-control itd.). Keširana kopija dobija `cache-control: public,
 * max-age=300` tako da Cloudflare Cache API istogne keš posle 300s.
 *
 * `cacheStorage` je opcionalan za testiranje; ako se prosledi, koristi se
 * umesto globalnog `caches.default`.
 */
export async function serveBotCachedHtml(
  ctx: { waitUntil: (p: Promise<unknown>) => void },
  cacheKey: string,
  generate: () => Response | Promise<Response>,
  cacheStorage?: Cache | null,
  ttlSeconds: number = BOT_SSR_CACHE_TTL_SECONDS,
): Promise<Response> {
  const storage = cacheStorage ?? getCacheStorage();
  if (storage) {
    const cached = await storage.match(cacheKey);
    if (cached) {
      return cached.clone();
    }
  }

  const response = await generate();
  const isCacheableStatus =
    response.status === 200 || response.status === 404;
  const targetStorage = cacheStorage ?? getCacheStorage();
  if (targetStorage && isCacheableStatus) {
    const clone = response.clone();
    const headers = new Headers(clone.headers);
    headers.set("cache-control", `public, max-age=${ttlSeconds}`);
    const cacheResponse = new Response(clone.body, {
      status: clone.status,
      statusText: clone.statusText,
      headers,
    });
    ctx.waitUntil(targetStorage.put(cacheKey, cacheResponse));
  }
  return response;
}
