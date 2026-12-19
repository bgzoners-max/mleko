-- ============================================================================
-- 20261219120000_denormalize_product_aggregates.sql
-- Performanse (krug 3): denormalizacija product agregata.
--
-- PRE: dve trigger-održavane summary tabele (product_order_summary,
--      product_review_summary) koje su svaki products_with_ratings /
--      get_home_products / search_products_fts upit plaćale sa po 2 JOIN-a;
--      statusna lista brojanih porudžbina bila rascepkana po definicijama
--      (view/RPC su čitali agregate, legacy get_product_order_count je
--      brojao samo 'accepted'/'delivered').
--
-- POSLE: kolone order_count / review_count / avg_rating direktno na products,
--      održavane postojećim triggerima (adjust_product_order_summary,
--      maintain_product_order_summary, maintain_order_items_summary,
--      recompute_product_review_summary) pod JEDNOM kanonskom listom brojanih
--      statusa (accepted, shipped, delivered, archived, arhivirano — ista
--      lista kao re-sync u 20261119160000). View/RPC-ovi čitaju kolone bez
--      JOIN-ova; „Popularno" broj je identičan svuda (home vs kategorija).
--
-- POSTGRES NAPOMENE:
--   * CREATE OR REPLACE FUNCTION čuva OID, ali zbog novog BEFORE DELETE okidača
--     trg_maintain_product_order_summary se rekreira (INSERT/UPDATE grana), a
--     dodaje se trg_maintain_product_order_summary_before_delete — u AFTER
--     DELETE trenutku order_items su već nestali CASCADE i porudžbina više
--     nije vidljiva, pa bi se brojač inače zaglavio (stari bug i u summary
--     tabelama: brisanje arhivirane multi-item porudžbine ostavljalo je +1).
--   * CREATE OR REPLACE VIEW zahteva identičnu listu+tipove kolona — zadržane.
--   * Backfill se poklapa reč-po-reč sa re-sync upitom iz paket_1 migracije,
--     pa brojači ostaju identični trenutnoj produkciji posle primene.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Kanonski predikat „brojan status porudžbine" (jedan izvor istine)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_order_counted_status(p_status TEXT)
RETURNS BOOLEAN
LANGUAGE sql
IMMUTABLE
STRICT
SET search_path = public
AS $$
  SELECT p_status IN ('accepted', 'shipped', 'delivered', 'archived', 'arhivirano');
$$;

REVOKE ALL ON FUNCTION public.is_order_counted_status(TEXT) FROM PUBLIC, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 2. Denormalizovane kolone na products
-- ----------------------------------------------------------------------------
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS order_count  BIGINT  NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS review_count BIGINT  NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS avg_rating   NUMERIC NOT NULL DEFAULT 0;

-- Klijenti (anon/authenticated) ne smeju direktno da shift-uju socijalni dokaz
-- kroz PostgREST INSERT/UPDATE — kolone se popunjavaju samo triggerima
-- (ista zaštita koju su ranije imale summary tabele preko REVOKE + RLS).
REVOKE INSERT (order_count, review_count, avg_rating),
       UPDATE (order_count, review_count, avg_rating)
  ON public.products FROM anon, authenticated;

-- ----------------------------------------------------------------------------
-- 3. Backfill (deterministički, iz izvornih tabela; novi redovi su već 0)
-- ----------------------------------------------------------------------------
-- 3a. Recenzije
UPDATE public.products p
SET review_count = r.cnt,
    avg_rating   = r.avg_val
FROM (
  SELECT product_id,
         COUNT(*)::bigint       AS cnt,
         AVG(rating)::numeric AS avg_val
  FROM public.reviews
  WHERE product_id IS NOT NULL
  GROUP BY product_id
) r
WHERE p.id = r.product_id;

-- 3b. Porudžbine (multi-item UNION legacy single-item, identično paket_1 re-syncu)
UPDATE public.products p
SET order_count = o.cnt
FROM (
  SELECT product_id, COUNT(DISTINCT order_id)::bigint AS cnt
  FROM (
    SELECT oi.product_id, oi.order_id
    FROM public.order_items oi
    JOIN public.orders o ON o.id = oi.order_id
    WHERE oi.product_id IS NOT NULL
      AND public.is_order_counted_status(o.status)
    UNION ALL
    SELECT o.product_id, o.id AS order_id
    FROM public.orders o
    WHERE o.product_id IS NOT NULL
      AND public.is_order_counted_status(o.status)
      AND NOT EXISTS (
        SELECT 1 FROM public.order_items oi WHERE oi.order_id = o.id
      )
  ) counted
  GROUP BY product_id
  HAVING COUNT(DISTINCT order_id) > 0
) o
WHERE p.id = o.product_id;

-- ----------------------------------------------------------------------------
-- 4. Trigger funkcije sada održavaju kolone na products
-- ----------------------------------------------------------------------------

-- 4a. adjust_product_order_summary: primeni ±delta na sve proizvode jedne porudžbine
CREATE OR REPLACE FUNCTION public.adjust_product_order_summary(
  p_order_id UUID,
  p_delta BIGINT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_has_items BOOLEAN;
BEGIN
  IF p_delta = 0 THEN
    RETURN;
  END IF;

  SELECT EXISTS(SELECT 1 FROM public.order_items WHERE order_id = p_order_id) INTO v_has_items;

  IF v_has_items THEN
    -- Multi-item porudžbina: svaki proizvod iz stavki tačno jednom
    UPDATE public.products p
    SET order_count = GREATEST(0, p.order_count + p_delta)
    WHERE p.id IN (
      SELECT DISTINCT oi.product_id
      FROM public.order_items oi
      WHERE oi.order_id = p_order_id
        AND oi.product_id IS NOT NULL
    );
  ELSE
    -- Legacy single-item porudžbina (orders.product_id)
    UPDATE public.products p
    SET order_count = GREATEST(0, p.order_count + p_delta)
    WHERE p.id = (
      SELECT o.product_id
      FROM public.orders o
      WHERE o.id = p_order_id
        AND o.product_id IS NOT NULL
    );
  END IF;
END;
$$;

-- 4b. maintain_product_order_summary (trg na orders INSERT/UPDATE — DELETE granu
--     preuzima BEFORE DELETE okidač ispod)
CREATE OR REPLACE FUNCTION public.maintain_product_order_summary()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_old_counted BOOLEAN;
  v_new_counted BOOLEAN;
  v_delta BIGINT;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF public.is_order_counted_status(NEW.status) THEN
      PERFORM public.adjust_product_order_summary(NEW.id, 1);
    END IF;

  ELSIF TG_OP = 'UPDATE' THEN
    IF OLD.status IS DISTINCT FROM NEW.status THEN
      v_old_counted := public.is_order_counted_status(OLD.status);
      v_new_counted := public.is_order_counted_status(NEW.status);
      IF v_old_counted <> v_new_counted THEN
        v_delta := CASE WHEN v_new_counted THEN 1 ELSE -1 END;
        PERFORM public.adjust_product_order_summary(NEW.id, v_delta);
      END IF;
    END IF;
  END IF;

  RETURN NULL;
END;
$$;

-- 4b-2. BEFORE DELETE na orders: u ovom trenutku order_items još postoje
--       (cascade se dešava kasnije) i porudžbina je čitljiva — jedini bezbedan
--       momenat da se skinu -1 brojači. U AFTER DELETE fazi stavke su već
--       nestale, a trg_maintain_order_items_summary onda ne vidi roditelja
--       (nulti status) — bez BEFORE grane brojač bi ostao zaglavljen (stari
--       bug vidljiv i u product_order_summary tabeli).
CREATE OR REPLACE FUNCTION public.maintain_product_order_summary_before_delete()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF public.is_order_counted_status(OLD.status) THEN
    PERFORM public.adjust_product_order_summary(OLD.id, -1);
  END IF;
  RETURN OLD;
END;
$$;

-- Rekreacija okidača: INSERT/UPDATE ostaju AFTER; DELETE ide BEFORE.
DROP TRIGGER IF EXISTS trg_maintain_product_order_summary ON public.orders;

CREATE TRIGGER trg_maintain_product_order_summary
  AFTER INSERT OR UPDATE ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.maintain_product_order_summary();

CREATE TRIGGER trg_maintain_product_order_summary_before_delete
  BEFORE DELETE ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.maintain_product_order_summary_before_delete();

-- 4c. maintain_order_items_summary (trg na order_items INSERT/DELETE)
CREATE OR REPLACE FUNCTION public.maintain_order_items_summary()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_status TEXT;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.product_id IS NULL THEN
      RETURN NULL;
    END IF;
    SELECT status INTO v_status FROM public.orders WHERE id = NEW.order_id;
    IF public.is_order_counted_status(v_status) THEN
      UPDATE public.products
      SET order_count = GREATEST(0, order_count + 1)
      WHERE id = NEW.product_id;
    END IF;
  ELSIF TG_OP = 'DELETE' THEN
    IF OLD.product_id IS NULL THEN
      RETURN NULL;
    END IF;
    SELECT status INTO v_status FROM public.orders WHERE id = OLD.order_id;
    IF public.is_order_counted_status(v_status) THEN
      UPDATE public.products
      SET order_count = GREATEST(0, order_count - 1)
      WHERE id = OLD.product_id;
    END IF;
  END IF;
  RETURN NULL;
END;
$$;

-- 4d. recompute_product_review_summary: ponovno izračunaj review agregat za proizvod
CREATE OR REPLACE FUNCTION public.recompute_product_review_summary(p_product_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_count BIGINT;
  v_avg   NUMERIC;
BEGIN
  IF p_product_id IS NULL THEN
    RETURN;
  END IF;

  SELECT COUNT(*), COALESCE(AVG(rating), 0)::numeric
  INTO v_count, v_avg
  FROM public.reviews
  WHERE product_id = p_product_id;

  IF v_count = 0 THEN
    UPDATE public.products
    SET review_count = 0,
        avg_rating   = 0
    WHERE id = p_product_id;
  ELSE
    UPDATE public.products
    SET review_count = v_count,
        avg_rating   = v_avg
    WHERE id = p_product_id;
  END IF;
END;
$$;

-- ----------------------------------------------------------------------------
-- 5. products_with_ratings: čita kolone, bez JOIN na summary tabele
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.products_with_ratings
WITH (security_invoker = on)
AS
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
  p.avg_rating   AS avg_rating,
  p.review_count AS review_count,
  p.order_count  AS order_count,
  COALESCE(prof.is_verified, false) AS seller_is_verified,
  p.variants
FROM public.products p
LEFT JOIN public.public_profiles prof ON prof.id = p.seller_id;

GRANT SELECT ON public.products_with_ratings TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 6. get_home_products: čita kolone; identičan izlaz i redosled sortiranja
-- ----------------------------------------------------------------------------
DROP FUNCTION IF EXISTS public.get_home_products(int, text, text);

CREATE OR REPLACE FUNCTION public.get_home_products(
  p_limit int DEFAULT 50,
  p_region text DEFAULT NULL,
  p_category text DEFAULT NULL
)
RETURNS TABLE (
  id uuid,
  seller_id uuid,
  category text,
  name text,
  price_per_kg numeric,
  min_order_kg numeric,
  order_step numeric,
  available_kg numeric,
  unit_type text,
  description text,
  image_urls text[],
  pickup_options text[],
  location text,
  is_domestic boolean,
  available_now boolean,
  delivery_mode text,
  created_at timestamptz,
  seller_is_verified boolean,
  order_count bigint,
  avg_rating numeric,
  review_count bigint,
  variants jsonb
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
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
    COALESCE(prof.is_verified, false) AS seller_is_verified,
    p.order_count,
    p.avg_rating,
    p.review_count,
    p.variants
  FROM public.products p
  LEFT JOIN public.profiles prof ON prof.id = p.seller_id
  WHERE (p_region IS NULL OR p_region = '' OR p.location = p_region)
    AND (p_category IS NULL OR p_category = '' OR p.category = p_category)
  ORDER BY
    (COALESCE(array_length(p.image_urls, 1), 0) > 0) DESC,
    (p.created_at >= NOW() - INTERVAL '14 days') DESC,
    p.avg_rating DESC,
    p.order_count DESC,
    p.created_at DESC
  LIMIT GREATEST(1, LEAST(p_limit, 100));
$$;

GRANT EXECUTE ON FUNCTION public.get_home_products(INTEGER, TEXT, TEXT) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 7. search_products_fts: čita kolone
-- ----------------------------------------------------------------------------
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
    (
      p.search_vector @@ websearch_to_tsquery('simple', public.normalize_search_text(p_query))
      OR p.search_vector @@ websearch_to_tsquery('simple', public.immutable_unaccent(p_query))
      OR public.immutable_unaccent(lower(p.name)) ILIKE ('%' || public.immutable_unaccent(lower(p_query)) || '%')
      OR word_similarity(public.immutable_unaccent(lower(p_query)), public.immutable_unaccent(lower(p.name))) >= 0.35
      OR similarity(public.immutable_unaccent(lower(p.name)), public.immutable_unaccent(lower(p_query))) >= 0.3
    ) AND
    (p_category          IS NULL OR p.category     = p_category)             AND
    (p_region            IS NULL OR p.location     = p_region)               AND
    (p_available_now     IS NULL OR p.available_now = p_available_now)       AND
    (p_exclude_seller_id IS NULL OR p.seller_id   <> p_exclude_seller_id)
  ORDER BY
    ts_rank(p.search_vector, websearch_to_tsquery('simple', public.normalize_search_text(p_query))) DESC,
    word_similarity(public.immutable_unaccent(lower(p_query)), public.immutable_unaccent(lower(p.name))) DESC,
    similarity(public.immutable_unaccent(lower(p.name)), public.immutable_unaccent(lower(p_query))) DESC,
    p.created_at DESC
  LIMIT  p_limit
  OFFSET p_offset;
$$;

GRANT EXECUTE ON FUNCTION public.search_products_fts TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 8. get_product_stats: čita kolone (isti JSON oblik: avg_rating null bez recenzija)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_product_stats(p_product_id UUID)
RETURNS JSON
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT json_build_object(
    'avg_rating', CASE WHEN COALESCE(p.review_count, 0) > 0 THEN p.avg_rating ELSE NULL END,
    'review_count', COALESCE(p.review_count, 0)
  )
  FROM (SELECT 1) _
  LEFT JOIN public.products p ON p.id = p_product_id;
$$;

GRANT EXECUTE ON FUNCTION public.get_product_stats(UUID) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 9. Legacy get_product_order_count: čita kolonu (ujednačena lista statusa)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_product_order_count(p_product_id uuid)
RETURNS bigint
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(p.order_count, 0)::bigint
  FROM public.products p
  WHERE p.id = p_product_id;
$$;

GRANT EXECUTE ON FUNCTION public.get_product_order_count(uuid) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 10. handle_order_retention: telo nepromenjeno (trigeri nose održavanje),
--     osvežen opis — brojači su sada kolone na products.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_order_retention()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- Brisanje: isključivo arhivirane porudžbine kojima je istekao expires_at.
  -- (order_items padaju CASCADE; triggeri trg_maintain_product_order_summary/before_delete
  --  i trg_maintain_order_items_summary čuvaju products.order_count brojače.)
  DELETE FROM public.orders
  WHERE status = 'archived'
    AND expires_at IS NOT NULL
    AND expires_at <= now();
END;
$$;

-- ----------------------------------------------------------------------------
-- 11. Indeks za „Popularno" sort direktno nad products
--     (kroz products_with_ratings ORDER BY order_count sada MOŽE da koristi indeks;
--      do juče je sort kroz JOIN morao da se izvrši u memoriji)
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_products_order_count_created_at
  ON public.products (order_count DESC, created_at DESC);

-- ----------------------------------------------------------------------------
-- 12. Uklanjanje summary tabela (svi zavisni objekti su rewrite-ovani iznad)
--     -> jedan izvor istine, manje RLS površine, bez duplih upisa na svakoj
--        promeni porudžbine/recenzije.
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS public.product_order_summary;
DROP TABLE IF EXISTS public.product_review_summary;





