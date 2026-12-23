-- Integration checks for order status flow at DB level.
-- Run with: npx supabase db reset && psql "$SUPABASE_DB_URL" -f supabase/tests/order_status_flow_integration.sql

BEGIN;

-- This script validates schema/function/trigger availability and core flow invariants.

DO $$
BEGIN
  IF to_regclass('public.order_status_audit_logs') IS NULL THEN
    RAISE EXCEPTION 'order_status_audit_logs table missing';
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger
    WHERE tgname = 'trg_enforce_order_status_transition'
  ) THEN
    RAISE EXCEPTION 'trg_enforce_order_status_transition missing';
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger
    WHERE tgname = 'trg_log_order_status_change_audit'
  ) THEN
    RAISE EXCEPTION 'trg_log_order_status_change_audit missing';
  END IF;
END $$;

DO $$
BEGIN
  IF to_regprocedure('public.buyer_confirm_order_received(uuid)') IS NULL THEN
    RAISE EXCEPTION 'buyer_confirm_order_received(uuid) missing';
  END IF;
END $$;

-- to_regprocedure() can be unreliable for TRIGGER functions on some PG versions; use pg_proc.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'notify_order_status_change'
  ) THEN
    RAISE EXCEPTION 'notify_order_status_change() missing';
  END IF;
END $$;

-- Manual archive state must still be part of status check.
DO $$
DECLARE
  has_archived_in_check boolean;
BEGIN
  SELECT pg_get_constraintdef(oid) ILIKE '%archived%'
  INTO has_archived_in_check
  FROM pg_constraint
  WHERE conname = 'orders_status_check'
  LIMIT 1;

  IF COALESCE(has_archived_in_check, false) = false THEN
    RAISE EXCEPTION 'orders_status_check does not include archived';
  END IF;
END $$;

-- Denormalizovani product agregati (20261219120000): kolone direktno na products,
-- održavane triggerima; stare summary side-tabele više ne postoje.
DO $$
BEGIN
  -- Kolone postoje na products
  IF (SELECT COUNT(*) FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = 'products'
          AND column_name IN ('order_count', 'review_count', 'avg_rating')) <> 3 THEN
    RAISE EXCEPTION 'products.order_count/review_count/avg_rating columns missing';
  END IF;

  -- Triggeri i dalje postoje (ista imena; tela sada održavaju products kolone)
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'trg_maintain_product_order_summary_before_delete'
  ) THEN
    RAISE EXCEPTION 'trg_maintain_product_order_summary_before_delete missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'trg_maintain_order_items_summary'
  ) THEN
    RAISE EXCEPTION 'trg_maintain_order_items_summary missing';
  END IF;

  -- Stare summary tabele moraju biti uklonjene (jedan izvor istine)
  IF to_regclass('public.product_order_summary') IS NOT NULL THEN
    RAISE EXCEPTION 'product_order_summary must be dropped (denormalizacija na products)';
  END IF;

  IF to_regclass('public.product_review_summary') IS NOT NULL THEN
    RAISE EXCEPTION 'product_review_summary must be dropped (denormalizacija na products)';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'trg_maintain_product_order_summary'
  ) THEN
    RAISE EXCEPTION 'trg_maintain_product_order_summary missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'trg_maintain_product_review_summary'
  ) THEN
    RAISE EXCEPTION 'trg_maintain_product_review_summary missing';
  END IF;

  IF to_regclass('public.products_with_ratings') IS NULL THEN
    RAISE EXCEPTION 'products_with_ratings view missing';
  END IF;

  IF to_regprocedure('public.get_home_products(integer,text,text)') IS NULL THEN
    RAISE EXCEPTION 'get_home_products(integer,text,text) missing';
  END IF;
END $$;

-- Uveri se da view vise ne poziva stare N+1 funkcije po redu
DO $$
DECLARE
  view_def text;
BEGIN
  SELECT pg_get_viewdef('public.products_with_ratings'::regclass, false)
  INTO view_def;

  IF view_def LIKE '%get_product_order_count(%' THEN
    RAISE EXCEPTION 'products_with_ratings still uses per-row get_product_order_count()';
  END IF;

  IF view_def LIKE '%is_seller_verified(%' THEN
    RAISE EXCEPTION 'products_with_ratings still uses per-row is_seller_verified()';
  END IF;

  IF view_def LIKE '%product_order_summary%' OR view_def LIKE '%product_review_summary%' THEN
    RAISE EXCEPTION 'products_with_ratings still joins dropped summary tables';
  END IF;

  IF view_def NOT LIKE '%order_count%' THEN
    RAISE EXCEPTION 'products_with_ratings must expose denormalized order_count';
  END IF;
END $$;

-- Funkcionalni test (rollback na kraju fajla): trigger lanac održava
-- products.order_count kroz ceo životni ciklus porudžbine + review agregate.
DO $$
DECLARE
  v_buyer_id UUID := gen_random_uuid();
  v_seller_id UUID := gen_random_uuid();
  v_product_id UUID := gen_random_uuid();
  v_order_id UUID;
  v_order_count BIGINT;
  v_review_count BIGINT;
  v_avg_rating NUMERIC;
BEGIN
  -- Privremeni korisnici (triger on_auth_user_created popunjava profiles)
  INSERT INTO auth.users (id, email, raw_user_meta_data)
  VALUES
    (v_buyer_id, 'denorm_buyer@mleko.rs', jsonb_build_object('display_name', 'Denorm Kupac', 'phone', '0601112223', 'role', 'buyer')),
    (v_seller_id, 'denorm_seller@mleko.rs', jsonb_build_object('display_name', 'Denorm Prodavac', 'phone', '0603334445', 'role', 'seller'));

  UPDATE public.profiles SET phone = '0601112223' WHERE id = v_buyer_id;
  UPDATE public.profiles SET phone = '0603334445' WHERE id = v_seller_id;

  -- Privremeni proizvod (cena 500 RSD, korak 0.5, min 1)
  INSERT INTO public.products (
    id, seller_id, name, category, unit_type, min_order_kg, order_step,
    price_per_kg, available_now, available_kg, location
  )
  VALUES (
    v_product_id, v_seller_id, 'Denorm Test Mleko', 'Mlečni proizvodi', 'L', 1.0, 0.5,
    500, true, 100, 'Beograd'
  );

  -- Kreiranje porudžbine kao autentifikovani kupac (status 'sent' -> ne broji se)
  PERFORM set_config('request.jwt.claim.sub', v_buyer_id::text, true);
  PERFORM set_config('role', 'authenticated', true);
  v_order_id := public.create_order_with_items(
    p_buyer_id := v_buyer_id,
    p_seller_id := v_seller_id,
    p_buyer_phone := '0601112223',
    p_items := jsonb_build_array(
      jsonb_build_object('product_id', v_product_id, 'quantity_kg', 1.5, 'unit_type', 'L')
    ),
    p_buyer_city := 'Beograd'
  );
  PERFORM set_config('role', 'postgres', true);
  PERFORM set_config('request.jwt.claim.sub', '', true);

  SELECT order_count INTO v_order_count FROM public.products WHERE id = v_product_id;
  IF v_order_count <> 0 THEN
    RAISE EXCEPTION 'order_count mora biti 0 dok je status sent, bio je %', v_order_count;
  END IF;

  -- A1 sigurnosna provera: prodavac kao authenticated NE SME direktno menjati order_count/review_count/avg_rating
  PERFORM set_config('request.jwt.claim.sub', v_seller_id::text, true);
  PERFORM set_config('role', 'authenticated', true);
  UPDATE public.products
  SET order_count = 9999, review_count = 88, avg_rating = 5.0
  WHERE id = v_product_id;
  PERFORM set_config('role', 'postgres', true);
  PERFORM set_config('request.jwt.claim.sub', '', true);

  SELECT order_count, review_count, avg_rating
  INTO v_order_count, v_review_count, v_avg_rating
  FROM public.products WHERE id = v_product_id;
  IF v_order_count <> 0 OR v_review_count <> 0 OR v_avg_rating <> 0 THEN
    RAISE EXCEPTION 'A1 propust: authenticated prodavac je uspeo da izmeni agregate (order_count=%, review_count=%, avg_rating=%)',
      v_order_count, v_review_count, v_avg_rating;
  END IF;

  -- sent -> accepted: +1 (kanonska lista brojanih statusa)
  UPDATE public.orders SET status = 'accepted' WHERE id = v_order_id;
  SELECT order_count INTO v_order_count FROM public.products WHERE id = v_product_id;
  IF v_order_count <> 1 THEN
    RAISE EXCEPTION 'order_count mora biti 1 nakon accepted, bio je %', v_order_count;
  END IF;

  -- accepted -> shipped -> delivered: i dalje se broji (1)
  UPDATE public.orders SET status = 'shipped' WHERE id = v_order_id;
  UPDATE public.orders SET status = 'delivered' WHERE id = v_order_id;
  SELECT order_count INTO v_order_count FROM public.products WHERE id = v_product_id;
  IF v_order_count <> 1 THEN
    RAISE EXCEPTION 'order_count mora ostati 1 kroz shipped->delivered, bio je %', v_order_count;
  END IF;

  -- Recenzija nakon isporuke: review_count=1, avg_rating=4
  INSERT INTO public.reviews (buyer_id, seller_id, order_id, product_id, rating, comment)
  VALUES (v_buyer_id, v_seller_id, v_order_id, v_product_id, 4, 'Odličan proizvod');
  SELECT review_count, avg_rating INTO v_review_count, v_avg_rating
  FROM public.products WHERE id = v_product_id;
  IF v_review_count <> 1 OR v_avg_rating <> 4 THEN
    RAISE EXCEPTION 'review agregati neispravni: count=%, avg=%', v_review_count, v_avg_rating;
  END IF;

  -- delivered -> archived: i dalje brojan (1)
  UPDATE public.orders SET status = 'archived' WHERE id = v_order_id;
  SELECT order_count INTO v_order_count FROM public.products WHERE id = v_product_id;
  IF v_order_count <> 1 THEN
    RAISE EXCEPTION 'order_count mora ostati 1 u archived, bio je %', v_order_count;
  END IF;

  -- B3 test: retention brisanje istekle arhivirane porudžbine ČUVA doživotni order_count (1)
  UPDATE public.orders SET expires_at = now() - interval '1 day' WHERE id = v_order_id;
  PERFORM public.handle_order_retention();
  IF EXISTS (SELECT 1 FROM public.orders WHERE id = v_order_id) THEN
    RAISE EXCEPTION 'handle_order_retention mora obrisati isteklu archived porudžbinu';
  END IF;
  SELECT order_count INTO v_order_count FROM public.products WHERE id = v_product_id;
  IF v_order_count <> 1 THEN
    RAISE EXCEPTION 'B3 propust: handle_order_retention je umanjio doživotni order_count (očekivano 1, dobijeno %)', v_order_count;
  END IF;

  -- Direktno (ne-retention) brisanje aktivne/brojane porudžbine i dalje skida brojač za -1
  PERFORM set_config('request.jwt.claim.sub', v_buyer_id::text, true);
  PERFORM set_config('role', 'authenticated', true);
  v_order_id := public.create_order_with_items(
    p_buyer_id := v_buyer_id,
    p_seller_id := v_seller_id,
    p_buyer_phone := '0601112223',
    p_items := jsonb_build_array(
      jsonb_build_object('product_id', v_product_id, 'quantity_kg', 1.0, 'unit_type', 'L')
    ),
    p_buyer_city := 'Beograd'
  );
  PERFORM set_config('role', 'postgres', true);
  PERFORM set_config('request.jwt.claim.sub', '', true);
  UPDATE public.orders SET status = 'accepted' WHERE id = v_order_id;
  SELECT order_count INTO v_order_count FROM public.products WHERE id = v_product_id;
  IF v_order_count <> 2 THEN
    RAISE EXCEPTION 'order_count mora biti 2 nakon druge accepted porudžbine, bio je %', v_order_count;
  END IF;

  DELETE FROM public.orders WHERE id = v_order_id;
  SELECT order_count INTO v_order_count FROM public.products WHERE id = v_product_id;
  IF v_order_count <> 1 THEN
    RAISE EXCEPTION 'order_count mora pasti sa 2 na 1 nakon direktnog brisanja porudžbine, bio je %', v_order_count;
  END IF;
END $$;

ROLLBACK;
