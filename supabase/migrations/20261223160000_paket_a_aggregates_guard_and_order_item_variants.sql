-- ============================================================================
-- 20261223160000_paket_a_aggregates_guard_and_order_item_variants.sql
-- Paket A (P0):
--   A1. Nepromenjivost denormalizovanih agregata na public.products
--       (order_count, review_count, avg_rating) za direktne anon/authenticated
--       PostgREST INSERT/UPDATE pozive (table-level GRANT bi inače nadjačao
--       kolonski REVOKE u PostgreSQL-u).
--   A2. Podrška za više varijanti istog proizvoda u jednoj porudžbini:
--       dodavanje variant_id i variant_label kolona na public.order_items,
--       zamena UNIQUE(order_id, product_id) jedinstvenim indeksom po
--       (order_id, product_id, COALESCE(variant_id, '')), očuvanje tačnog
--       DISTINCT brojanja proizvoda u maintain_order_items_summary i upis
--       varijanti u create_order_with_items.
--   A3. Defense-in-depth GRANT SELECT za javne pravne kolone na profiles
--       (legal_type, pib, legal_liability_accepted_at).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. A1: Zaštita order_count / review_count / avg_rating na public.products
-- ----------------------------------------------------------------------------
-- Napomena: Funkcija je namerno SECURITY INVOKER (podrazumevano), kako bi
-- current_user pri direktnom PostgREST pozivu bio 'anon' ili 'authenticated',
-- dok unutar SECURITY DEFINER okidača (adjust_product_order_summary,
-- maintain_order_items_summary, recompute_product_review_summary) current_user
-- postaje vlasnik funkcije ('postgres'), čime legitimni trigeri nesmetano
-- ažuriraju brojače.
CREATE OR REPLACE FUNCTION public.protect_product_aggregate_columns()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF current_user IN ('anon', 'authenticated') THEN
    IF TG_OP = 'INSERT' THEN
      NEW.order_count  := 0;
      NEW.review_count := 0;
      NEW.avg_rating   := 0;
    ELSIF TG_OP = 'UPDATE' THEN
      NEW.order_count  := OLD.order_count;
      NEW.review_count := OLD.review_count;
      NEW.avg_rating   := OLD.avg_rating;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_product_aggregate_columns ON public.products;

CREATE TRIGGER trg_protect_product_aggregate_columns
  BEFORE INSERT OR UPDATE ON public.products
  FOR EACH ROW
  EXECUTE FUNCTION public.protect_product_aggregate_columns();


-- ----------------------------------------------------------------------------
-- 2. A2: Varijante u public.order_items i DISTINCT brojanje u trigeru
-- ----------------------------------------------------------------------------
ALTER TABLE public.order_items
  ADD COLUMN IF NOT EXISTS variant_id TEXT,
  ADD COLUMN IF NOT EXISTS variant_label TEXT;

-- Ukloni stari 2-kolonski UNIQUE(order_id, product_id) constraint bez obzira na naziv
ALTER TABLE public.order_items
  DROP CONSTRAINT IF EXISTS order_items_order_id_product_id_key;

DO $$
DECLARE
  v_conname TEXT;
BEGIN
  FOR v_conname IN
    SELECT c.conname
    FROM pg_constraint c
    WHERE c.conrelid = 'public.order_items'::regclass
      AND c.contype = 'u'
      AND array_length(c.conkey, 1) = 2
  LOOP
    EXECUTE format('ALTER TABLE public.order_items DROP CONSTRAINT IF EXISTS %I', v_conname);
  END LOOP;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS idx_order_items_order_product_variant_uniq
  ON public.order_items (order_id, product_id, COALESCE(variant_id, ''))
  WHERE product_id IS NOT NULL;

-- Ažuriraj maintain_order_items_summary tako da više varijanti istog proizvoda
-- u istoj porudžbini uvećavaju/umanjuju products.order_count najviše za 1
-- (usklađeno sa COUNT(DISTINCT order_id) i adjust_product_order_summary).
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
    IF public.is_order_counted_status(v_status)
       AND NOT EXISTS (
         SELECT 1
         FROM public.order_items oi2
         WHERE oi2.order_id = NEW.order_id
           AND oi2.product_id = NEW.product_id
           AND oi2.id <> NEW.id
       ) THEN
      UPDATE public.products
      SET order_count = GREATEST(0, order_count + 1)
      WHERE id = NEW.product_id;
    END IF;
  ELSIF TG_OP = 'DELETE' THEN
    IF OLD.product_id IS NULL THEN
      RETURN NULL;
    END IF;
    SELECT status INTO v_status FROM public.orders WHERE id = OLD.order_id;
    IF public.is_order_counted_status(v_status)
       AND NOT EXISTS (
         SELECT 1
         FROM public.order_items oi2
         WHERE oi2.order_id = OLD.order_id
           AND oi2.product_id = OLD.product_id
       ) THEN
      UPDATE public.products
      SET order_count = GREATEST(0, order_count - 1)
      WHERE id = OLD.product_id;
    END IF;
  END IF;
  RETURN NULL;
END;
$$;


-- ----------------------------------------------------------------------------
-- 3. A2: create_order_with_items upisuje variant_id i variant_label u order_items
-- ----------------------------------------------------------------------------
-- Eksplicitno ukloni postojeci 13-arg potpis (isti potpis se ponovo kreira
-- ispod; GRANT/REVOKE na kraju funkcije se ponovo primenjuju) kako ne bi
-- ostao stari overload.
DROP FUNCTION IF EXISTS public.create_order_with_items(
  UUID, UUID, TEXT, JSONB, TEXT, TEXT, TEXT, TEXT, TEXT, UUID, UUID, NUMERIC, TEXT
);

CREATE OR REPLACE FUNCTION public.create_order_with_items(
  p_buyer_id UUID,
  p_seller_id UUID,
  p_buyer_phone TEXT,
  p_items JSONB,
  p_note TEXT DEFAULT '',
  p_buyer_city TEXT DEFAULT '',
  p_buyer_address TEXT DEFAULT NULL,
  p_buyer_postal_code TEXT DEFAULT NULL,
  p_delivery_method TEXT DEFAULT 'courier',
  p_delivery_point_id UUID DEFAULT NULL,
  p_delivery_slot_id UUID DEFAULT NULL,
  p_delivery_fee_rsd NUMERIC DEFAULT NULL,
  p_client_order_id TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_order_id UUID;
  v_item JSONB;
  v_expires_at TIMESTAMPTZ;
  v_item_product_id UUID;
  v_item_quantity NUMERIC;
  v_item_unit_price NUMERIC;
  v_item_total_price NUMERIC;
  v_item_product_name TEXT;
  v_variant_id TEXT;
  v_variant_label TEXT;
  v_resolved_variant_id TEXT;
  v_resolved_variant_label TEXT;
  v_matched_variant JSONB;
  v_step NUMERIC;
  v_delta NUMERIC;
  v_total_amount NUMERIC := 0;
  v_product RECORD;
  v_delivery_method TEXT := COALESCE(NULLIF(TRIM(p_delivery_method), ''), 'courier');
  v_client_order_id TEXT := NULLIF(LEFT(TRIM(COALESCE(p_client_order_id, '')), 160), '');
  v_delivery_point public.seller_delivery_points%ROWTYPE;
  v_delivery_slot public.seller_delivery_slots%ROWTYPE;
BEGIN
  IF auth.uid() IS DISTINCT FROM p_buyer_id THEN
    RAISE EXCEPTION 'Unauthorized: buyer_id must match authenticated user';
  END IF;

  IF p_buyer_id = p_seller_id THEN
    RAISE EXCEPTION USING
      ERRCODE = '23514',
      MESSAGE = 'Prodavac ne može poručiti sopstveni proizvod.';
  END IF;

  -- Idempotency provera: ako je offline porudžbina već upisana, vrati postojeći ID
  IF v_client_order_id IS NOT NULL THEN
    SELECT id INTO v_order_id
    FROM public.orders
    WHERE buyer_id = p_buyer_id
      AND client_order_id = v_client_order_id
    LIMIT 1;

    IF v_order_id IS NOT NULL THEN
      RETURN v_order_id;
    END IF;
  END IF;

  IF p_buyer_phone IS NULL OR TRIM(p_buyer_phone) = '' THEN
    RAISE EXCEPTION 'buyer_phone is required';
  END IF;

  IF p_items IS NULL
     OR jsonb_typeof(p_items) <> 'array'
     OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'items are required';
  END IF;

  IF jsonb_array_length(p_items) > 50 THEN
    RAISE EXCEPTION 'Previše stavki u jednoj porudžbini (maksimalno 50).';
  END IF;

  IF v_delivery_method NOT IN ('agreement', 'pickup', 'courier', 'seller_delivery') THEN
    RAISE EXCEPTION 'invalid delivery_method';
  END IF;

  IF v_delivery_method = 'seller_delivery' THEN
    IF p_delivery_point_id IS NULL OR p_delivery_slot_id IS NULL THEN
      RAISE EXCEPTION 'delivery point and slot are required for seller_delivery';
    END IF;

    SELECT *
    INTO v_delivery_point
    FROM public.seller_delivery_points
    WHERE id = p_delivery_point_id
      AND seller_id = p_seller_id
      AND is_active = true;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'delivery point not found or inactive';
    END IF;

    SELECT *
    INTO v_delivery_slot
    FROM public.seller_delivery_slots
    WHERE id = p_delivery_slot_id
      AND delivery_point_id = p_delivery_point_id
      AND is_active = true;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'delivery slot not found or inactive';
    END IF;
  END IF;

  v_expires_at := NOW() + INTERVAL '365 days';

  BEGIN
    INSERT INTO public.orders (
      buyer_id,
      seller_id,
      product_id,
      product_name,
      quantity_kg,
      total_amount,
      note,
      buyer_city,
      buyer_phone,
      buyer_address,
      buyer_postal_code,
      delivery_method,
      delivery_city,
      delivery_point_id,
      delivery_point_label,
      delivery_address,
      delivery_weekday,
      delivery_time_from,
      delivery_time_to,
      delivery_fee_rsd,
      status,
      archived_at,
      expires_at,
      client_order_id
    )
    VALUES (
      p_buyer_id,
      p_seller_id,
      NULL,
      NULL,
      NULL,
      0,
      NULLIF(TRIM(p_note), ''),
      NULLIF(TRIM(p_buyer_city), ''),
      p_buyer_phone,
      NULLIF(TRIM(p_buyer_address), ''),
      NULLIF(TRIM(p_buyer_postal_code), ''),
      v_delivery_method,
      CASE WHEN v_delivery_method = 'seller_delivery' THEN v_delivery_point.city ELSE NULL END,
      CASE WHEN v_delivery_method = 'seller_delivery' THEN v_delivery_point.id ELSE NULL END,
      CASE WHEN v_delivery_method = 'seller_delivery' THEN v_delivery_point.label ELSE NULL END,
      CASE WHEN v_delivery_method = 'seller_delivery' THEN v_delivery_point.address ELSE NULL END,
      CASE WHEN v_delivery_method = 'seller_delivery' THEN v_delivery_slot.weekday ELSE NULL END,
      CASE WHEN v_delivery_method = 'seller_delivery' THEN v_delivery_slot.time_from ELSE NULL END,
      CASE WHEN v_delivery_method = 'seller_delivery' THEN v_delivery_slot.time_to ELSE NULL END,
      CASE WHEN v_delivery_method = 'seller_delivery' THEN v_delivery_slot.delivery_fee_rsd ELSE NULL END,
      'sent',
      NULL,
      v_expires_at,
      v_client_order_id
    )
    RETURNING id INTO v_order_id;
  EXCEPTION WHEN unique_violation THEN
    IF v_client_order_id IS NOT NULL THEN
      SELECT id INTO v_order_id
      FROM public.orders
      WHERE buyer_id = p_buyer_id
        AND client_order_id = v_client_order_id
      LIMIT 1;
      IF v_order_id IS NOT NULL THEN
        RETURN v_order_id;
      END IF;
    END IF;
    RAISE;
  END;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items)
  LOOP
    v_item_product_id := (v_item->>'product_id')::UUID;
    v_item_quantity := (v_item->>'quantity_kg')::NUMERIC;
    v_variant_id := NULLIF(TRIM(v_item->>'variant_id'), '');
    v_variant_label := NULLIF(TRIM(v_item->>'variant_label'), '');
    v_resolved_variant_id := NULL;
    v_resolved_variant_label := NULL;
    v_matched_variant := NULL;

    IF v_item_product_id IS NULL THEN
      RAISE EXCEPTION 'product_id is required for each item';
    END IF;

    IF v_item_quantity IS NULL OR v_item_quantity <= 0 OR v_item_quantity > 10000 THEN
      RAISE EXCEPTION 'quantity_kg must be between 0 and 10000 for product %', v_item_product_id;
    END IF;

    SELECT
      p.id,
      p.seller_id,
      p.name,
      p.category,
      p.unit_type,
      p.min_order_kg,
      p.order_step,
      p.price_per_kg,
      p.available_now,
      p.delivery_mode,
      p.variants
    INTO v_product
    FROM public.products p
    WHERE p.id = v_item_product_id
      AND p.seller_id = p_seller_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'product % not found for seller %', v_item_product_id, p_seller_id;
    END IF;

    IF v_delivery_method = 'seller_delivery' THEN
      IF COALESCE(v_product.delivery_mode, 'none') = 'none' THEN
        RAISE EXCEPTION 'product % does not support seller delivery', v_product.name;
      END IF;

      IF v_product.delivery_mode = 'selected_points'
         AND NOT EXISTS (
           SELECT 1
           FROM public.product_delivery_points pdp
           WHERE pdp.product_id = v_item_product_id
             AND pdp.delivery_point_id = p_delivery_point_id
         ) THEN
        RAISE EXCEPTION 'delivery point is not allowed for product %', v_product.name;
      END IF;
    END IF;

    IF v_product.available_now IS NOT TRUE THEN
      RAISE EXCEPTION 'product % is currently unavailable', v_product.name;
    END IF;

    IF v_product.unit_type NOT IN ('kg', 'L', 'kom', 'veza', 'pak') THEN
      RAISE EXCEPTION 'invalid unit for product %', v_product.name;
    END IF;

    IF v_item_quantity < v_product.min_order_kg THEN
      RAISE EXCEPTION 'quantity for % is below min_order_kg', v_product.name;
    END IF;

    v_step := v_product.order_step::NUMERIC;
    v_delta := v_item_quantity - v_product.min_order_kg;

    IF abs(v_delta - (ROUND(v_delta / v_step) * v_step)) > 0.000001 THEN
      RAISE EXCEPTION 'quantity for % must align with order step %', v_product.name, v_step;
    END IF;

    v_item_unit_price := v_product.price_per_kg;
    v_item_product_name := v_product.name;

    IF v_variant_id IS NOT NULL OR v_variant_label IS NOT NULL THEN
      SELECT elem
      INTO v_matched_variant
      FROM jsonb_array_elements(COALESCE(v_product.variants, '[]'::jsonb)) elem
      WHERE (v_variant_id IS NOT NULL AND elem->>'id' = v_variant_id)
         OR (v_variant_id IS NULL AND v_variant_label IS NOT NULL AND lower(elem->>'label') = lower(v_variant_label))
      LIMIT 1;

      IF v_matched_variant IS NULL THEN
        RAISE EXCEPTION 'variant not found for product %', v_product.name;
      END IF;

      v_item_unit_price := (v_matched_variant->>'price')::NUMERIC;
      IF v_item_unit_price IS NULL OR v_item_unit_price <= 0 THEN
        RAISE EXCEPTION 'invalid variant price for product %', v_product.name;
      END IF;

      v_resolved_variant_id := NULLIF(TRIM(v_matched_variant->>'id'), '');
      v_resolved_variant_label := NULLIF(TRIM(v_matched_variant->>'label'), '');
      v_item_product_name := v_product.name || ' (' || v_resolved_variant_label || ')';
    END IF;

    IF v_product.unit_type IN ('kg', 'L')
       AND v_product.min_order_kg > 0
       AND v_product.min_order_kg < 1 THEN
      v_item_total_price := ROUND((v_item_quantity / v_product.min_order_kg) * v_item_unit_price, 2);
    ELSE
      v_item_total_price := ROUND(v_item_quantity * v_item_unit_price, 2);
    END IF;

    INSERT INTO public.order_items (
      order_id, product_id, product_name, quantity_kg, unit_type,
      unit_price, total_price, variant_id, variant_label
    )
    VALUES (
      v_order_id,
      v_item_product_id,
      v_item_product_name,
      v_item_quantity,
      v_product.unit_type,
      v_item_unit_price,
      v_item_total_price,
      v_resolved_variant_id,
      v_resolved_variant_label
    )
    ON CONFLICT (order_id, product_id, COALESCE(variant_id, ''))
      WHERE product_id IS NOT NULL
    DO UPDATE SET
      quantity_kg = public.order_items.quantity_kg + EXCLUDED.quantity_kg,
      total_price = ROUND(public.order_items.total_price + EXCLUDED.total_price, 2);

    v_total_amount := v_total_amount + v_item_total_price;
  END LOOP;

  UPDATE public.orders
  SET total_amount = ROUND(v_total_amount, 2)
  WHERE id = v_order_id;

  RETURN v_order_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_order_with_items(
  UUID, UUID, TEXT, JSONB, TEXT, TEXT, TEXT, TEXT, TEXT, UUID, UUID, NUMERIC, TEXT
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_order_with_items(
  UUID, UUID, TEXT, JSONB, TEXT, TEXT, TEXT, TEXT, TEXT, UUID, UUID, NUMERIC, TEXT
) TO authenticated, service_role;


-- ----------------------------------------------------------------------------
-- 4. A3: Defense-in-depth kolonski GRANT SELECT za javne pravne kolone profila
-- ----------------------------------------------------------------------------
GRANT SELECT (
  legal_type,
  pib,
  legal_liability_accepted_at
) ON public.profiles TO anon, authenticated;
