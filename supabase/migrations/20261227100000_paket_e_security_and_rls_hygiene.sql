-- ============================================================================
-- 20261227100000_paket_e_security_and_rls_hygiene.sql
-- Paket E (P0): Bezbednost SECURITY DEFINER funkcija, konsolidacija RLS
-- politika i uklanjanje dupliranih indeksa.
--
-- 1. Kritično (P0): Zabrana direktnog anon/authenticated pozivanja internih
--    SECURITY DEFINER funkcija (send_push_notification,
--    cleanup_expired_auth_rate_limits) i svih SECURITY DEFINER trigger
--    funkcija; zabrana anon pozivanja admin i auth-only RPC funkcija.
-- 2. Uklanjanje 3 auth_rls_initplan i 11 multiple_permissive_policies
--    upozorenja iz Supabase Advisors (orders, support_tickets,
--    support_ticket_messages, message_reactions, seller_delivery_points,
--    seller_delivery_slots, product_delivery_points).
-- 3. Uklanjanje 2 duplirana indeksa (notifications, support_tickets).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. P0: Zaključavanje EXECUTE prava na SECURITY DEFINER funkcijama
-- ----------------------------------------------------------------------------

-- 1a. Interne server/trigger/cron funkcije — zabranjen pristup za PUBLIC, anon, authenticated
DO $$
DECLARE
  v_sig TEXT;
BEGIN
  FOREACH v_sig IN ARRAY ARRAY[
    'public.send_push_notification(uuid, text, text, text, text, text, text, jsonb)',
    'public.cleanup_expired_auth_rate_limits(interval)'
  ]
  LOOP
    IF to_regprocedure(v_sig) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', v_sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', v_sig);
    END IF;
  END LOOP;
END $$;

-- 1b. Sve SECURITY DEFINER trigger / event_trigger funkcije u public šemi:
-- PostgreSQL ih poziva interno kao vlasnik funkcije; klijentske uloge ne smeju
-- imati EXECUTE pravo preko PostgREST-a.
DO $$
DECLARE
  v_fn RECORD;
BEGIN
  FOR v_fn IN
    SELECT
      p.proname,
      pg_get_function_identity_arguments(p.oid) AS args
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosecdef = true
      AND pg_get_function_result(p.oid) IN ('trigger', 'event_trigger')
  LOOP
    EXECUTE format(
      'REVOKE ALL ON FUNCTION public.%I(%s) FROM PUBLIC, anon, authenticated',
      v_fn.proname,
      v_fn.args
    );
  END LOOP;
END $$;

-- 1c. Admin i autentifikovani RPC-ovi — zabranjen anon pristup
-- Napomena: public.is_admin() namerno zadržava anon EXECUTE jer ga pozivaju
-- javne SELECT politike na profiles i classified_ads (vraća false za anon).
DO $$
DECLARE
  v_sig TEXT;
BEGIN
  FOREACH v_sig IN ARRAY ARRAY[
    'public.admin_get_push_health_dashboard()',
    'public.admin_get_push_health_user_issues()',
    'public.admin_moderate_classified_ad(uuid, text)',
    'public.moderate_classified_ad(uuid, uuid, text, text)',
    'public.buyer_confirm_order_received(uuid)',
    'public.get_seller_classifieds_stats(uuid)',
    'public.is_admin_or_service_role()'
  ]
  LOOP
    IF to_regprocedure(v_sig) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon', v_sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', v_sig);
    END IF;
  END LOOP;
END $$;


-- ----------------------------------------------------------------------------
-- 2. Konsolidacija RLS politika (auth_rls_initplan + multiple_permissive_policies)
-- ----------------------------------------------------------------------------

-- 2a. public.orders: ukloni zastarelu dupliranu UPDATE politiku sa ne-initplan auth.uid()
-- ("Participants can update their orders" već pokriva buyer_id i seller_id sa (SELECT auth.uid()))
DROP POLICY IF EXISTS "Sellers can update order status" ON public.orders;

-- 2b. public.support_tickets: ukloni duplirani INSERT i objedini 3 SELECT politike u 1
DROP POLICY IF EXISTS "Users can create support tickets" ON public.support_tickets;
DROP POLICY IF EXISTS "Users can view own support tickets" ON public.support_tickets;
DROP POLICY IF EXISTS "select_own_tickets" ON public.support_tickets;
DROP POLICY IF EXISTS "admin_select_all_tickets" ON public.support_tickets;
DROP POLICY IF EXISTS "select_own_or_admin_tickets" ON public.support_tickets;

CREATE POLICY "select_own_or_admin_tickets"
  ON public.support_tickets
  FOR SELECT
  TO authenticated
  USING (
    ((SELECT auth.uid()) = user_id)
    OR (SELECT public.is_admin())
  );

-- 2c. public.support_ticket_messages: objedini admin + user SELECT i INSERT politike
DROP POLICY IF EXISTS "admin_select_ticket_messages" ON public.support_ticket_messages;
DROP POLICY IF EXISTS "user_select_ticket_messages" ON public.support_ticket_messages;
DROP POLICY IF EXISTS "select_own_or_admin_ticket_messages" ON public.support_ticket_messages;

CREATE POLICY "select_own_or_admin_ticket_messages"
  ON public.support_ticket_messages
  FOR SELECT
  TO authenticated
  USING (
    (SELECT public.is_admin())
    OR EXISTS (
      SELECT 1
      FROM public.support_tickets t
      WHERE t.id = support_ticket_messages.ticket_id
        AND t.user_id = (SELECT auth.uid())
    )
  );

DROP POLICY IF EXISTS "admin_insert_ticket_message" ON public.support_ticket_messages;
DROP POLICY IF EXISTS "user_insert_ticket_message" ON public.support_ticket_messages;
DROP POLICY IF EXISTS "insert_own_or_admin_ticket_message" ON public.support_ticket_messages;

CREATE POLICY "insert_own_or_admin_ticket_message"
  ON public.support_ticket_messages
  FOR INSERT
  TO authenticated
  WITH CHECK (
    sender_id = (SELECT auth.uid())
    AND (
      (sender_role = 'admin' AND (SELECT public.is_admin()))
      OR (
        sender_role = 'user'
        AND EXISTS (
          SELECT 1
          FROM public.support_tickets t
          WHERE t.id = support_ticket_messages.ticket_id
            AND t.user_id = (SELECT auth.uid())
            AND t.status <> 'zatvoren'
        )
      )
    )
  );

-- 2d. public.message_reactions: zameni FOR ALL sa eksplicitnim FOR INSERT (1 politika po akciji)
DROP POLICY IF EXISTS "Participants manage own reactions" ON public.message_reactions;
DROP POLICY IF EXISTS "Participants insert own reactions" ON public.message_reactions;
DROP POLICY IF EXISTS "Participants update own reactions" ON public.message_reactions;

CREATE POLICY "Participants insert own reactions"
  ON public.message_reactions
  FOR INSERT
  TO authenticated
  WITH CHECK (
    ((SELECT auth.uid()) = user_id)
    AND EXISTS (
      SELECT 1
      FROM public.conversations c
      WHERE c.id = message_reactions.conversation_id
        AND (c.buyer_id = (SELECT auth.uid()) OR c.seller_id = (SELECT auth.uid()))
    )
  );

CREATE POLICY "Participants update own reactions"
  ON public.message_reactions
  FOR UPDATE
  TO authenticated
  USING (
    ((SELECT auth.uid()) = user_id)
    AND EXISTS (
      SELECT 1
      FROM public.conversations c
      WHERE c.id = message_reactions.conversation_id
        AND (c.buyer_id = (SELECT auth.uid()) OR c.seller_id = (SELECT auth.uid()))
    )
  )
  WITH CHECK (
    ((SELECT auth.uid()) = user_id)
    AND EXISTS (
      SELECT 1
      FROM public.conversations c
      WHERE c.id = message_reactions.conversation_id
        AND (c.buyer_id = (SELECT auth.uid()) OR c.seller_id = (SELECT auth.uid()))
    )
  );

-- 2e. public.seller_delivery_points: odvoji INSERT/UPDATE/DELETE od javnog SELECT-a
DROP POLICY IF EXISTS "Sellers manage own delivery points" ON public.seller_delivery_points;
DROP POLICY IF EXISTS "Public can view active delivery points" ON public.seller_delivery_points;
DROP POLICY IF EXISTS "Sellers insert own delivery points" ON public.seller_delivery_points;
DROP POLICY IF EXISTS "Sellers update own delivery points" ON public.seller_delivery_points;
DROP POLICY IF EXISTS "Sellers delete own delivery points" ON public.seller_delivery_points;

CREATE POLICY "Public can view active delivery points"
  ON public.seller_delivery_points
  FOR SELECT
  TO public
  USING (
    is_active = true
    OR ((SELECT auth.uid()) = seller_id)
  );

CREATE POLICY "Sellers insert own delivery points"
  ON public.seller_delivery_points
  FOR INSERT
  TO authenticated
  WITH CHECK ((SELECT auth.uid()) = seller_id);

CREATE POLICY "Sellers update own delivery points"
  ON public.seller_delivery_points
  FOR UPDATE
  TO authenticated
  USING ((SELECT auth.uid()) = seller_id)
  WITH CHECK ((SELECT auth.uid()) = seller_id);

CREATE POLICY "Sellers delete own delivery points"
  ON public.seller_delivery_points
  FOR DELETE
  TO authenticated
  USING ((SELECT auth.uid()) = seller_id);

-- 2f. public.seller_delivery_slots: odvoji INSERT/UPDATE/DELETE od javnog SELECT-a
DROP POLICY IF EXISTS "Sellers manage own delivery slots" ON public.seller_delivery_slots;
DROP POLICY IF EXISTS "Public can view active delivery slots" ON public.seller_delivery_slots;
DROP POLICY IF EXISTS "Sellers insert own delivery slots" ON public.seller_delivery_slots;
DROP POLICY IF EXISTS "Sellers update own delivery slots" ON public.seller_delivery_slots;
DROP POLICY IF EXISTS "Sellers delete own delivery slots" ON public.seller_delivery_slots;

CREATE POLICY "Public can view active delivery slots"
  ON public.seller_delivery_slots
  FOR SELECT
  TO public
  USING (
    (
      is_active = true
      AND EXISTS (
        SELECT 1
        FROM public.seller_delivery_points p
        WHERE p.id = seller_delivery_slots.delivery_point_id
          AND p.is_active = true
      )
    )
    OR EXISTS (
      SELECT 1
      FROM public.seller_delivery_points p
      WHERE p.id = seller_delivery_slots.delivery_point_id
        AND p.seller_id = (SELECT auth.uid())
    )
  );

CREATE POLICY "Sellers insert own delivery slots"
  ON public.seller_delivery_slots
  FOR INSERT
  TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.seller_delivery_points p
      WHERE p.id = seller_delivery_slots.delivery_point_id
        AND p.seller_id = (SELECT auth.uid())
    )
  );

CREATE POLICY "Sellers update own delivery slots"
  ON public.seller_delivery_slots
  FOR UPDATE
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.seller_delivery_points p
      WHERE p.id = seller_delivery_slots.delivery_point_id
        AND p.seller_id = (SELECT auth.uid())
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.seller_delivery_points p
      WHERE p.id = seller_delivery_slots.delivery_point_id
        AND p.seller_id = (SELECT auth.uid())
    )
  );

CREATE POLICY "Sellers delete own delivery slots"
  ON public.seller_delivery_slots
  FOR DELETE
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.seller_delivery_points p
      WHERE p.id = seller_delivery_slots.delivery_point_id
        AND p.seller_id = (SELECT auth.uid())
    )
  );

-- 2g. public.product_delivery_points: odvoji INSERT/UPDATE/DELETE od javnog SELECT-a
DROP POLICY IF EXISTS "Sellers manage own product delivery points" ON public.product_delivery_points;
DROP POLICY IF EXISTS "Public can view product delivery points" ON public.product_delivery_points;
DROP POLICY IF EXISTS "Sellers insert own product delivery points" ON public.product_delivery_points;
DROP POLICY IF EXISTS "Sellers update own product delivery points" ON public.product_delivery_points;
DROP POLICY IF EXISTS "Sellers delete own product delivery points" ON public.product_delivery_points;

CREATE POLICY "Public can view product delivery points"
  ON public.product_delivery_points
  FOR SELECT
  TO public
  USING (
    EXISTS (
      SELECT 1
      FROM public.seller_delivery_points p
      WHERE p.id = product_delivery_points.delivery_point_id
        AND p.is_active = true
    )
    OR EXISTS (
      SELECT 1
      FROM public.products pr
      WHERE pr.id = product_delivery_points.product_id
        AND pr.seller_id = (SELECT auth.uid())
    )
  );

CREATE POLICY "Sellers insert own product delivery points"
  ON public.product_delivery_points
  FOR INSERT
  TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.products pr
      WHERE pr.id = product_delivery_points.product_id
        AND pr.seller_id = (SELECT auth.uid())
    )
  );

CREATE POLICY "Sellers update own product delivery points"
  ON public.product_delivery_points
  FOR UPDATE
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.products pr
      WHERE pr.id = product_delivery_points.product_id
        AND pr.seller_id = (SELECT auth.uid())
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.products pr
      WHERE pr.id = product_delivery_points.product_id
        AND pr.seller_id = (SELECT auth.uid())
    )
  );

CREATE POLICY "Sellers delete own product delivery points"
  ON public.product_delivery_points
  FOR DELETE
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.products pr
      WHERE pr.id = product_delivery_points.product_id
        AND pr.seller_id = (SELECT auth.uid())
    )
  );


-- ----------------------------------------------------------------------------
-- 3. Uklanjanje dupliranih indeksa
-- ----------------------------------------------------------------------------
-- Identičan sa idx_notifications_user_created_at (user_id, created_at DESC)
DROP INDEX IF EXISTS public.idx_notifications_user_created;

-- Identičan sa idx_support_tickets_user_id (user_id)
DROP INDEX IF EXISTS public.idx_support_tickets_user;
