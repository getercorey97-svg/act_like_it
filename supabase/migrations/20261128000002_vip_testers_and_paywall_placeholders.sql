-- ============================================================================
-- ACT LIKE IT™ — 12 Hidden VIP Tester Credentials, Promo Redemption Codes,
-- Profile Entitlement Columns, & Pre-Launch Paywall Intent Logs
-- ============================================================================
-- Migration: 20261128000002_vip_testers_and_paywall_placeholders.sql
-- Security Architecture:
--   * ZERO usernames or passwords are stored in this migration or repository.
--   * Password hashes use pgcrypto bcrypt (`gen_salt('bf', 10)`).
--   * `public.vip_tester_credentials` and `public.redeem_codes` enforce strict
--     DENY-ALL RLS + REVOKE ALL from PUBLIC, anon, and authenticated.
--   * All credential checks, promo redemptions, and founder slot management
--     run strictly through `SECURITY DEFINER` RPCs with locked `search_path`.
--   * Explicit Oct 30, 2026 PostgreSQL GRANT compliance included.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ----------------------------------------------------------------------------
-- 1. PRIVATE TABLE: 12 Hidden VIP Tester Credentials (ZERO direct table access)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.vip_tester_credentials (
  slot_number integer PRIMARY KEY CHECK (slot_number BETWEEN 1 AND 12),
  username text UNIQUE NOT NULL,
  password_hash text NOT NULL,
  display_label text NOT NULL DEFAULT 'VIP Tester',
  bypass_paywalls boolean NOT NULL DEFAULT true,
  is_active boolean NOT NULL DEFAULT true,
  last_login_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.vip_tester_credentials ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.vip_tester_credentials FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS vip_tester_credentials_deny_all ON public.vip_tester_credentials;
CREATE POLICY vip_tester_credentials_deny_all
  ON public.vip_tester_credentials
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

-- ----------------------------------------------------------------------------
-- 2. ADDITIVE ENTITLEMENT COLUMNS ON public.profiles
-- ----------------------------------------------------------------------------
DO $$
BEGIN
  IF to_regclass('public.profiles') IS NOT NULL THEN
    ALTER TABLE public.profiles
      ADD COLUMN IF NOT EXISTS vip_active boolean NOT NULL DEFAULT false,
      ADD COLUMN IF NOT EXISTS vip_plan_type text NOT NULL DEFAULT 'free',
      ADD COLUMN IF NOT EXISTS lifetime_pass boolean NOT NULL DEFAULT false,
      ADD COLUMN IF NOT EXISTS watermark_free boolean NOT NULL DEFAULT false,
      ADD COLUMN IF NOT EXISTS unlocked_packs text[] NOT NULL DEFAULT '{}'::text[],
      ADD COLUMN IF NOT EXISTS is_vip_tester boolean NOT NULL DEFAULT false;
  END IF;
END $$;

-- ----------------------------------------------------------------------------
-- 3. PRIVATE TABLE: Supporter & VIP Promo Redemption Codes (DENY-ALL RLS)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.redeem_codes (
  code text PRIMARY KEY,
  reward_type text NOT NULL CHECK (
    reward_type IN (
      'vip_30d',
      'vip_365d',
      'lifetime',
      'tokens_50',
      'vault_all',
      'watermark_pro'
    )
  ),
  max_uses integer NOT NULL DEFAULT 1 CHECK (max_uses >= 1),
  times_used integer NOT NULL DEFAULT 0 CHECK (times_used >= 0),
  expires_at timestamptz,
  created_by text NOT NULL DEFAULT 'founder',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.redeem_codes ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.redeem_codes FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS redeem_codes_deny_all ON public.redeem_codes;
CREATE POLICY redeem_codes_deny_all
  ON public.redeem_codes
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

-- ----------------------------------------------------------------------------
-- 4. TELEMETRY TABLE: Pre-Launch Paywall Intent Logs
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.paywall_intent_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id text NOT NULL DEFAULT 'anonymous',
  product_id text NOT NULL,
  surface text NOT NULL,
  platform text NOT NULL DEFAULT 'unknown',
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_paywall_intent_logs_created_at
  ON public.paywall_intent_logs (created_at DESC);

ALTER TABLE public.paywall_intent_logs ENABLE ROW LEVEL SECURITY;

GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT INSERT ON TABLE public.paywall_intent_logs TO anon, authenticated;
GRANT SELECT ON TABLE public.paywall_intent_logs TO authenticated;

DROP POLICY IF EXISTS paywall_intent_logs_insert_any ON public.paywall_intent_logs;
CREATE POLICY paywall_intent_logs_insert_any
  ON public.paywall_intent_logs
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (
    char_length(trim(coalesce(product_id, ''))) > 0
    AND char_length(trim(coalesce(surface, ''))) > 0
  );

DROP POLICY IF EXISTS paywall_intent_logs_select_auth ON public.paywall_intent_logs;
CREATE POLICY paywall_intent_logs_select_auth
  ON public.paywall_intent_logs
  FOR SELECT
  TO authenticated
  USING (true);

-- ----------------------------------------------------------------------------
-- 5. SECURITY DEFINER RPC: Verify Hidden VIP Tester Login (bcrypt)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.verify_vip_tester_login(
  p_username text,
  p_password text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_user text := lower(trim(coalesce(p_username, '')));
  v_pass text := coalesce(p_password, '');
  v_rec public.vip_tester_credentials%ROWTYPE;
BEGIN
  IF char_length(v_user) < 2 OR char_length(v_pass) < 4 THEN
    RETURN jsonb_build_object('valid', false);
  END IF;

  SELECT *
    INTO v_rec
    FROM public.vip_tester_credentials
   WHERE lower(trim(username)) = v_user
     AND is_active = true
   LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('valid', false);
  END IF;

  IF v_rec.password_hash IS NULL OR v_rec.password_hash <> crypt(v_pass, v_rec.password_hash) THEN
    RETURN jsonb_build_object('valid', false);
  END IF;

  UPDATE public.vip_tester_credentials
     SET last_login_at = now(),
         updated_at = now()
   WHERE slot_number = v_rec.slot_number;

  RETURN jsonb_build_object(
    'valid', true,
    'slot_number', v_rec.slot_number,
    'username', v_rec.username,
    'display_label', v_rec.display_label,
    'bypass_paywalls', v_rec.bypass_paywalls,
    'ai_tokens', 999999
  );
END;
$$;

REVOKE ALL ON FUNCTION public.verify_vip_tester_login(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.verify_vip_tester_login(text, text) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 6. SECURITY DEFINER RPC: Boot Re-Verification of VIP Tester Slot Status
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.check_vip_tester_slot_status(
  p_slot_number integer,
  p_username text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_user text := lower(trim(coalesce(p_username, '')));
  v_rec public.vip_tester_credentials%ROWTYPE;
BEGIN
  IF p_slot_number IS NULL OR p_slot_number < 1 OR p_slot_number > 12 OR char_length(v_user) < 2 THEN
    RETURN jsonb_build_object('active', false, 'bypass_paywalls', false);
  END IF;

  SELECT *
    INTO v_rec
    FROM public.vip_tester_credentials
   WHERE slot_number = p_slot_number
     AND lower(trim(username)) = v_user
   LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('active', false, 'bypass_paywalls', false);
  END IF;

  RETURN jsonb_build_object(
    'active', v_rec.is_active,
    'bypass_paywalls', (v_rec.is_active AND v_rec.bypass_paywalls),
    'display_label', v_rec.display_label
  );
END;
$$;

REVOKE ALL ON FUNCTION public.check_vip_tester_slot_status(integer, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.check_vip_tester_slot_status(integer, text) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 7. SECURITY DEFINER RPC: Founder List VIP Tester Slots (NEVER returns hashes)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.founder_list_vip_tester_slots()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_slots jsonb;
BEGIN
  SELECT coalesce(
    jsonb_agg(
      jsonb_build_object(
        'slot_number', gs.slot_num,
        'configured', (c.slot_number IS NOT NULL),
        'display_label', coalesce(c.display_label, 'Unassigned Slot #' || gs.slot_num),
        'is_active', coalesce(c.is_active, false),
        'bypass_paywalls', coalesce(c.bypass_paywalls, true),
        'last_login_at', c.last_login_at
      )
      ORDER BY gs.slot_num
    ),
    '[]'::jsonb
  )
    INTO v_slots
    FROM generate_series(1, 12) AS gs(slot_num)
    LEFT JOIN public.vip_tester_credentials c
      ON c.slot_number = gs.slot_num;

  RETURN jsonb_build_object('slots', v_slots);
END;
$$;

REVOKE ALL ON FUNCTION public.founder_list_vip_tester_slots() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_list_vip_tester_slots() TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 8. SECURITY DEFINER RPC: Founder Upsert / Rotate VIP Tester Slot (1..12)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.founder_upsert_vip_tester_slot(
  p_slot_number integer,
  p_username text,
  p_password text,
  p_display_label text,
  p_is_active boolean DEFAULT true
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_user text := lower(trim(coalesce(p_username, '')));
  v_pass text := trim(coalesce(p_password, ''));
  v_label text := trim(coalesce(p_display_label, ''));
  v_existing public.vip_tester_credentials%ROWTYPE;
BEGIN
  IF p_slot_number IS NULL OR p_slot_number < 1 OR p_slot_number > 12 THEN
    RETURN jsonb_build_object('success', false, 'error', 'Slot number must be between 1 and 12.');
  END IF;

  IF char_length(v_label) = 0 THEN
    v_label := 'VIP Tester #' || p_slot_number;
  END IF;

  SELECT *
    INTO v_existing
    FROM public.vip_tester_credentials
   WHERE slot_number = p_slot_number;

  IF FOUND THEN
    UPDATE public.vip_tester_credentials
       SET username = CASE WHEN char_length(v_user) >= 3 THEN v_user ELSE username END,
           password_hash = CASE WHEN char_length(v_pass) >= 6 THEN crypt(v_pass, gen_salt('bf', 10)) ELSE password_hash END,
           display_label = v_label,
           is_active = coalesce(p_is_active, is_active),
           updated_at = now()
     WHERE slot_number = p_slot_number;
  ELSE
    IF char_length(v_user) < 3 THEN
      RETURN jsonb_build_object('success', false, 'error', 'Username must be at least 3 characters.');
    END IF;
    IF char_length(v_pass) < 6 THEN
      RETURN jsonb_build_object('success', false, 'error', 'Password must be at least 6 characters.');
    END IF;

    INSERT INTO public.vip_tester_credentials (
      slot_number,
      username,
      password_hash,
      display_label,
      bypass_paywalls,
      is_active
    ) VALUES (
      p_slot_number,
      v_user,
      crypt(v_pass, gen_salt('bf', 10)),
      v_label,
      true,
      coalesce(p_is_active, true)
    );
  END IF;

  RETURN jsonb_build_object(
    'success', true,
    'slot_number', p_slot_number,
    'display_label', v_label,
    'is_active', coalesce(p_is_active, true),
    'bypass_paywalls', true
  );
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('success', false, 'error', 'Username is already assigned to another VIP slot.');
END;
$$;

REVOKE ALL ON FUNCTION public.founder_upsert_vip_tester_slot(integer, text, text, text, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_upsert_vip_tester_slot(integer, text, text, text, boolean) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 9. SECURITY DEFINER RPC: Redeem Supporter / VIP Promo Code
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.redeem_supporter_code(
  p_user_id text,
  p_code text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_code text := upper(trim(coalesce(p_code, '')));
  v_rec public.redeem_codes%ROWTYPE;
  v_user_uuid uuid;
  v_is_uuid boolean := false;
BEGIN
  IF char_length(v_code) < 4 THEN
    RETURN jsonb_build_object('success', false, 'error', 'Please enter a valid VIP or Promo code.');
  END IF;

  -- Atomically claim one redemption use (row-locked)
  UPDATE public.redeem_codes
     SET times_used = times_used + 1
   WHERE upper(trim(code)) = v_code
     AND is_active = true
     AND times_used < max_uses
     AND (expires_at IS NULL OR expires_at > now())
   RETURNING * INTO v_rec;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'Invalid, expired, or already-used promo code.');
  END IF;

  IF p_user_id IS NOT NULL AND p_user_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
    v_user_uuid := p_user_id::uuid;
    v_is_uuid := true;
  END IF;

  IF v_is_uuid AND to_regclass('public.profiles') IS NOT NULL THEN
    IF v_rec.reward_type IN ('vip_30d', 'vip_365d') THEN
      UPDATE public.profiles
         SET vip_active = true,
             vip_plan_type = v_rec.reward_type,
             watermark_free = true,
             updated_at = now()
       WHERE id = v_user_uuid;
    ELSIF v_rec.reward_type = 'lifetime' THEN
      UPDATE public.profiles
         SET vip_active = true,
             vip_plan_type = 'lifetime',
             lifetime_pass = true,
             watermark_free = true,
             updated_at = now()
       WHERE id = v_user_uuid;
    ELSIF v_rec.reward_type = 'tokens_50' THEN
      UPDATE public.profiles
         SET ai_token_balance = coalesce(ai_token_balance, 0) + 50,
             updated_at = now()
       WHERE id = v_user_uuid;
    ELSIF v_rec.reward_type = 'vault_all' THEN
      UPDATE public.profiles
         SET unlocked_packs = array(
               SELECT DISTINCT x
               FROM unnest(coalesce(unlocked_packs, '{}'::text[]) || ARRAY['all_era_bundle', 'emmy_cult_bundle', 'vip_speakeasy_pass']) AS x
             ),
             updated_at = now()
       WHERE id = v_user_uuid;
    ELSIF v_rec.reward_type = 'watermark_pro' THEN
      UPDATE public.profiles
         SET watermark_free = true,
             unlocked_packs = array(
               SELECT DISTINCT x
               FROM unnest(coalesce(unlocked_packs, '{}'::text[]) || ARRAY['watermark_free_pro']) AS x
             ),
             updated_at = now()
       WHERE id = v_user_uuid;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'success', true,
    'code', v_rec.code,
    'reward_type', v_rec.reward_type,
    'times_used', v_rec.times_used,
    'max_uses', v_rec.max_uses
  );
END;
$$;

REVOKE ALL ON FUNCTION public.redeem_supporter_code(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.redeem_supporter_code(text, text) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 10. SECURITY DEFINER RPC: Founder Generate Promo Codes
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.founder_generate_promo_codes(
  p_reward_type text,
  p_count integer DEFAULT 1
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_type text := lower(trim(coalesce(p_reward_type, 'vip_30d')));
  v_count integer := greatest(1, least(coalesce(p_count, 1), 25));
  v_prefix text;
  v_code text;
  v_codes text[] := '{}'::text[];
  v_i integer;
BEGIN
  IF v_type NOT IN ('vip_30d', 'vip_365d', 'lifetime', 'tokens_50', 'vault_all', 'watermark_pro') THEN
    RETURN jsonb_build_object('success', false, 'error', 'Unsupported reward_type.');
  END IF;

  v_prefix := CASE v_type
    WHEN 'vip_30d' THEN 'VIP30'
    WHEN 'vip_365d' THEN 'VIPYR'
    WHEN 'lifetime' THEN 'MOGUL'
    WHEN 'tokens_50' THEN 'TKN50'
    WHEN 'vault_all' THEN 'VAULT'
    ELSE 'PRO4K'
  END;

  FOR v_i IN 1..v_count LOOP
    v_code := 'ALI-' || v_prefix || '-' || upper(encode(gen_random_bytes(3), 'hex'));
    INSERT INTO public.redeem_codes (
      code,
      reward_type,
      max_uses,
      created_by,
      is_active
    ) VALUES (
      v_code,
      v_type,
      1,
      'founder',
      true
    );
    v_codes := array_append(v_codes, v_code);
  END LOOP;

  RETURN jsonb_build_object(
    'success', true,
    'reward_type', v_type,
    'codes', to_jsonb(v_codes)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.founder_generate_promo_codes(text, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_generate_promo_codes(text, integer) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 11. SECURITY DEFINER RPC: Founder Read Recent Paywall Intent Logs
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.founder_list_paywall_intent_logs(
  p_limit integer DEFAULT 30
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_lim integer := greatest(1, least(coalesce(p_limit, 30), 100));
  v_logs jsonb;
BEGIN
  SELECT coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', l.id,
        'profile_id', l.profile_id,
        'product_id', l.product_id,
        'surface', l.surface,
        'platform', l.platform,
        'created_at', l.created_at
      )
      ORDER BY l.created_at DESC
    ),
    '[]'::jsonb
  )
    INTO v_logs
    FROM (
      SELECT *
        FROM public.paywall_intent_logs
       ORDER BY created_at DESC
       LIMIT v_lim
    ) l;

  RETURN jsonb_build_object('logs', v_logs);
END;
$$;

REVOKE ALL ON FUNCTION public.founder_list_paywall_intent_logs(integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_list_paywall_intent_logs(integer) TO anon, authenticated;

-- ============================================================================
-- PRIVATE SEEDING REFERENCE (RUN MANUALLY IN SUPABASE SQL EDITOR ONLY —
-- NEVER COMMIT REAL TESTER CREDENTIALS TO GITHUB):
--
-- SELECT public.founder_upsert_vip_tester_slot(
--   1, '<private_username_1>', '<private_password_1>', 'VIP Tester #1', true
-- );
-- ============================================================================
