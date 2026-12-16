-- ============================================================================
-- ACT LIKE IT — Server-Side Founder Session Authentication & Admin RPC Lockdown
-- Migration: 20261216000001_founder_session_auth_lockdown.sql
--
-- 100% Idempotent · Zero Plaintext Credentials · Brute-Force Throttled
-- Locks down ALL 6 privileged `founder_*` SECURITY DEFINER RPCs behind
-- cryptographically random, 24-hour expiring, server-validated session tokens.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ----------------------------------------------------------------------------
-- STAGE 1: Private Founder Session & Brute-Force Throttle Tables (DENY-ALL RLS)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.founder_admin_sessions (
  token_hash text PRIMARY KEY,
  username text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  revoked boolean NOT NULL DEFAULT false
);

ALTER TABLE public.founder_admin_sessions
  ADD COLUMN IF NOT EXISTS token_hash text,
  ADD COLUMN IF NOT EXISTS username text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS expires_at timestamptz NOT NULL DEFAULT (now() + interval '24 hours'),
  ADD COLUMN IF NOT EXISTS revoked boolean NOT NULL DEFAULT false;

CREATE INDEX IF NOT EXISTS idx_founder_admin_sessions_expires_at
  ON public.founder_admin_sessions (expires_at);

ALTER TABLE public.founder_admin_sessions ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.founder_admin_sessions FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS founder_admin_sessions_deny_all ON public.founder_admin_sessions;
CREATE POLICY founder_admin_sessions_deny_all
  ON public.founder_admin_sessions
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

CREATE TABLE IF NOT EXISTS public.founder_login_attempts (
  id bigserial PRIMARY KEY,
  username text NOT NULL,
  attempted_at timestamptz NOT NULL DEFAULT now(),
  succeeded boolean NOT NULL DEFAULT false
);

ALTER TABLE public.founder_login_attempts
  ADD COLUMN IF NOT EXISTS username text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS attempted_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS succeeded boolean NOT NULL DEFAULT false;

CREATE INDEX IF NOT EXISTS idx_founder_login_attempts_user_time
  ON public.founder_login_attempts (username, attempted_at DESC);

ALTER TABLE public.founder_login_attempts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.founder_login_attempts FROM PUBLIC, anon, authenticated;

DO $$
BEGIN
  IF to_regclass('public.founder_login_attempts_id_seq') IS NOT NULL THEN
    REVOKE ALL ON SEQUENCE public.founder_login_attempts_id_seq FROM PUBLIC, anon, authenticated;
  END IF;
END $$;

DROP POLICY IF EXISTS founder_login_attempts_deny_all ON public.founder_login_attempts;
CREATE POLICY founder_login_attempts_deny_all
  ON public.founder_login_attempts
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

-- Ensure founder_admin_audit_log & redeem_codes columns exist and stay locked down
CREATE TABLE IF NOT EXISTS public.founder_admin_audit_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  action_type text NOT NULL,
  target_profile_id text NOT NULL,
  actor_handle text NOT NULL DEFAULT 'founder88',
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.founder_admin_audit_log
  ADD COLUMN IF NOT EXISTS action_type text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS target_profile_id text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS actor_handle text NOT NULL DEFAULT 'founder88',
  ADD COLUMN IF NOT EXISTS details jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE public.founder_admin_audit_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.founder_admin_audit_log FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS founder_admin_audit_log_deny_all ON public.founder_admin_audit_log;
CREATE POLICY founder_admin_audit_log_deny_all
  ON public.founder_admin_audit_log
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

DO $$
BEGIN
  IF to_regclass('public.redeem_codes') IS NOT NULL THEN
    ALTER TABLE public.redeem_codes
      ADD COLUMN IF NOT EXISTS code text,
      ADD COLUMN IF NOT EXISTS code_hash text,
      ADD COLUMN IF NOT EXISTS reward_type text,
      ADD COLUMN IF NOT EXISTS max_uses integer NOT NULL DEFAULT 1,
      ADD COLUMN IF NOT EXISTS created_by text NOT NULL DEFAULT 'founder',
      ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT true;
  END IF;
END $$;

-- ----------------------------------------------------------------------------
-- STAGE 2: Private Internal Session Assertion Helper (NEVER Directly Callable)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._assert_valid_founder_session(
  p_session_token text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_raw text := trim(coalesce(p_session_token, ''));
  v_token_hash text;
  v_username text;
BEGIN
  IF char_length(v_raw) < 32 THEN
    RAISE EXCEPTION 'UNAUTHORIZED_FOUNDER_SESSION' USING ERRCODE = '42501';
  END IF;

  v_token_hash := encode(digest(v_raw, 'sha256'), 'hex');

  SELECT s.username
    INTO v_username
    FROM public.founder_admin_sessions s
   WHERE s.token_hash = v_token_hash
     AND s.revoked = false
     AND s.expires_at > now()
   LIMIT 1;

  IF NOT FOUND OR v_username IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED_FOUNDER_SESSION' USING ERRCODE = '42501';
  END IF;

  RETURN v_username;
END;
$$;

REVOKE ALL ON FUNCTION public._assert_valid_founder_session(text) FROM PUBLIC, anon, authenticated;

-- ----------------------------------------------------------------------------
-- STAGE 3: Public Founder Login & Session Revocation RPCs
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.verify_founder_login(
  p_username text,
  p_password text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_salt constant text := 'act_like_it_founder_v1_salt_2026';
  v_founder88_digest constant text := '04f984bbb4074976e09b991e19952defc3adbd50eccde4bc5e202ab18550d665';
  v_admin88_digest constant text := '64ee487b248fbfc35a0e384fc6ba373be3e2e6f2fc8e11e46d6a283b7237f44d';
  v_user text := lower(regexp_replace(trim(coalesce(p_username, '')), '^@+', ''));
  v_pass text := trim(coalesce(p_password, ''));
  v_recent_failures integer := 0;
  v_candidate_hash text;
  v_is_valid boolean := false;
  v_raw_token text;
  v_token_hash text;
  v_expires_at timestamptz := now() + interval '24 hours';
BEGIN
  IF char_length(v_user) = 0 OR char_length(v_pass) = 0 THEN
    RETURN jsonb_build_object(
      'ok', false,
      'error', 'INVALID_CREDENTIALS'
    );
  END IF;

  -- Brute-force protection: max 5 failed attempts per 15 minutes per handle
  SELECT count(*)
    INTO v_recent_failures
    FROM public.founder_login_attempts
   WHERE username = v_user
     AND succeeded = false
     AND attempted_at > now() - interval '15 minutes';

  IF v_recent_failures >= 5 THEN
    RETURN jsonb_build_object(
      'ok', false,
      'error', 'TOO_MANY_ATTEMPTS',
      'retry_after_minutes', 15
    );
  END IF;

  v_candidate_hash := encode(digest(v_salt || ':' || v_user || ':' || v_pass, 'sha256'), 'hex');

  IF v_user = 'founder88' AND v_candidate_hash = v_founder88_digest THEN
    v_is_valid := true;
  ELSIF v_user = 'admin88' AND v_candidate_hash = v_admin88_digest THEN
    v_is_valid := true;
  END IF;

  IF NOT v_is_valid THEN
    INSERT INTO public.founder_login_attempts (username, attempted_at, succeeded)
    VALUES (v_user, now(), false);

    RETURN jsonb_build_object(
      'ok', false,
      'error', 'INVALID_CREDENTIALS'
    );
  END IF;

  INSERT INTO public.founder_login_attempts (username, attempted_at, succeeded)
  VALUES (v_user, now(), true);

  -- Opportunistic hygiene: purge stale expired sessions & old throttle rows
  DELETE FROM public.founder_admin_sessions
   WHERE expires_at < now() - interval '7 days';

  DELETE FROM public.founder_login_attempts
   WHERE attempted_at < now() - interval '7 days';

  v_raw_token := encode(gen_random_bytes(32), 'hex');
  v_token_hash := encode(digest(v_raw_token, 'sha256'), 'hex');

  INSERT INTO public.founder_admin_sessions (
    token_hash,
    username,
    created_at,
    expires_at,
    revoked
  )
  VALUES (
    v_token_hash,
    v_user,
    now(),
    v_expires_at,
    false
  );

  RETURN jsonb_build_object(
    'ok', true,
    'username', v_user,
    'session_token', v_raw_token,
    'expires_at', v_expires_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.verify_founder_login(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.verify_founder_login(text, text) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.revoke_founder_session(
  p_session_token text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_raw text := trim(coalesce(p_session_token, ''));
  v_token_hash text;
BEGIN
  IF char_length(v_raw) >= 32 THEN
    v_token_hash := encode(digest(v_raw, 'sha256'), 'hex');
    UPDATE public.founder_admin_sessions
       SET revoked = true
     WHERE token_hash = v_token_hash;
  END IF;

  RETURN jsonb_build_object('ok', true);
END;
$$;

REVOKE ALL ON FUNCTION public.revoke_founder_session(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.revoke_founder_session(text) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- STAGE 4: Drop Legacy Unauthenticated Signatures of All 6 `founder_*` RPCs
-- ----------------------------------------------------------------------------
DROP FUNCTION IF EXISTS public.founder_force_signout_user(text);
DROP FUNCTION IF EXISTS public.founder_delete_user_data(text);
DROP FUNCTION IF EXISTS public.founder_list_vip_tester_slots();
DROP FUNCTION IF EXISTS public.founder_upsert_vip_tester_slot(integer, text, text, text, boolean);
DROP FUNCTION IF EXISTS public.founder_generate_promo_codes(text, integer);
DROP FUNCTION IF EXISTS public.founder_list_paywall_intent_logs(integer);

-- ----------------------------------------------------------------------------
-- STAGE 5: Recreate All 6 `founder_*` RPCs Protected by `_assert_valid_founder_session`
-- ----------------------------------------------------------------------------

-- 5.1 founder_force_signout_user
CREATE OR REPLACE FUNCTION public.founder_force_signout_user(
  p_session_token text,
  target_profile_id text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_actor text;
  v_target text := trim(coalesce(target_profile_id, ''));
  v_profiles_updated integer := 0;
  v_lobby_rows_removed integer := 0;
  v_now timestamptz := now();
BEGIN
  v_actor := public._assert_valid_founder_session(p_session_token);

  IF char_length(v_target) = 0 THEN
    RETURN jsonb_build_object(
      'success', false,
      'error', 'target_profile_id is required'
    );
  END IF;

  IF lower(v_target) IN ('founder88', 'admin88') THEN
    RETURN jsonb_build_object(
      'success', false,
      'error', 'Cannot force sign-out Founder Tech-Staff account'
    );
  END IF;

  UPDATE public.profiles
     SET force_logout_at = v_now,
         updated_at = v_now
   WHERE id::text = v_target
     AND lower(coalesce(username, '')) NOT IN ('founder88', 'admin88');
  GET DIAGNOSTICS v_profiles_updated = ROW_COUNT;

  DELETE FROM public.lobby_players
   WHERE user_id::text = v_target;
  GET DIAGNOSTICS v_lobby_rows_removed = ROW_COUNT;

  INSERT INTO public.founder_admin_audit_log (
    action_type,
    target_profile_id,
    actor_handle,
    details,
    created_at
  )
  VALUES (
    'force_signout_user',
    v_target,
    v_actor,
    jsonb_build_object(
      'profiles_updated', v_profiles_updated,
      'lobby_rows_removed', v_lobby_rows_removed,
      'force_logout_at', v_now
    ),
    v_now
  );

  RETURN jsonb_build_object(
    'success', true,
    'target_profile_id', v_target,
    'force_logout_at', v_now,
    'profiles_updated', v_profiles_updated,
    'lobby_rows_removed', v_lobby_rows_removed
  );
END;
$$;

REVOKE ALL ON FUNCTION public.founder_force_signout_user(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_force_signout_user(text, text) TO anon, authenticated;

-- 5.2 founder_delete_user_data
CREATE OR REPLACE FUNCTION public.founder_delete_user_data(
  p_session_token text,
  target_profile_id text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_actor text;
  v_target text := trim(coalesce(target_profile_id, ''));
  v_username text := '';
  v_email text := '';
  v_deleted_lobby_players integer := 0;
  v_deleted_match_history integer := 0;
  v_deleted_qa_feedback integer := 0;
  v_deleted_nda integer := 0;
  v_deleted_profiles integer := 0;
  v_now timestamptz := now();
BEGIN
  v_actor := public._assert_valid_founder_session(p_session_token);

  IF char_length(v_target) = 0 THEN
    RETURN jsonb_build_object(
      'success', false,
      'error', 'target_profile_id is required'
    );
  END IF;

  SELECT coalesce(username, ''), coalesce(email, '')
    INTO v_username, v_email
    FROM public.profiles
   WHERE id::text = v_target
   LIMIT 1;

  IF lower(v_username) IN ('founder88', 'admin88') OR lower(v_target) IN ('founder88', 'admin88') THEN
    RETURN jsonb_build_object(
      'success', false,
      'error', 'Cannot delete Founder Tech-Staff account'
    );
  END IF;

  DELETE FROM public.lobby_players
   WHERE user_id::text = v_target;
  GET DIAGNOSTICS v_deleted_lobby_players = ROW_COUNT;

  DELETE FROM public.match_history
   WHERE player_id::text = v_target;
  GET DIAGNOSTICS v_deleted_match_history = ROW_COUNT;

  IF char_length(v_username) > 0 THEN
    DELETE FROM public.qa_feedback
     WHERE lower(coalesce(tester_handle, '')) IN (
       lower(v_username),
       '@' || lower(v_username)
     );
    GET DIAGNOSTICS v_deleted_qa_feedback = ROW_COUNT;
  END IF;

  IF char_length(v_email) > 0 OR char_length(v_username) > 0 THEN
    DELETE FROM public.nda_tester_approvals
     WHERE (char_length(v_email) > 0 AND lower(coalesce(email, '')) = lower(v_email))
        OR (char_length(v_username) > 0 AND lower(coalesce(full_legal_name, '')) = lower(v_username));
    GET DIAGNOSTICS v_deleted_nda = ROW_COUNT;
  END IF;

  DELETE FROM public.profiles
   WHERE id::text = v_target;
  GET DIAGNOSTICS v_deleted_profiles = ROW_COUNT;

  INSERT INTO public.founder_admin_audit_log (
    action_type,
    target_profile_id,
    actor_handle,
    details,
    created_at
  )
  VALUES (
    'delete_user_data',
    v_target,
    v_actor,
    jsonb_build_object(
      'username', v_username,
      'deleted_lobby_players', v_deleted_lobby_players,
      'deleted_match_history', v_deleted_match_history,
      'deleted_qa_feedback', v_deleted_qa_feedback,
      'deleted_nda_approvals', v_deleted_nda,
      'deleted_profiles', v_deleted_profiles
    ),
    v_now
  );

  RETURN jsonb_build_object(
    'success', true,
    'target_profile_id', v_target,
    'deleted_lobby_players', v_deleted_lobby_players,
    'deleted_match_history', v_deleted_match_history,
    'deleted_qa_feedback', v_deleted_qa_feedback,
    'deleted_nda_approvals', v_deleted_nda,
    'deleted_profiles', v_deleted_profiles
  );
END;
$$;

REVOKE ALL ON FUNCTION public.founder_delete_user_data(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_delete_user_data(text, text) TO anon, authenticated;

-- 5.3 founder_list_vip_tester_slots
CREATE OR REPLACE FUNCTION public.founder_list_vip_tester_slots(
  p_session_token text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_slots jsonb;
BEGIN
  PERFORM public._assert_valid_founder_session(p_session_token);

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

REVOKE ALL ON FUNCTION public.founder_list_vip_tester_slots(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_list_vip_tester_slots(text) TO anon, authenticated;

-- 5.4 founder_upsert_vip_tester_slot
CREATE OR REPLACE FUNCTION public.founder_upsert_vip_tester_slot(
  p_session_token text,
  p_slot_number integer,
  p_username text DEFAULT NULL,
  p_password text DEFAULT NULL,
  p_display_label text DEFAULT NULL,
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
  PERFORM public._assert_valid_founder_session(p_session_token);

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

REVOKE ALL ON FUNCTION public.founder_upsert_vip_tester_slot(text, integer, text, text, text, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_upsert_vip_tester_slot(text, integer, text, text, text, boolean) TO anon, authenticated;

-- 5.5 founder_generate_promo_codes
CREATE OR REPLACE FUNCTION public.founder_generate_promo_codes(
  p_session_token text,
  p_reward_type text,
  p_count integer DEFAULT 1
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_actor text;
  v_type text := lower(trim(coalesce(p_reward_type, 'vip_30d')));
  v_count integer := greatest(1, least(coalesce(p_count, 1), 25));
  v_prefix text;
  v_code text;
  v_codes text[] := '{}'::text[];
  v_i integer;
BEGIN
  v_actor := public._assert_valid_founder_session(p_session_token);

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
      code_hash,
      reward_type,
      max_uses,
      created_by,
      is_active
    ) VALUES (
      v_code,
      encode(digest(v_code, 'sha256'), 'hex'),
      v_type,
      1,
      v_actor,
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

REVOKE ALL ON FUNCTION public.founder_generate_promo_codes(text, text, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_generate_promo_codes(text, text, integer) TO anon, authenticated;

-- 5.6 founder_list_paywall_intent_logs
CREATE OR REPLACE FUNCTION public.founder_list_paywall_intent_logs(
  p_session_token text,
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
  PERFORM public._assert_valid_founder_session(p_session_token);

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

REVOKE ALL ON FUNCTION public.founder_list_paywall_intent_logs(text, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_list_paywall_intent_logs(text, integer) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- STAGE 6: Refresh PostgREST Schema Cache
-- ----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA public TO anon, authenticated;
NOTIFY pgrst, 'reload schema';
