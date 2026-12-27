import {
  assertEquals,
  assertStringIncludes,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import { handleProductPreview } from "../functions/api/product-preview.ts";
import { handleClassifiedPreview } from "../functions/api/classified-preview.ts";

Deno.test("product-preview returns 400 when id is missing", async () => {
  const req = new Request("https://www.domacimarket.rs/api/product-preview", {
    headers: { "user-agent": "Googlebot/2.1" },
  });
  const res = await handleProductPreview(req, {});
  assertEquals(res.status, 400);
});

Deno.test("product-preview redirects human browser traffic to clean canonical URL", async () => {
  const req = new Request(
    "https://www.domacimarket.rs/api/product-preview?id=prod-123&utm_source=viber",
    {
      headers: {
        "user-agent":
          "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/126.0.0.0",
      },
    },
  );
  const res = await handleProductPreview(req, {});
  assertEquals(res.status, 302);
  assertEquals(
    res.headers.get("location"),
    "https://www.domacimarket.rs/product/prod-123?utm_source=viber",
  );
});

Deno.test("product-preview bot fallback uses /og-banner.jpg (not Icon-512.png)", async () => {
  const req = new Request(
    "https://www.domacimarket.rs/api/product-preview?id=prod-123",
    { headers: { "user-agent": "WhatsApp/2.24" } },
  );
  const res = await handleProductPreview(req, {});
  assertEquals(res.status, 200);
  const html = await res.text();
  assertStringIncludes(html, "https://www.domacimarket.rs/og-banner.jpg");
  assertEquals(html.includes("Icon-512.png"), false);
});

Deno.test("classified-preview bot fallback uses /og-banner.jpg and canonical path", async () => {
  const req = new Request(
    "https://www.domacimarket.rs/api/classified-preview?id=ad-456",
    { headers: { "user-agent": "facebookexternalhit/1.1" } },
  );
  const res = await handleClassifiedPreview(req, {});
  assertEquals(res.status, 200);
  const html = await res.text();
  assertStringIncludes(html, "https://www.domacimarket.rs/og-banner.jpg");
  assertStringIncludes(html, "https://www.domacimarket.rs/classifieds/ad/ad-456");
  assertEquals(html.includes("Icon-512.png"), false);
});

Deno.test("classified-preview redirects non-bot traffic to clean canonical ad URL", async () => {
  const req = new Request(
    "https://www.domacimarket.rs/api/classified-preview?id=ad-456",
    {
      headers: {
        "user-agent":
          "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) Safari/604.1",
      },
    },
  );
  const res = await handleClassifiedPreview(req, {});
  assertEquals(res.status, 302);
  assertEquals(
    res.headers.get("location"),
    "https://www.domacimarket.rs/classifieds/ad/ad-456",
  );
});
