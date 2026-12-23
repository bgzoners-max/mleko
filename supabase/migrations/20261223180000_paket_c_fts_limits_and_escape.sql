-- ============================================================================
-- 20261223180000_paket_c_fts_limits_and_escape.sql
-- Paket C (P2 - C2):
--   Očvršćavanje javne pretrage proizvoda search_products_fts:
--   1. Ograničenje paginacije: p_limit u opsegu [1, 100], p_offset >= 0
--      (sprečava neograničene upite sa skupim pg_trgm similarity proračunima).
--   2. Escapovanje specijalnih LIKE/ILIKE džokera (%, _, \) u p_query kako
--      upit poput '%' ne bi zaobišao FTS i skenirao celu tabelu.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.search_products_fts(
  p_query             text,
  p_category          text    DEFAULT NULL,
  p_region            text    DEFAULT NULL,
  p_available_now     boolean DEFAULT NULL,
  p_exclude_seller_id uuid    DEFAULT NULL,
  p_limit             int     DEFAULT 20,
  p_offset            int     DEFAULT 0
)
RETURNS SETOF public.products_with_ratings
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
  SELECT
    p.id,
    p.seller_id,
    p.category,
    p.name,
    p.price_per_kg,
    p.min_order_kg,
    p.order_step,
    p.available_kg,
    p.unit_type,
    p.description,
    p.image_urls,
    p.pickup_options,
    p.location,
    p.is_domestic,
    p.available_now,
    p.delivery_mode,
    p.created_at,
    p.avg_rating,
    p.review_count,
    p.order_count,
    COALESCE(prof.is_verified, false) AS seller_is_verified,
    p.variants
  FROM public.products p
  LEFT JOIN public.public_profiles prof ON prof.id = p.seller_id
  WHERE
    COALESCE(btrim(p_query), '') <> '' AND
    (
      p.search_vector @@ websearch_to_tsquery('simple', public.normalize_search_text(p_query))
      OR p.search_vector @@ websearch_to_tsquery('simple', public.immutable_unaccent(p_query))
      OR public.immutable_unaccent(lower(p.name)) ILIKE (
        '%' || regexp_replace(public.immutable_unaccent(lower(btrim(p_query))), '([%_\\])', '\\\1', 'g') || '%'
      ) ESCAPE '\'
      OR word_similarity(public.immutable_unaccent(lower(p_query)), public.immutable_unaccent(lower(p.name))) >= 0.35
      OR similarity(public.immutable_unaccent(lower(p.name)), public.immutable_unaccent(lower(p_query))) >= 0.3
    ) AND
    (p_category          IS NULL OR p.category      = p_category)            AND
    (p_region            IS NULL OR p.location      = p_region)              AND
    (p_available_now     IS NULL OR p.available_now = p_available_now)       AND
    (p_exclude_seller_id IS NULL OR p.seller_id    <> p_exclude_seller_id)
  ORDER BY
    ts_rank(p.search_vector, websearch_to_tsquery('simple', public.normalize_search_text(p_query))) DESC,
    word_similarity(public.immutable_unaccent(lower(p_query)), public.immutable_unaccent(lower(p.name))) DESC,
    similarity(public.immutable_unaccent(lower(p.name)), public.immutable_unaccent(lower(p_query))) DESC,
    p.created_at DESC
  LIMIT  GREATEST(1, LEAST(COALESCE(p_limit, 20), 100))
  OFFSET GREATEST(0, COALESCE(p_offset, 0));
$$;

GRANT EXECUTE ON FUNCTION public.search_products_fts(TEXT, TEXT, TEXT, BOOLEAN, UUID, INTEGER, INTEGER)
  TO anon, authenticated;
