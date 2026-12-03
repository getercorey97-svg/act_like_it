-- ============================================================================
-- ACT LIKE IT — Founder Admin Actions (Force Sign-Out & Delete User Data)
--               + Persistent Voice Baseline Column
-- Migration: 20261202000001_founder_admin_actions_and_voice_baseline.sql
-- 100% Idempotent · Safe on repeated runs · Explicit Data API GRANTs
-- ============================================================================

-- 1. Ensure additive columns on public.profiles
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS force_logout_at timestamptz,
  ADD COLUMN IF NOT EXISTS voice_baseline jsonb;

CREATE INDEX IF NOT EXISTS idx_profiles_force_logout_at
  ON public.profiles(force_logout_at)
  WHERE force_logout_at IS NOT NULL;

-- 2. Founder Admin Audit Log (records Force Sign-Out & Delete User Data actions)
CREATE TABLE IF NOT EXISTS public.founder_admin_audit_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  action_type text NOT NULL,
  target_profile_id text NOT NULL,
  actor_handle text NOT NULL DEFAULT 'founder88',
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_founder_admin_audit_log_created_at
  ON public.founder_admin_audit_log(created_at DESC);

ALTER TABLE public.founder_admin_audit_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS founder_admin_audit_log_deny_all ON public.founder_admin_audit_log;
CREATE POLICY founder_admin_audit_log_deny_all
  ON public.founder_admin_audit_log
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

-- 3. SECURITY DEFINER RPC: founder_force_signout_user(target_profile_id text)
--    Sets profiles.force_logout_at = now(), evicts active lobby_players rows,
--    and writes a tamper-proof audit entry.
CREATE OR REPLACE FUNCTION public.founder_force_signout_user(
  target_profile_id text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_target text := trim(coalesce(target_profile_id, ''));
  v_profiles_updated integer := 0;
  v_lobby_rows_removed integer := 0;
  v_now timestamptz := now();
BEGIN
  IF char_length(v_target) = 0 THEN
    RETURN jsonb_build_object(
      'success', false,
      'error', 'target_profile_id is required'
    );
  END IF;

  -- Prevent accidental self-eviction of Founder handle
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
    'founder88',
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

REVOKE ALL ON FUNCTION public.founder_force_signout_user(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_force_signout_user(text) TO anon, authenticated;

-- 4. SECURITY DEFINER RPC: founder_delete_user_data(target_profile_id text)
--    Cleanly deletes rows across lobby_players, match_history, qa_feedback,
--    nda_tester_approvals, and profiles without FK violations, and logs an audit entry.
CREATE OR REPLACE FUNCTION public.founder_delete_user_data(
  target_profile_id text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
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
    'founder88',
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

REVOKE ALL ON FUNCTION public.founder_delete_user_data(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.founder_delete_user_data(text) TO anon, authenticated;

-- 5. Explicit table & schema GRANTs for Data API consistency
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.profiles TO anon, authenticated;
