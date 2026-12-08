-- ============================================================================
-- Migration: Normalizacija `profiles.role` inputa (bezbednost + robusnost)
-- Datum: 2026-12-08
--
-- PROBLEM:
-- 1. `handle_new_user()` triger prosleđuje `raw_user_meta_data->>'role'`
--    nevalidiran u `public.profiles.role`. Iako CHECK constraint
--    `role IN ('buyer','seller')` sprečava upis proizvoljnih vrednosti,
--    signup metadata sa nevalidnom vrednošću (npr. `role: 'admin'` poslat
--    direktno na GoTrue API) izaziva grešku constraint-a UNUTAR trigera,
--    što obara celu registraciju (self-DoS neprijateljskim metapodatcima).
-- 2. `protect_profile_sensitive_columns()` triger ne normalizuje `role`,
--    pa svaki direktan klijentski UPDATE sa nevalidnom vrednošću završava
--    sirovom Postgres greškom umesto predvidivim ponašanjem.
--
-- REŠENJE:
-- 1. `handle_new_user()`: `role` iz metapodataka se normalizuje — samo
--    'buyer'/'seller' prolaze, sve ostalo postaje 'buyer'. Ponašanje za
--    OAuth (display_name lanac, avatar_url/picture, zadržavanje postojeće
--    `role` pri ON CONFLICT) ostaje identično verziji iz 20261004100000.
-- 2. `protect_profile_sensitive_columns()`: defense-in-depth normalizacija
--    `role` na INSERT (nevalidno → 'buyer') i UPDATE (nevalidno → stara
--    vrednost) putanji. Zaštita `is_admin`/`is_verified`/`id`/`created_at`
--    ostaje nepromenjena (verzija iz 20260929110000).
--
-- NAPOMENA: `role` je UI mod (kupac/prodavac), ne privilegija — promena
-- vrednosti 'buyer' <-> 'seller' od strane vlasnika profila je legitimna
-- i ostaje dozvoljena. Admin status čuva zaštićena kolona `is_admin`.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. handle_new_user(): normalizacija role iz signup/OAuth metapodataka
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (
    id, email, display_name, phone, city, role, farm_name, location, is_guest, profile_image_url
  )
  VALUES (
    NEW.id,
    NEW.email,
    COALESCE(
      NEW.raw_user_meta_data->>'display_name',
      NEW.raw_user_meta_data->>'full_name',
      NEW.raw_user_meta_data->>'name'
    ),
    NEW.raw_user_meta_data->>'phone',
    NEW.raw_user_meta_data->>'city',
    -- Normalizacija: samo 'buyer'/'seller' prolazi iz metapodataka;
    -- nevalidna ili nepoznata vrednost se tiho mapira na 'buyer' umesto
    -- da obori CHECK constraint i time celu registraciju.
    CASE
      WHEN NEW.raw_user_meta_data->>'role' IN ('buyer', 'seller')
        THEN NEW.raw_user_meta_data->>'role'
      ELSE 'buyer'
    END,
    NEW.raw_user_meta_data->>'farm_name',
    NEW.raw_user_meta_data->>'location',
    COALESCE((NEW.raw_app_meta_data->>'is_anonymous')::boolean, false),
    COALESCE(
      NEW.raw_user_meta_data->>'avatar_url',
      NEW.raw_user_meta_data->>'picture'
    )
  )
  ON CONFLICT (id) DO UPDATE SET
    email = EXCLUDED.email,
    display_name = COALESCE(profiles.display_name, EXCLUDED.display_name),
    phone = COALESCE(profiles.phone, EXCLUDED.phone),
    city = COALESCE(profiles.city, EXCLUDED.city),
    role = profiles.role,
    farm_name = COALESCE(profiles.farm_name, EXCLUDED.farm_name),
    location = COALESCE(profiles.location, EXCLUDED.location),
    profile_image_url = COALESCE(profiles.profile_image_url, EXCLUDED.profile_image_url),
    updated_at = NOW();
  RETURN NEW;
END;
$$;

-- Trigger `on_auth_user_created` već postoji (20260922180000) i vezuje se na
-- ime funkcije — CREATE OR REPLACE automatski menja telo, pa ga ne diramo.

-- ----------------------------------------------------------------------------
-- 2. protect_profile_sensitive_columns(): defense-in-depth normalizacija role
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.protect_profile_sensitive_columns()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_is_caller_admin BOOLEAN := public.is_admin_or_service_role();
BEGIN
  IF TG_OP = 'INSERT' THEN
    -- Običan korisnik ne sme sam sebi postaviti is_admin niti is_verified pri registraciji
    IF NOT v_is_caller_admin THEN
      NEW.is_admin := false;
      NEW.is_verified := false;
    ELSE
      NEW.is_admin := COALESCE(NEW.is_admin, false);
      NEW.is_verified := COALESCE(NEW.is_verified, false);
    END IF;

    -- Normalizacija role: nevalidna vrednost postaje 'buyer' (CHECK constraint
    -- je poslednja linija odbrane, ali ovde greška ne putuje do klijenta).
    IF NEW.role IS NULL OR NEW.role NOT IN ('buyer', 'seller') THEN
      NEW.role := 'buyer';
    END IF;

    NEW.created_at := COALESCE(NEW.created_at, now());
    NEW.updated_at := COALESCE(NEW.updated_at, now());
    RETURN NEW;
  END IF;


  IF TG_OP = 'UPDATE' THEN
    -- ID i created_at su strogo nepromenjivi
    NEW.id := OLD.id;
    NEW.created_at := OLD.created_at;
    NEW.updated_at := now();

    -- Zaštita kolone is_admin: samo administrator sme menjati admin status
    IF NEW.is_admin IS DISTINCT FROM OLD.is_admin THEN
      IF NOT v_is_caller_admin THEN
        RAISE EXCEPTION USING
          ERRCODE = '42501',
          MESSAGE = 'Nemate administratorska ovlašćenja za promenu admin statusa.';
      END IF;
    END IF;

    -- Zaštita kolone is_verified: samo administrator sme verifikovati prodavca
    IF NEW.is_verified IS DISTINCT FROM OLD.is_verified THEN
      IF NOT v_is_caller_admin THEN
        RAISE EXCEPTION USING
          ERRCODE = '42501',
          MESSAGE = 'Nemate administratorska ovlašćenja za promenu statusa verifikacije.';
      END IF;
    END IF;

    -- Normalizacija role pri UPDATE: nevalidna vrednost zadržava postojeću.
    -- Legitimna promena 'buyer' <-> 'seller' (UI mod) prolazi nepromenjena.
    IF NEW.role IS NULL OR NEW.role NOT IN ('buyer', 'seller') THEN
      NEW.role := OLD.role;
    END IF;

    RETURN NEW;
  END IF;

  RETURN NEW;
END;
$$;
