-- ============================================================================
-- Migration: `products` INSERT zahteva seller status (server-side enforcement)
-- Datum: 2026-12-08
--
-- PROBLEM:
-- RLS polisa "Authenticated users can create products" je dozvoljavala
-- INSERT bilo kojem autentifikovanom korisniku (`seller_id = auth.uid()`).
-- Prodavačka ograničenja (`/add-product` ruta, becoming-seller tok) bila su
-- EnFORCIRANA ISKLJUČIVO na klijentu (router guard), pa je registrovani kupac
-- mogao direktnim PostgREST pozivom da objavi proizvod, zaobišavši
-- becoming-seller registraciju i UI tok objavljivanja.
--
-- REŠENJE:
-- INSERT polisa sada zahteva da autor proizvoda ima `profiles.role = 'seller'`
-- (UI mod koji se legitimno postavlja kroz becoming-seller tok; zaštićen je
-- CHECK constraint-om i normalizacijom iz 20261208100000). SELECT/UPDATE/
-- DELETE polise ostaju nepromenjene.
--
-- KOMPATIBILNOST:
-- - Router guard već blokira `/add-product` i `/product/edit/*` za korisnike
--   sa `role != 'seller'`, pa UI tok ostaje identičan.
-- - Nijedan SECURITY DEFINER RPC ne INSERT-uje direktno u `products`
--   (provereno preko pretrage migracija), pa nema sistemskog toka koji bi
--   polisa prekinula.
-- ============================================================================

DROP POLICY IF EXISTS "Authenticated users can create products" ON public.products;
CREATE POLICY "Authenticated users can create products"
  ON public.products
  FOR INSERT
  TO authenticated
  WITH CHECK (
    (SELECT auth.uid()) = seller_id
    AND EXISTS (
      SELECT 1
      FROM public.profiles sp
      WHERE sp.id = (SELECT auth.uid())
        AND sp.role = 'seller'
    )
  );
