-- ============================================================================
-- 20261223170000_paket_b_retention_lifetime_order_count.sql
-- Paket B (P1 - B3):
--   Očuvanje doživotnog brojača realizovanih porudžbina (products.order_count,
--   socijalni dokaz / „Popularno" bedž) kada automatski retention posao
--   handle_order_retention() obriše stare arhivirane porudžbine kojima je
--   istekao expires_at.
--
--   Ručno/administrativno brisanje reda iz public.orders (izvan retention
--   posla) i dalje normalno umanjuje products.order_count za -1.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.maintain_product_order_summary_before_delete()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF COALESCE(current_setting('app.retention_purge', true), '') <> 'on'
     AND public.is_order_counted_status(OLD.status) THEN
    PERFORM public.adjust_product_order_summary(OLD.id, -1);
  END IF;
  RETURN OLD;
END;
$$;

CREATE OR REPLACE FUNCTION public.handle_order_retention()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- Označi transakciju/poziv kao retention čišćenje kako BEFORE DELETE okidač
  -- ne bi oduzimao istorijski zarađen order_count sa proizvoda.
  PERFORM set_config('app.retention_purge', 'on', true);

  DELETE FROM public.orders
  WHERE status = 'archived'
    AND expires_at IS NOT NULL
    AND expires_at <= now();

  PERFORM set_config('app.retention_purge', 'off', true);
END;
$$;
