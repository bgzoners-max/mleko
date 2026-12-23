-- ============================================================================
-- Migration: Remove phone_public from public.profiles GRANT SELECT
-- Datum: 2026-12-21
-- ============================================================================
--
-- Svrha:
-- Skinuti phone_public iz kolona koje mogu da citaju anon i authenticated korisnici.
-- Telefon broj se cuva zahtevana frontend aplikacija i verifikacioni tok,
-- ali ne mora da bude vidljiv preko direktnih SQL poziva ili access-a.
--
-- Rešenje:
-- 1. Skinuti table-level SELECT privilegiju (osiguravamo reset).
-- 2. Dodeliti pravo citanja iskljucivo bezbednim kolonama (izbacio phone_public).
-- ============================================================================

-- 1. Skinuti table-level SELECT privilegiju (osiguravamo reset)
REVOKE SELECT ON public.profiles FROM anon, authenticated;

-- 2. Dodeliti pravo citanja iskljucivo bezbednim kolonama (izbacio phone_public, zadrzane javne pravne kolone bez bpg)
GRANT SELECT (
  id, display_name, city, postal_code, role, is_guest, farm_name, location,
  profile_image_url, is_verified, seller_story, farm_gallery_urls,
  seller_tags, seller_quick_replies, lat, lng, created_at, updated_at,
  legal_type, pib, legal_liability_accepted_at
) ON public.profiles TO anon, authenticated;