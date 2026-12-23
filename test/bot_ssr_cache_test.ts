import { assert, assertEquals, assertStringIncludes } from "jsr:@std/assert";
import {
  getBotCacheKey,
  serveBotCachedHtml,
  BOT_SSR_CACHE_TTL_SECONDS,
} from "../functions/api/_shared/bot-ssr-cache.ts";

const ORIGIN = "https://www.domacimarket.rs";

// ---------------------------------------------------------------------------
// Mock CacheStorage (Cloudflare `caches.default` nije dostupan u Denu).
// ---------------------------------------------------------------------------
function makeMockCache(): Map<string, Response> {
  return new Map<string, Response>();
}

const mockCache = makeMockCache();

const mockCacheStorage = {
  match: async (key: string) =>
    mockCache.get(String(key)) ?? null,
  put: async (key: string, response: Response) => {
    mockCache.set(String(key), response.clone());
  },
} as unknown as Cache;

const mockCtx = {
  waitUntilCalls: 0 as number,
  waitUntil: () => {
    mockCtx.waitUntilCalls += 1;
  },
};

function resetMocks(): void {
  mockCache.clear();
  mockCtx.waitUntilCalls = 0;
}

try {
  Deno.test("BOT_SSR_CACHE_TTL_SECONDS je 300", () => {
    assertEquals(BOT_SSR_CACHE_TTL_SECONDS, 300);
  });

  Deno.test("getBotCacheKey dodaje __botssr=1 i sačuva search parametre", () => {
    const url = new URL(`${ORIGIN}/classifieds?category=mleko`);
    const key = getBotCacheKey(url);
    assertEquals(new URL(key).searchParams.get("__botssr"), "1");
    assertEquals(new URL(key).searchParams.get("category"), "mleko");
    assertEquals(new URL(key).pathname, "/classifieds");
    assertEquals(new URL(key).origin, ORIGIN);
  });

  Deno.test("getBotCacheKey je determinističan za isti URL", () => {
    const a = getBotCacheKey(new URL(`${ORIGIN}/search?q=med`));
    const b = getBotCacheKey(new URL(`${ORIGIN}/search?q=med`));
    assertEquals(a, b);
  });

  Deno.test("getBotCacheKey razlikuje različite kategorije", () => {
    const a = getBotCacheKey(
      new URL(`${ORIGIN}/classifieds?category=mleko`),
    );
    const b = getBotCacheKey(
      new URL(`${ORIGIN}/classifieds?category=meso`),
    );
    assertNotEquals(a, b);
  });

  Deno.test("serveBotCachedHtml vraća generirani odgovor pri prvom zahtevu", async () => {
    resetMocks();
    const response = await serveBotCachedHtml(
      mockCtx,
      getBotCacheKey(new URL(`${ORIGIN}/classifieds`)),
      () =>
        Promise.resolve(
          new Response("<html>foo</html>", {
            status: 200,
            headers: { "content-type": "text/html" },
          }),
        ),
      mockCacheStorage,
    );

    assertStringIncludes(await response.text(), "foo");
    assertEquals(mockCtx.waitUntilCalls, 1);
  });

  Deno.test("serveBotCachedHtml vraća keširani odgovor pri ponovnom zahtevku", async () => {
    // Prethodni test je već popunio keš za /classifieds bez parametara.
    const response = await serveBotCachedHtml(
      mockCtx,
      getBotCacheKey(new URL(`${ORIGIN}/classifieds`)),
      () =>
        Promise.resolve(
          new Response("<html>fresh</html>", {
            status: 200,
            headers: { "content-type": "text/html" },
          }),
        ),
      mockCacheStorage,
    );

    assertStringIncludes(await response.text(), "foo");
    assertEquals(mockCtx.waitUntilCalls, 1); // ni novi waitUntil se nije pozvao
  });

  Deno.test("serveBotCachedHtml postavi TTL header na keširanoj kopiji", async () => {
    resetMocks();
    await serveBotCachedHtml(
      mockCtx,
      getBotCacheKey(new URL(`${ORIGIN}/search?q=med`)),
      () =>
        Promise.resolve(
          new Response("<html>bar</html>", {
            status: 200,
            headers: { "content-type": "text/html" },
          }),
        ),
      mockCacheStorage,
    );

    const cached = mockCache.get(
      getBotCacheKey(new URL(`${ORIGIN}/search?q=med`)),
    );
    assert(cached !== undefined);
    assertEquals(cached?.headers.get("cache-control"), `public, max-age=${BOT_SSR_CACHE_TTL_SECONDS}`);
  });

  Deno.test("serveBotCachedHtml ne generira ponovo kada keš postoji", async () => {
    resetMocks();
    let generated = false;
    // Prvi poziv popunjava keš
    await serveBotCachedHtml(
      mockCtx,
      getBotCacheKey(new URL(`${ORIGIN}/classifieds`)),
      () => {
        generated = true;
        return Promise.resolve(
          new Response("<html>seed</html>", {
            status: 200,
            headers: { "content-type": "text/html" },
          }),
        );
      },
      mockCacheStorage,
    );
    generated = false;
    // Drugi poziv mora dohvatiti iz keša, bez poziva generátora
    const response = await serveBotCachedHtml(
      mockCtx,
      getBotCacheKey(new URL(`${ORIGIN}/classifieds`)),
      () => {
        generated = true;
        return Promise.resolve(
          new Response("<html>should-not-run</html>", {
            status: 200,
            headers: { "content-type": "text/html" },
          }),
        );
      },
      mockCacheStorage,
    );

    assertEquals(generated, false);
    assertStringIncludes(await response.text(), "seed");
  });

  Deno.test("getBotCacheKey ignoriše utm_* i fbclid/gclid tracking parametre", () => {
    const clean = getBotCacheKey(
      new URL(`${ORIGIN}/classifieds?category=mleko`),
    );
    const withTracking = getBotCacheKey(
      new URL(
        `${ORIGIN}/classifieds?utm_source=viber&category=mleko&fbclid=abc123&gclid=xyz`,
      ),
    );
    assertEquals(clean, withTracking);
  });

  Deno.test("serveBotCachedHtml NE kešira 5xx greške servera", async () => {
    resetMocks();
    const res500 = await serveBotCachedHtml(
      mockCtx,
      getBotCacheKey(new URL(`${ORIGIN}/sellers-map`)),
      () =>
        Promise.resolve(
          new Response("Internal Error", { status: 500 }),
        ),
      mockCacheStorage,
    );
    assertEquals(res500.status, 500);
    assertEquals(mockCtx.waitUntilCalls, 0);
    assertEquals(
      mockCache.has(getBotCacheKey(new URL(`${ORIGIN}/sellers-map`))),
      false,
    );
  });
} finally {
  mockCache.clear();
}

function assertNotEquals(a: string, b: string): void {
  if (a === b) {
    throw new Error(`Expected values to differ: ${a}`);
  }
}
