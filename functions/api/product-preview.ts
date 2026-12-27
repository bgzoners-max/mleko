import {
  buildHtml,
  isBot,
  normalizeBaseUrl,
  normalizeImageUrl,
  resolvePublicBaseUrl,
  type HtmlSection,
} from "./_shared/preview-utils.js";
import { createAnonSupabaseClient } from "./_shared/directory-ssr.js";

type ProductRow = {
  id: string;
  seller_id?: string | null;
  name: string;
  description: string | null;
  location: string | null;
  price_per_kg: number | null;
  unit_type: string | null;
  image_urls: string[] | null;
  available_now: boolean | null;
  category?: string | null;
};

const FALLBACK_TITLE = "Domaće, baš kako treba! | domaćimarket.rs";
const FALLBACK_DESCRIPTION =
  "Domaće, baš kako treba! Povežite se sa proverenim proizvođačima i otkrijte lokalnu ponudu na domaćimarket.rs.";

function formatPrice(
  pricePerKg: number | null,
  unitType: string | null,
): string | null {
  if (pricePerKg == null) return null;
  const rounded = Math.round(pricePerKg);
  switch (unitType) {
    case "L":
    case "l":
      return `${rounded} RSD/L`;
    case "kom":
      return `${rounded} RSD/kom`;
    case "kg":
      return `${rounded} RSD/kg`;
    case "veza":
      return `${rounded} RSD/veza`;
    case "pak":
      return `${rounded} RSD/pak`;
    default:
      return `${rounded} RSD`;
  }
}

function buildDescription(product: ProductRow | null): string {
  if (product == null) return FALLBACK_DESCRIPTION;

  const location = product.location?.trim() || "";
  const description = product.description?.trim() || "";
  const priceInfo = formatPrice(product.price_per_kg, product.unit_type);

  const parts = [
    priceInfo,
    location ? `Lokacija: ${location}` : null,
    description.length > 10
      ? description
      : "Pogledajte detalje proizvoda i lokalnu ponudu na Domaćem marketu.",
  ].filter((part): part is string => Boolean(part));

  const text = parts.join(". ").replace(/\s+/g, " ").trim();
  if (text.length <= 220) return text;
  return `${text.slice(0, 217).trimEnd()}...`;
}

export async function handleProductPreview(
  request: Request,
  env?: any,
): Promise<Response> {
  try {
    const requestUrl = new URL(request.url);
    const productId = requestUrl.searchParams.get("id")?.trim();
    const origin = normalizeBaseUrl(requestUrl.origin);
    const publicBaseUrl = resolvePublicBaseUrl(origin);

    if (!productId) {
      return new Response("Missing product id.", { status: 400 });
    }

    const encodedProductId = encodeURIComponent(productId);
    const canonicalUrl = `${publicBaseUrl}/product/${encodedProductId}`;
    const previewUrl = canonicalUrl;

    const userAgent = request.headers.get("user-agent");
    if (!isBot(userAgent)) {
      const redirectTarget = new URL(canonicalUrl);
      for (const [k, v] of requestUrl.searchParams.entries()) {
        if (k !== "id" && k !== "v") {
          redirectTarget.searchParams.set(k, v);
        }
      }
      return new Response(null, {
        status: 302,
        headers: {
          Location: redirectTarget.toString(),
          "Cache-Control": "public, max-age=0, s-maxage=60",
          Vary: "User-Agent",
        },
      });
    }

    const fallbackImageUrl = `${publicBaseUrl}/og-banner.jpg`;

    const supabase = createAnonSupabaseClient(env);

    if (!supabase) {
      const html = buildHtml({
        title: FALLBACK_TITLE,
        description: FALLBACK_DESCRIPTION,
        previewUrl,
        canonicalUrl,
        imageUrl: fallbackImageUrl,
        ogType: "product",
        redirectNote: "Preusmeravanje na proizvod...",
        linkLabel: "klikni ovde",
      });

      return new Response(html, {
        status: 200,
        headers: {
          "content-type": "text/html; charset=utf-8",
          "cache-control":
            "public, max-age=0, s-maxage=60, stale-while-revalidate=3600",
          vary: "User-Agent",
        },
      });
    }

    const { data, error } = await supabase
      .from("products")
      .select(
        "id, seller_id, name, description, location, price_per_kg, unit_type, image_urls, available_now, category",
      )
      .eq("id", productId)
      .maybeSingle();

    if (error) {
      throw error;
    }

    const product = data as ProductRow | null;
    const title = product
      ? `${product.name} | Domaći market`
      : "Proizvod nije pronađen | Domaći market";
    const description = buildDescription(product);

    const rawImageUrl = product?.image_urls?.find(
      (url) => url && url.trim().length > 0,
    );
    const imageUrl = normalizeImageUrl(rawImageUrl ?? null, publicBaseUrl);

    const availability =
      product?.available_now === false
        ? "https://schema.org/OutOfStock"
        : "https://schema.org/InStock";

    const nextYear = new Date().getFullYear() + 1;
    const priceValidUntil = `${nextYear}-12-31`;

    const hasPositivePrice =
      product?.price_per_kg != null && product.price_per_kg > 0;

    const productJsonLd = product
      ? {
          "@context": "https://schema.org",
          "@type": "Product",
          name: product.name,
          description: product.description || description,
          sku: product.id,
          productID: product.id,
          image:
            product.image_urls && product.image_urls.length > 0
              ? product.image_urls
              : [imageUrl],
          brand: {
            "@type": "Brand",
            name: "Domaći Market",
          },
          category: product.category || undefined,
          offers: {
            "@type": "Offer",
            priceCurrency: "RSD",
            ...(hasPositivePrice ? { price: product.price_per_kg } : {}),
            availability,
            itemCondition: "https://schema.org/NewCondition",
            priceValidUntil,
            url: canonicalUrl,
            seller: {
              "@type": "Organization",
              name: product.location
                ? `Poljoprivredno gazdinstvo (${product.location})`
                : "Domaći Market",
              ...(product.seller_id
                ? {
                    url: `${publicBaseUrl}/seller/${encodeURIComponent(product.seller_id)}`,
                  }
                : {}),
            },
          },
        }
      : undefined;

    const breadcrumbJsonLd = product
      ? {
          "@context": "https://schema.org",
          "@type": "BreadcrumbList",
          itemListElement: [
            { "@type": "ListItem", position: 1, name: "Početna", item: `${publicBaseUrl}/` },
            {
              "@type": "ListItem",
              position: 2,
              name: "Pijaca hrane",
              item: `${publicBaseUrl}/categories`,
            },
            {
              "@type": "ListItem",
              position: 3,
              name: product.name,
              item: canonicalUrl,
            },
          ],
        }
      : undefined;

    const jsonLd =
      productJsonLd && breadcrumbJsonLd
        ? [productJsonLd, breadcrumbJsonLd]
        : productJsonLd;

    const sections: HtmlSection[] | undefined = product
      ? [
          {
            heading: "Povezane stranice",
            links: [
              ...(product.seller_id
                ? [
                    {
                      label: "Profil gazdinstva i svi proizvodi prodavca",
                      href: `${publicBaseUrl}/seller/${encodeURIComponent(product.seller_id)}`,
                    },
                  ]
                : []),
              {
                label: "Pijaca domaće hrane — sve kategorije",
                href: `${publicBaseUrl}/categories`,
              },
              {
                label: "Mapa seoskih gazdinstava u Srbiji",
                href: `${publicBaseUrl}/sellers-map`,
              },
            ],
          },
        ]
      : undefined;

    const bodyParagraphs: string[] = [];
    if (product) {
      const priceText =
        product.price_per_kg != null
          ? `Cena: ${product.price_per_kg} RSD/${product.unit_type || "kom"}`
          : "";
      const locationText = product.location ? `Lokacija: ${product.location}` : "";
      const categoryText = product.category ? `Kategorija: ${product.category}` : "";
      const infoParts = [priceText, locationText, categoryText].filter(Boolean).join(" • ");
      if (infoParts) bodyParagraphs.push(infoParts);

      if (product.description && product.description.trim().length > 0) {
        bodyParagraphs.push(product.description.trim());
      }
      bodyParagraphs.push(
        "Domaći Market — direktna kupovina domaće hrane sa proverenih seoskih gazdinstava u Srbiji bez posrednika.",
      );
    } else {
      bodyParagraphs.push(description);
    }

    const html = buildHtml({
      title,
      description,
      previewUrl,
      canonicalUrl,
      imageUrl,
      robots: product ? "index,follow,max-image-preview:large" : "noindex,nofollow",
      jsonLd,
      ogType: "product",
      bodyHeading: product ? product.name : "Proizvod nije pronađen",
      bodyParagraphs,
      breadcrumbs: product
        ? [
            { label: "Početna", href: `${publicBaseUrl}/` },
            { label: "Pijaca hrane", href: `${publicBaseUrl}/categories` },
            { label: product.name },
          ]
        : undefined,
      sections,
      redirectNote: "Preusmeravanje na proizvod...",
      linkLabel: "klikni ovde",
    });

    const responseHeaders: Record<string, string> = {
      "content-type": "text/html; charset=utf-8",
      "cache-control": product
        ? "public, max-age=0, s-maxage=60, stale-while-revalidate=300"
        : "no-cache, no-store, must-revalidate",
      vary: "User-Agent",
    };
    if (!product) {
      responseHeaders["x-robots-tag"] = "noindex, nofollow";
    }

    return new Response(html, {
      status: product ? 200 : 404,
      headers: responseHeaders,
    });
  } catch (err) {
    console.error("Edge Function Error:", err);
    const fallbackBaseUrl = resolvePublicBaseUrl();
    return new Response(
      buildHtml({
        title: FALLBACK_TITLE,
        description: FALLBACK_DESCRIPTION,
        previewUrl: request.url,
        canonicalUrl: request.url,
        imageUrl: `${fallbackBaseUrl}/og-banner.jpg`,
        robots: "noindex,nofollow",
        ogType: "product",
        redirectNote: "Preusmeravanje na proizvod...",
        linkLabel: "klikni ovde",
      }),
      {
        status: 503,
        headers: {
          "content-type": "text/html; charset=utf-8",
          "cache-control": "no-store, max-age=0",
          "x-robots-tag": "noindex, nofollow",
        },
      },
    );
  }
}

export const onRequestGet = async (context: {
  request: Request;
  env?: any;
}): Promise<Response> => {
  return handleProductPreview(context.request, context.env);
};

export async function GET(request: Request): Promise<Response> {
  return handleProductPreview(request);
}
