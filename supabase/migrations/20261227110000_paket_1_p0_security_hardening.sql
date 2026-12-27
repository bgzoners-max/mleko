-- ============================================================================
-- 20261227110000_paket_1_p0_security_hardening.sql
-- Paket 1 (P0 — Multi-Agent Security Audit):
--   1. Popravka mrtvih `current_user IN ('anon', 'authenticated')` guard-ova
--      unutar SECURITY DEFINER funkcija (gde je current_user uvek 'postgres'):
--      - public.enforce_order_status_transition()
--      - public.get_or_create_conversation()
--      - public.check_push_configuration()
--   2. Maskiranje is_admin i phone_public kolona u public.public_profiles
--      za sve osim vlasnika profila i admina.
--   3. Sprečavanje zaobilaženja admin moderacije na public.classified_ads
--      (vlasnik ne može vratiti status='rejected' u 'active').
--   4. Rate-limit + IP-vezana deduplikacija za increment_classified_ad_views,
--      globalni rate-limit za increment_classified_ad_interaction, sigurniji
--      IP lookup u check_and_record_auth_rate_limit i max 10 push tokena po
--      korisniku u register_push_token.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1a. public.enforce_order_status_transition(): zameni mrtav current_user sa auth.role()
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.enforce_order_status_transition()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_caller UUID;
  v_role TEXT := COALESCE(auth.role(), '');
  v_is_seller BOOLEAN := false;
  v_is_buyer BOOLEAN := false;
  v_allowed BOOLEAN := false;
BEGIN
  -- Direktni PostgREST pozivi (anon/authenticated) ne smeju menjati nijednu kolonu
  -- porudžbine osim dozvoljene tranzicije statusa i razloga otkazivanja prilikom
  -- samog otkazivanja od strane prodavca.
  IF v_role IN ('anon', 'authenticated') THEN
    IF NEW.id IS DISTINCT FROM OLD.id
      OR NEW.buyer_id IS DISTINCT FROM OLD.buyer_id
      OR NEW.seller_id IS DISTINCT FROM OLD.seller_id
      OR NEW.product_id IS DISTINCT FROM OLD.product_id
      OR NEW.product_name IS DISTINCT FROM OLD.product_name
      OR NEW.quantity_kg IS DISTINCT FROM OLD.quantity_kg
      OR NEW.unit_type IS DISTINCT FROM OLD.unit_type
      OR NEW.total_amount IS DISTINCT FROM OLD.total_amount
      OR NEW.note IS DISTINCT FROM OLD.note
      OR NEW.buyer_city IS DISTINCT FROM OLD.buyer_city
      OR NEW.buyer_phone IS DISTINCT FROM OLD.buyer_phone
      OR NEW.buyer_address IS DISTINCT FROM OLD.buyer_address
      OR NEW.buyer_postal_code IS DISTINCT FROM OLD.buyer_postal_code
      OR NEW.prefer_call IS DISTINCT FROM OLD.prefer_call
      OR NEW.delivery_method IS DISTINCT FROM OLD.delivery_method
      OR NEW.delivery_city IS DISTINCT FROM OLD.delivery_city
      OR NEW.delivery_point_id IS DISTINCT FROM OLD.delivery_point_id
      OR NEW.delivery_point_label IS DISTINCT FROM OLD.delivery_point_label
      OR NEW.delivery_address IS DISTINCT FROM OLD.delivery_address
      OR NEW.delivery_weekday IS DISTINCT FROM OLD.delivery_weekday
      OR NEW.delivery_time_from IS DISTINCT FROM OLD.delivery_time_from
      OR NEW.delivery_time_to IS DISTINCT FROM OLD.delivery_time_to
      OR NEW.delivery_fee_rsd IS DISTINCT FROM OLD.delivery_fee_rsd
      OR NEW.created_at IS DISTINCT FROM OLD.created_at
      OR NEW.archived_at IS DISTINCT FROM OLD.archived_at
      OR NEW.expires_at IS DISTINCT FROM OLD.expires_at
      OR NEW.status_changed_at IS DISTINCT FROM OLD.status_changed_at
    THEN
      RAISE EXCEPTION 'Izmena zaštićenih podataka porudžbine nije dozvoljena.'
        USING ERRCODE = 'insufficient_privilege';
    END IF;

    IF NEW.cancellation_reason IS DISTINCT FROM OLD.cancellation_reason
       AND NOT (
         OLD.status IS DISTINCT FROM NEW.status
         AND NEW.status = 'cancelled_by_seller'
         AND auth.uid() = OLD.seller_id
       ) THEN
      RAISE EXCEPTION 'Razlog otkazivanja može se izmeniti samo pri otkazivanju porudžbine od strane prodavca.'
        USING ERRCODE = 'insufficient_privilege';
    END IF;
  END IF;

  IF OLD.status = NEW.status THEN
    RETURN NEW;
  END IF;

  -- Dozvoli automatsku i jednokratnu normalizaciju 'arhivirano' -> 'archived'
  IF OLD.status = 'arhivirano' AND NEW.status = 'archived' THEN
    RETURN NEW;
  END IF;

  v_caller := auth.uid();

  -- Sistemski / service_role poziv (cron, background sync, interni helperi)
  IF v_role = 'service_role'
     OR (v_role NOT IN ('anon', 'authenticated') AND v_caller IS NULL) THEN
    v_allowed := CASE OLD.status
      WHEN 'sent' THEN NEW.status IN ('accepted', 'rejected')
      WHEN 'accepted' THEN NEW.status IN ('shipped', 'cancelled_by_seller')
      WHEN 'shipped' THEN NEW.status IN ('delivered', 'cancelled_by_seller')
      WHEN 'rejected' THEN NEW.status = 'archived'
      WHEN 'cancelled_by_seller' THEN NEW.status = 'archived'
      WHEN 'delivered' THEN NEW.status = 'archived'
      WHEN 'archived' THEN false
      ELSE false
    END;

    IF NOT v_allowed THEN
      RAISE EXCEPTION 'Nedozvoljena promena statusa porudžbine (sistem): % -> %',
        OLD.status, NEW.status
        USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
  END IF;

  v_is_seller := (v_caller = OLD.seller_id);
  v_is_buyer  := (v_caller = OLD.buyer_id);

  IF NOT v_is_seller AND NOT v_is_buyer THEN
    RAISE EXCEPTION 'Nemate dozvolu za izmenu ove porudžbine.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  v_allowed := CASE OLD.status
    WHEN 'sent' THEN
      v_is_seller AND NEW.status IN ('accepted', 'rejected')
    WHEN 'accepted' THEN
      v_is_seller AND NEW.status IN ('shipped', 'cancelled_by_seller')
    WHEN 'shipped' THEN
      (v_is_seller AND NEW.status = 'cancelled_by_seller')
      OR
      (v_is_buyer AND NEW.status = 'delivered')
    WHEN 'rejected' THEN
      (v_is_seller OR v_is_buyer) AND NEW.status = 'archived'
    WHEN 'cancelled_by_seller' THEN
      (v_is_seller OR v_is_buyer) AND NEW.status = 'archived'
    WHEN 'delivered' THEN
      (v_is_seller OR v_is_buyer) AND NEW.status = 'archived'
    WHEN 'archived' THEN false
    ELSE false
  END;

  IF NOT v_allowed THEN
    RAISE EXCEPTION 'Nedozvoljena promena statusa porudžbine (%): % -> %',
      CASE WHEN v_is_seller THEN 'prodavac' ELSE 'kupac' END,
      OLD.status, NEW.status
      USING ERRCODE = 'check_violation',
      HINT = 'Dozvoljeno: sent->accepted/rejected; accepted->shipped/cancelled_by_seller; shipped->delivered/cancelled_by_seller; rejected/cancelled_by_seller/delivered->archived.';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.enforce_order_status_transition() FROM PUBLIC, anon, authenticated;


-- ----------------------------------------------------------------------------
-- 1b. public.get_or_create_conversation(): zameni mrtav current_user sa auth.role()
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_or_create_conversation(
  p_buyer_id uuid,
  p_seller_id uuid,
  p_product_id uuid DEFAULT NULL::uuid,
  p_ad_id uuid DEFAULT NULL::uuid,
  p_order_id uuid DEFAULT NULL::uuid,
  p_update_order_id boolean DEFAULT true
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_conv_id UUID;
  v_product_id UUID := p_product_id;
  v_ad_id UUID := p_ad_id;
  v_product_owner UUID;
  v_ad_owner UUID;
  v_role TEXT := COALESCE(auth.role(), '');
BEGIN
  IF p_buyer_id = p_seller_id THEN
    RAISE EXCEPTION 'Buyer and seller cannot be the same user';
  END IF;

  -- Samo učesnik razgovora (ili service_role / interni DB poziv) sme pozvati RPC
  IF v_role IN ('anon', 'authenticated')
     AND (auth.uid() IS NULL OR (auth.uid() <> p_buyer_id AND auth.uid() <> p_seller_id)) THEN
    RAISE EXCEPTION USING
      ERRCODE = '42501',
      MESSAGE = 'Not authorized to create conversation for other users';
  END IF;

  IF p_order_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.orders o
      WHERE o.id = p_order_id
        AND o.buyer_id = p_buyer_id
        AND o.seller_id = p_seller_id
    ) THEN
      RAISE EXCEPTION USING
        ERRCODE = '42501',
        MESSAGE = 'Order does not belong to specified buyer and seller';
    END IF;
  END IF;

  IF v_product_id IS NOT NULL THEN
    SELECT p.seller_id INTO v_product_owner
    FROM public.products p
    WHERE p.id = v_product_id;

    IF NOT FOUND THEN
      IF p_order_id IS NOT NULL THEN
        v_product_id := NULL;
      ELSE
        RAISE EXCEPTION USING
          ERRCODE = '42501',
          MESSAGE = 'Product does not belong to specified seller';
      END IF;
    ELSIF v_product_owner <> p_seller_id THEN
      RAISE EXCEPTION USING
        ERRCODE = '42501',
        MESSAGE = 'Product does not belong to specified seller';
    END IF;
  END IF;

  IF v_ad_id IS NOT NULL THEN
    SELECT ca.user_id INTO v_ad_owner
    FROM public.classified_ads ca
    WHERE ca.id = v_ad_id;

    IF NOT FOUND THEN
      IF p_order_id IS NOT NULL THEN
        v_ad_id := NULL;
      ELSE
        RAISE EXCEPTION USING
          ERRCODE = '42501',
          MESSAGE = 'Classified ad does not belong to specified seller';
      END IF;
    ELSIF v_ad_owner <> p_seller_id THEN
      RAISE EXCEPTION USING
        ERRCODE = '42501',
        MESSAGE = 'Classified ad does not belong to specified seller';
    END IF;
  END IF;

  IF p_order_id IS NOT NULL THEN
    SELECT id INTO v_conv_id
    FROM public.conversations
    WHERE order_id = p_order_id
      AND buyer_id = p_buyer_id
      AND seller_id = p_seller_id
    LIMIT 1;

    IF v_conv_id IS NOT NULL THEN
      RETURN v_conv_id;
    END IF;
  END IF;

  IF v_product_id IS NOT NULL THEN
    SELECT id INTO v_conv_id
    FROM public.conversations
    WHERE buyer_id = p_buyer_id
      AND seller_id = p_seller_id
      AND product_id = v_product_id
      AND (p_order_id IS NULL OR order_id IS NULL)
    ORDER BY (order_id IS NULL) DESC, updated_at DESC
    LIMIT 1;
  ELSIF v_ad_id IS NOT NULL THEN
    SELECT id INTO v_conv_id
    FROM public.conversations
    WHERE buyer_id = p_buyer_id
      AND seller_id = p_seller_id
      AND ad_id = v_ad_id
      AND (p_order_id IS NULL OR order_id IS NULL)
    ORDER BY (order_id IS NULL) DESC, updated_at DESC
    LIMIT 1;
  ELSE
    SELECT id INTO v_conv_id
    FROM public.conversations
    WHERE buyer_id = p_buyer_id
      AND seller_id = p_seller_id
      AND product_id IS NULL
      AND ad_id IS NULL
      AND (p_order_id IS NULL OR order_id IS NULL)
    ORDER BY (order_id IS NULL) DESC, updated_at DESC
    LIMIT 1;
  END IF;

  IF v_conv_id IS NOT NULL THEN
    IF p_order_id IS NOT NULL AND p_update_order_id THEN
      UPDATE public.conversations
      SET order_id = p_order_id, updated_at = NOW()
      WHERE id = v_conv_id AND order_id IS NULL;
    END IF;
    RETURN v_conv_id;
  END IF;

  BEGIN
    INSERT INTO public.conversations (
      buyer_id,
      seller_id,
      product_id,
      ad_id,
      order_id,
      created_at,
      updated_at
    )
    VALUES (
      p_buyer_id,
      p_seller_id,
      v_product_id,
      v_ad_id,
      p_order_id,
      NOW(),
      NOW()
    )
    RETURNING id INTO v_conv_id;

    RETURN v_conv_id;
  EXCEPTION WHEN unique_violation THEN
    IF p_order_id IS NOT NULL THEN
      SELECT id INTO v_conv_id
      FROM public.conversations
      WHERE order_id = p_order_id
        AND buyer_id = p_buyer_id
        AND seller_id = p_seller_id
      LIMIT 1;
    END IF;

    IF v_conv_id IS NULL AND v_product_id IS NOT NULL THEN
      SELECT id INTO v_conv_id
      FROM public.conversations
      WHERE buyer_id = p_buyer_id
        AND seller_id = p_seller_id
        AND product_id = v_product_id
        AND (p_order_id IS NULL OR order_id IS NULL)
      LIMIT 1;
    ELSIF v_conv_id IS NULL AND v_ad_id IS NOT NULL THEN
      SELECT id INTO v_conv_id
      FROM public.conversations
      WHERE buyer_id = p_buyer_id
        AND seller_id = p_seller_id
        AND ad_id = v_ad_id
        AND (p_order_id IS NULL OR order_id IS NULL)
      LIMIT 1;
    ELSIF v_conv_id IS NULL THEN
      SELECT id INTO v_conv_id
      FROM public.conversations
      WHERE buyer_id = p_buyer_id
        AND seller_id = p_seller_id
        AND product_id IS NULL
        AND ad_id IS NULL
        AND (p_order_id IS NULL OR order_id IS NULL)
      LIMIT 1;
    END IF;

    RETURN v_conv_id;
  END;
END;
$$;

REVOKE ALL ON FUNCTION public.get_or_create_conversation(uuid, uuid, uuid, uuid, uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_or_create_conversation(uuid, uuid, uuid, uuid, uuid, boolean) TO authenticated, service_role;


-- ----------------------------------------------------------------------------
-- 1c. public.check_push_configuration(): zahtevaj is_admin_or_service_role()
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.check_push_configuration()
RETURNS TABLE(
  checked_at timestamp with time zone,
  edge_config_ok boolean,
  functions_base_url text,
  anon_key_present boolean,
  total_tokens bigint,
  users_with_tokens bigint,
  tokens_created_24h bigint,
  notifications_24h bigint,
  deliveries_24h bigint,
  successful_deliveries_24h bigint,
  failed_deliveries_24h bigint,
  delivery_success_rate numeric,
  last_notification_at timestamp with time zone,
  last_delivery_at timestamp with time zone,
  overall_status text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_base_url TEXT;
  v_service_key TEXT;
  v_anon_key TEXT;
BEGIN
  IF NOT public.is_admin_or_service_role() THEN
    RAISE EXCEPTION 'Pristup odbijen: samo administrator može proveriti push konfiguraciju.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  BEGIN
    SELECT decrypted_secret INTO v_base_url FROM vault.decrypted_secrets WHERE name = 'functions_base_url' LIMIT 1;
  EXCEPTION WHEN OTHERS THEN v_base_url := NULL;
  END;

  BEGIN
    SELECT decrypted_secret INTO v_service_key FROM vault.decrypted_secrets WHERE name = 'service_role_key' LIMIT 1;
  EXCEPTION WHEN OTHERS THEN v_service_key := NULL;
  END;

  BEGIN
    SELECT decrypted_secret INTO v_anon_key FROM vault.decrypted_secrets WHERE name = 'anon_key' LIMIT 1;
  EXCEPTION WHEN OTHERS THEN v_anon_key := NULL;
  END;

  IF v_base_url IS NULL OR v_base_url = '' THEN
    SELECT value INTO v_base_url FROM public.edge_config WHERE key = 'functions_base_url' LIMIT 1;
  END IF;

  RETURN QUERY
  WITH token_stats AS (
    SELECT
      COUNT(*) AS total_tokens,
      COUNT(DISTINCT user_id) AS users_with_tokens,
      COUNT(*) FILTER (WHERE user_push_tokens.created_at > NOW() - INTERVAL '24 hours') AS tokens_created_24h
    FROM public.user_push_tokens
  ),
  notification_stats AS (
    SELECT
      COUNT(*) FILTER (WHERE notifications.created_at > NOW() - INTERVAL '24 hours') AS notifications_24h,
      MAX(notifications.created_at) AS last_notification_at
    FROM public.notifications
  ),
  delivery_stats AS (
    SELECT
      COUNT(*) FILTER (WHERE push_delivery_logs.created_at > NOW() - INTERVAL '24 hours') AS deliveries_24h,
      COUNT(*) FILTER (
        WHERE push_delivery_logs.created_at > NOW() - INTERVAL '24 hours'
          AND status = 'success'
      ) AS successful_deliveries_24h,
      COUNT(*) FILTER (
        WHERE push_delivery_logs.created_at > NOW() - INTERVAL '24 hours'
          AND status IN ('error', 'partial', 'no_tokens', 'invalid_request')
      ) AS failed_deliveries_24h,
      MAX(push_delivery_logs.created_at) AS last_delivery_at
    FROM public.push_delivery_logs
  ),
  summary AS (
    SELECT
      NOW() AS checked_at,
      (v_base_url IS NOT NULL AND v_base_url <> '' AND v_service_key IS NOT NULL AND v_service_key <> '') AS edge_config_ok,
      v_base_url AS functions_base_url,
      ((v_service_key IS NOT NULL AND v_service_key <> '') OR (v_anon_key IS NOT NULL AND v_anon_key <> '')) AS anon_key_present,
      token_stats.total_tokens,
      token_stats.users_with_tokens,
      token_stats.tokens_created_24h,
      notification_stats.notifications_24h,
      delivery_stats.deliveries_24h,
      delivery_stats.successful_deliveries_24h,
      delivery_stats.failed_deliveries_24h,
      ROUND(
        CASE
          WHEN delivery_stats.deliveries_24h = 0 THEN 0
          ELSE (delivery_stats.successful_deliveries_24h::NUMERIC / delivery_stats.deliveries_24h::NUMERIC) * 100
        END,
        2
      ) AS delivery_success_rate,
      notification_stats.last_notification_at,
      delivery_stats.last_delivery_at
    FROM token_stats, notification_stats, delivery_stats
  )
  SELECT
    summary.checked_at,
    summary.edge_config_ok,
    summary.functions_base_url,
    summary.anon_key_present,
    summary.total_tokens,
    summary.users_with_tokens,
    summary.tokens_created_24h,
    summary.notifications_24h,
    summary.deliveries_24h,
    summary.successful_deliveries_24h,
    summary.failed_deliveries_24h,
    summary.delivery_success_rate,
    summary.last_notification_at,
    summary.last_delivery_at,
    CASE
      WHEN NOT summary.edge_config_ok THEN 'misconfigured'
      WHEN summary.total_tokens = 0 THEN 'no_tokens'
      WHEN summary.deliveries_24h > 0 AND summary.delivery_success_rate < 50 THEN 'degraded'
      ELSE 'healthy'
    END AS overall_status
  FROM summary;
END;
$$;

REVOKE ALL ON FUNCTION public.check_push_configuration() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_push_configuration() TO authenticated, service_role;


-- ----------------------------------------------------------------------------
-- 2. public.public_profiles: maskiraj is_admin i phone_public za ne-vlasnike
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.public_profiles AS
SELECT
  p.id,
  CASE
    WHEN (SELECT auth.uid()) = p.id OR (SELECT public.is_admin()) THEN p.email
    ELSE NULL::text
  END AS email,
  CASE
    WHEN p.phone_public OR (SELECT auth.uid()) = p.id OR (SELECT public.is_admin()) THEN p.phone
    ELSE NULL::text
  END AS phone,
  p.display_name,
  p.city,
  p.postal_code,
  p.role,
  p.is_guest,
  p.farm_name,
  p.location,
  p.profile_image_url,
  CASE
    WHEN (SELECT auth.uid()) = p.id OR (SELECT public.is_admin()) THEN p.phone_public
    ELSE false
  END AS phone_public,
  p.is_verified,
  p.seller_story,
  p.farm_gallery_urls,
  p.seller_tags,
  p.seller_quick_replies,
  CASE
    WHEN (SELECT auth.uid()) = p.id OR (SELECT public.is_admin()) THEN p.is_admin
    ELSE false
  END AS is_admin,
  p.lat,
  p.lng,
  p.created_at,
  CASE
    WHEN (SELECT auth.uid()) = p.id OR (SELECT public.is_admin()) THEN p.address
    ELSE NULL::text
  END AS address,
  p.legal_type,
  CASE
    WHEN (SELECT auth.uid()) = p.id OR (SELECT public.is_admin()) THEN p.bpg
    ELSE NULL::text
  END AS bpg,
  CASE
    WHEN p.bpg IS NOT NULL AND length(p.bpg) = 12 THEN '••••••••'::text || right(p.bpg, 4)
    ELSE NULL::text
  END AS bpg_masked,
  p.pib,
  (
    (p.bpg IS NOT NULL AND length(p.bpg) = 12)
    OR (p.pib IS NOT NULL AND length(p.pib) = 9)
  ) AS has_registered_entity,
  p.legal_liability_accepted_at
FROM public.profiles p
WHERE (SELECT auth.uid()) = p.id
   OR (SELECT public.is_admin())
   OR p.role = 'seller'::text
   OR p.farm_name IS NOT NULL
   OR EXISTS (
     SELECT 1 FROM public.classified_ads ca
     WHERE ca.user_id = p.id AND ca.status = 'active'::text
   )
   OR EXISTS (
     SELECT 1 FROM public.reviews r
     WHERE r.buyer_id = p.id
   )
   OR EXISTS (
     SELECT 1 FROM public.orders o
     WHERE o.buyer_id = p.id AND o.seller_id = (SELECT auth.uid())
   )
   OR EXISTS (
     SELECT 1 FROM public.conversations c
     WHERE (c.buyer_id = p.id AND c.seller_id = (SELECT auth.uid()))
        OR (c.seller_id = p.id AND c.buyer_id = (SELECT auth.uid()))
   );

ALTER VIEW public.public_profiles SET (security_invoker = false);
GRANT SELECT ON public.public_profiles TO anon, authenticated;


-- ----------------------------------------------------------------------------
-- 3. public.protect_classified_ad_administrative_columns(): zaštiti moderaciju
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.protect_classified_ad_administrative_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_is_caller_admin BOOLEAN := public.is_admin_or_service_role();
  v_internal_metrics BOOLEAN := COALESCE(current_setting('app.internal_ad_metrics_update', true), '') = 'true';
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NOT v_is_caller_admin THEN
      NEW.status := 'active';
      NEW.is_featured := false;
      NEW.featured_until := NULL;
      NEW.is_urgent := false;
      NEW.reports_count := 0;
      NEW.call_clicks_count := 0;
      NEW.shares_count := 0;
      NEW.views_count := 0;
      NEW.favorites_count := 0;
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    NEW.user_id := OLD.user_id;

    IF NOT v_is_caller_admin THEN
      IF NOT v_internal_metrics THEN
        IF OLD.status = 'rejected' THEN
          RAISE EXCEPTION USING
            ERRCODE = '42501',
            MESSAGE = 'Oglas uklonjen moderacijom ne može biti izmenjen niti ponovo aktiviran.';
        END IF;

        IF NEW.status IS DISTINCT FROM OLD.status
           AND NEW.status NOT IN ('active', 'sold', 'archived') THEN
          RAISE EXCEPTION USING
            ERRCODE = '42501',
            MESSAGE = 'Nedozvoljena promena statusa oglasa.';
        END IF;
      END IF;

      IF (NEW.is_featured IS DISTINCT FROM OLD.is_featured) OR
         (NEW.is_urgent IS DISTINCT FROM OLD.is_urgent) OR
         (NEW.featured_until IS DISTINCT FROM OLD.featured_until) THEN
        RAISE EXCEPTION USING
          ERRCODE = '42501',
          MESSAGE = 'Samo administrator može menjati status istaknutosti ili hitnosti oglasa.';
      END IF;

      IF NOT v_internal_metrics THEN
        NEW.reports_count := OLD.reports_count;
        NEW.call_clicks_count := OLD.call_clicks_count;
        NEW.shares_count := OLD.shares_count;
        NEW.views_count := OLD.views_count;
        NEW.favorites_count := OLD.favorites_count;
      END IF;
    END IF;
    RETURN NEW;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.protect_classified_ad_administrative_columns() FROM PUBLIC, anon, authenticated;


-- ----------------------------------------------------------------------------
-- 4a. public.check_and_record_auth_rate_limit(): preferiraj cf-connecting-ip / x-real-ip
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.check_and_record_auth_rate_limit(
  p_endpoint text,
  p_max_requests integer DEFAULT 10,
  p_window_seconds integer DEFAULT 300
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_headers JSONB;
  v_uid UUID := auth.uid();
  v_xff TEXT;
  v_xff_parts TEXT[];
  v_raw_ip TEXT;
  v_identifier TEXT;
  v_now TIMESTAMPTZ := clock_timestamp();
  v_window INTERVAL := (GREATEST(p_window_seconds, 1) || ' seconds')::interval;
  v_count INT;
BEGIN
  IF v_uid IS NOT NULL THEN
    v_identifier := 'uid:' || v_uid::text;
  ELSE
    BEGIN
      v_headers := current_setting('request.headers', true)::jsonb;
    EXCEPTION WHEN OTHERS THEN
      v_headers := '{}'::jsonb;
    END;

    v_xff := nullif(trim(COALESCE(v_headers->>'x-forwarded-for', '')), '');
    IF v_xff IS NOT NULL THEN
      v_xff_parts := string_to_array(v_xff, ',');
      v_xff := nullif(trim(v_xff_parts[array_upper(v_xff_parts, 1)]), '');
    END IF;

    v_raw_ip := coalesce(
      nullif(trim(v_headers->>'cf-connecting-ip'), ''),
      nullif(trim(v_headers->>'x-real-ip'), ''),
      v_xff
    );

    IF v_raw_ip IS NULL
       OR NOT (
            v_raw_ip ~ '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'
         OR v_raw_ip ~ '^[0-9a-fA-F:]*:[0-9a-fA-F:]*$'
       )
    THEN
      v_identifier := 'ip:unknown_client';
    ELSE
      v_identifier := 'ip:' || v_raw_ip;
    END IF;
  END IF;

  IF (random() < 0.05) THEN
    PERFORM public.cleanup_expired_auth_rate_limits(INTERVAL '1 hour');
  END IF;

  INSERT INTO public.auth_rate_limits (identifier, endpoint, request_count, window_start)
  VALUES (v_identifier, p_endpoint, 1, v_now)
  ON CONFLICT (identifier, endpoint)
  DO UPDATE SET
    request_count = CASE
      WHEN public.auth_rate_limits.window_start <= v_now - v_window THEN 1
      ELSE public.auth_rate_limits.request_count + 1
    END,
    window_start = CASE
      WHEN public.auth_rate_limits.window_start <= v_now - v_window THEN v_now
      ELSE public.auth_rate_limits.window_start
    END
  RETURNING request_count INTO v_count;

  RETURN v_count <= p_max_requests;
END;
$$;


-- ----------------------------------------------------------------------------
-- 4b. public.increment_classified_ad_views(): rate-limit + IP-vezan hash
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.increment_classified_ad_views(
  ad_id uuid,
  p_viewer_id text DEFAULT NULL::text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_owner UUID;
  v_status TEXT;
  v_headers JSONB := '{}'::jsonb;
  v_ua TEXT := '';
  v_ip TEXT := 'unknown';
  v_viewer_hash TEXT;
  v_inserted_count INT := 0;
  v_allowed BOOLEAN;
BEGIN
  IF ad_id IS NULL THEN
    RETURN;
  END IF;

  -- 1. Rate-limit: najviše 30 pregleda po klijentu u 5 minuta (sprečava table-flood DoS)
  v_allowed := public.check_and_record_auth_rate_limit('ad_view', 30, 300);
  IF NOT v_allowed THEN
    RETURN;
  END IF;

  SELECT user_id, status
    INTO v_owner, v_status
  FROM public.classified_ads
  WHERE id = increment_classified_ad_views.ad_id;

  IF NOT FOUND OR v_status <> 'active' THEN
    RETURN;
  END IF;

  IF v_user IS NOT NULL AND v_user = v_owner THEN
    RETURN;
  END IF;

  BEGIN
    v_headers := COALESCE(current_setting('request.headers', true)::jsonb, '{}'::jsonb);
  EXCEPTION WHEN OTHERS THEN
    v_headers := '{}'::jsonb;
  END;

  v_ua := COALESCE(v_headers->>'user-agent', '');
  IF v_ua ~* '(bot|spider|crawler|facebookexternalhit|whatsapp|viber|telegrambot|slackbot|preview)' THEN
    RETURN;
  END IF;

  IF v_user IS NOT NULL THEN
    v_viewer_hash := 'usr:' || v_user::text;
  ELSE
    -- Za anonimne pozive veži deduplikaciju za server-side IP (klijentski p_viewer_id
    -- ne može da zaobiđe 24h deduplikaciju niti da zatrpava classified_ad_views).
    v_ip := COALESCE(
      nullif(trim(v_headers->>'cf-connecting-ip'), ''),
      nullif(trim(v_headers->>'x-real-ip'), ''),
      nullif(trim(split_part(v_headers->>'x-forwarded-for', ',', 1)), ''),
      'unknown'
    );
    v_viewer_hash := 'ip:' || md5(v_ip);
  END IF;

  WITH inserted_or_updated AS (
    INSERT INTO public.classified_ad_views (ad_id, viewer_hash, last_viewed_at)
    VALUES (increment_classified_ad_views.ad_id, v_viewer_hash, now())
    ON CONFLICT (ad_id, viewer_hash)
    DO UPDATE SET last_viewed_at = now()
    WHERE classified_ad_views.last_viewed_at <= now() - INTERVAL '24 hours'
    RETURNING ad_id
  )
  SELECT count(*) INTO v_inserted_count FROM inserted_or_updated;

  IF v_inserted_count > 0 THEN
    PERFORM set_config('app.internal_ad_metrics_update', 'true', true);
    UPDATE public.classified_ads
    SET views_count = views_count + 1,
        last_view_at = now()
    WHERE id = increment_classified_ad_views.ad_id;
    PERFORM set_config('app.internal_ad_metrics_update', 'false', true);
  END IF;

  IF random() < 0.05 THEN
    DELETE FROM public.classified_ad_views
    WHERE last_viewed_at < now() - INTERVAL '14 days';
  END IF;
END;
$$;


-- ----------------------------------------------------------------------------
-- 4c. public.increment_classified_ad_interaction(): globalni rate-limit po tipu
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.increment_classified_ad_interaction(
  ad_id uuid,
  p_type text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_owner UUID;
  v_status TEXT;
  v_allowed BOOLEAN;
BEGIN
  IF p_type NOT IN ('call', 'share') THEN
    RETURN;
  END IF;

  -- Globalni rate-limit po klijentu i tipu (ograničava kardinalnost auth_rate_limits)
  v_allowed := public.check_and_record_auth_rate_limit(
    'ad_interaction:' || p_type,
    30,
    300
  );
  IF NOT v_allowed THEN
    RETURN;
  END IF;

  SELECT user_id, status
    INTO v_owner, v_status
  FROM public.classified_ads
  WHERE id = increment_classified_ad_interaction.ad_id;

  IF NOT FOUND OR v_status <> 'active' THEN
    RETURN;
  END IF;

  IF v_user IS NOT NULL AND v_user = v_owner THEN
    RETURN;
  END IF;

  PERFORM set_config('app.internal_ad_metrics_update', 'true', true);

  IF p_type = 'call' THEN
    UPDATE public.classified_ads
    SET call_clicks_count = call_clicks_count + 1
    WHERE id = increment_classified_ad_interaction.ad_id;
  ELSIF p_type = 'share' THEN
    UPDATE public.classified_ads
    SET shares_count = shares_count + 1
    WHERE id = increment_classified_ad_interaction.ad_id;
  END IF;

  PERFORM set_config('app.internal_ad_metrics_update', 'false', true);
END;
$$;


-- ----------------------------------------------------------------------------
-- 4d. public.register_push_token(): ograniči na max 10 tokena po korisniku
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.register_push_token(
  p_installation_id text,
  p_token text,
  p_platform text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_installation_id TEXT := btrim(COALESCE(p_installation_id, ''));
  v_token TEXT := btrim(COALESCE(p_token, ''));
  v_platform TEXT := lower(btrim(COALESCE(p_platform, '')));
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF v_installation_id = '' OR length(v_installation_id) > 256 THEN
    RAISE EXCEPTION 'Invalid installation_id';
  END IF;

  IF v_token = '' OR length(v_token) > 4096 THEN
    RAISE EXCEPTION 'Invalid push token';
  END IF;

  IF v_platform NOT IN ('android', 'ios', 'web') THEN
    RAISE EXCEPTION 'Invalid push platform';
  END IF;

  DELETE FROM public.user_push_tokens
  WHERE (installation_id = v_installation_id AND user_id <> v_uid)
     OR (token = v_token AND (user_id <> v_uid OR installation_id <> v_installation_id));

  INSERT INTO public.user_push_tokens (
    user_id,
    installation_id,
    token,
    platform,
    updated_at
  )
  VALUES (
    v_uid,
    v_installation_id,
    v_token,
    v_platform,
    NOW()
  )
  ON CONFLICT (user_id, installation_id)
  DO UPDATE SET
    token = EXCLUDED.token,
    platform = EXCLUDED.platform,
    updated_at = NOW();

  -- Zaštita od FCM fan-out amplifikacije: zadrži najviše 10 najnovijih tokena po korisniku
  DELETE FROM public.user_push_tokens
  WHERE user_id = v_uid
    AND installation_id NOT IN (
      SELECT installation_id
      FROM public.user_push_tokens
      WHERE user_id = v_uid
      ORDER BY updated_at DESC
      LIMIT 10
    );
END;
$$;
