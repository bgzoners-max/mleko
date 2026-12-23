-- ============================================================================
-- Migration: Remove `is_admin` from public.profiles GRANT SELECT
-- Datum: 2026-12-20
-- ============================================================================
--
-- Svrha:
--  Skinuti `is_admin` iz kolona koje mogu da čitaju anon i authenticated korisnici.
--  Admin status se čuva zaštićeno kroz CHECK constraint i trigger
--  `protect_profile_sensitive_columns()`, pa nije potreban eksplicitni SELECT
--  prav za regularne korisnike.
--
-- Predstavljajući problem:
--  `is_admin` kolonija ne bi trebala biti vidljiva regularnim korisnicima/
--  potencijalnim atacanjam. Jezikovo je zaštićen od INSERT/UPDATE kroz
--  `protect_profile_sensitive_columns()`, ali je eksplicitnoColumn-level
--  SELECT u pravilu table-level SELECT privillege-u (PostgreSQL).
--
-- Rešenje:
--  1. Skinuti `is_admin` iz liste kolona u GRANT SELECT-u.
--  2. Ova promenlja predstavlja defense-in-depth: ni trenutni USER ni
--  budući attacker ne mogu da dohvate `is_admin` izravno preko PostgREST
--  poziva ili direktnog SQL access-a na `profiles` tabelu.
--
-- Kompatibilnost:
--  - Frontend koji koristi `context.select((AppState s) => s.user)` ili
--    specifične pod-providere će raditi kao i ranije, jer `is_admin` se
--    čuva u bazi iAvailable kroz `AppState.user.is_admin` samo ako je logovano.
--  - Admin rute (`/admin/*`) i funkcije rade kao prethodno, jer rade preko
--  `service_role` tok ili admin-pecificnih RPC funkcija.
-- ============================================================================

-- 1. Skinuti table-level SELECT privilegiju (osiguraćemo reset)
REVOKE SELECT ON public.profiles FROM anon, authenticated;

-- 2. Dodeliti pravo čitanja isključivo bezbednim kolonama (izbacio `is_admin`, zadržane javne pravne kolone bez `bpg`)
GRANT SELECT (
  id, display_name, city, postal_code, role, is_guest, farm_name, location,
  profile_image_url, phone_public, is_verified, seller_story, farm_gallery_urls,
  seller_tags, seller_quick_replies, lat, lng, created_at, updated_at,
  legal_type, pib, legal_liability_accepted_at
) ON public.profiles TO anon, authenticated;