-- Paket 3 (P1): Zamena N+1 COUNT(*) HTTP zahteva za brojanje proizvoda po kategorijama
-- jednim GROUP BY Postgres RPC pozivom (SECURITY INVOKER — poštuje postojeći javni SELECT RLS na products).

CREATE OR REPLACE FUNCTION public.get_product_category_counts(
  p_category_names text[],
  p_region text DEFAULT NULL,
  p_available_now boolean DEFAULT NULL,
  p_query text DEFAULT NULL,
  p_exclude_seller_id uuid DEFAULT NULL,
  p_min_price numeric DEFAULT NULL,
  p_max_price numeric DEFAULT NULL
)
RETURNS TABLE (
  category text,
  product_count bigint
)
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_tokens text[];
  v_clean_query text;
BEGIN
  IF p_category_names IS NULL OR array_length(p_category_names, 1) IS NULL THEN
    RETURN;
  END IF;

  IF p_query IS NOT NULL AND length(btrim(p_query)) > 0 THEN
    v_clean_query := btrim(regexp_replace(p_query, '[*%_]', '', 'g'));
    IF length(v_clean_query) > 0 THEN
      v_tokens := regexp_split_to_array(v_clean_query, '\s+');
      IF array_length(v_tokens, 1) > 8 THEN
        v_tokens := v_tokens[1:8];
      END IF;
    END IF;
  END IF;

  RETURN QUERY
  SELECT
    p.category::text,
    COUNT(*)::bigint AS product_count
  FROM public.products p
  WHERE p.category = ANY(p_category_names)
    AND (p_exclude_seller_id IS NULL OR p.seller_id <> p_exclude_seller_id)
    AND (p_region IS NULL OR length(btrim(p_region)) = 0 OR p.location = p_region)
    AND (p_available_now IS DISTINCT FROM true OR p.available_now = true)
    AND (p_min_price IS NULL OR p.price_per_kg >= p_min_price)
    AND (p_max_price IS NULL OR p.price_per_kg <= p_max_price)
    AND (
      v_tokens IS NULL
      OR NOT EXISTS (
        SELECT 1
        FROM unnest(v_tokens) AS tok
        WHERE length(tok) > 0
          AND p.name NOT ILIKE ('%' || tok || '%')
      )
    )
  GROUP BY p.category;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_product_category_counts(
  text[], text, boolean, text, uuid, numeric, numeric
) TO anon, authenticated, service_role;
