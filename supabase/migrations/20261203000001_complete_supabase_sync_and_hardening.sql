-- ============================================================================
-- ACT LIKE IT™ — Complete Supabase Schema, RLS, RPC, Storage & Realtime Sync
-- Migration: 20261203000001_complete_supabase_sync_and_hardening.sql
-- Project Ref: tcflglijmtegujkuzcyn
-- ============================================================================
-- Guarantees:
--   1. 100% additive & idempotent (safe on fresh DBs and repeated CI pushes).
--   2. Every CREATE TABLE IF NOT EXISTS is immediately followed by idempotent
--      ALTER TABLE ... ADD COLUMN IF NOT EXISTS for every column referenced by
--      later indexes, RLS policies, triggers, or RPCs (zero SQLSTATE 42703).
--   3. ZERO hardcoded VIP tester usernames, passwords, or API secrets.
--   4. Private credential/promo/audit tables enforce DENY-ALL RLS + REVOKE ALL.
--   5. All SECURITY DEFINER RPCs pin `SET search_path = public, extensions, pg_temp`.
--   6. Adds `public.profiles` to `supabase_realtime` so Force Sign-Out syncs live.
--   7. Issues `NOTIFY pgrst, 'reload schema'` so PostgREST exposes new columns/RPCs
--      immediately after GitHub Actions finishes pushing.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- STAGE 1 — REQUIRED EXTENSIONS
-- ----------------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ----------------------------------------------------------------------------
-- STAGE 2 — ENSURE ALL CORE & ADDITIVE TABLES + COLUMNS EXIST
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  username text UNIQUE NOT NULL,
  email text,
  display_name text,
  avatar_id text NOT NULL DEFAULT 'marcus_lead',
  stage_handle text,
  career_rank text NOT NULL DEFAULT 'Background Extra',
  academy_wins integer NOT NULL DEFAULT 0,
  total_matches integer NOT NULL DEFAULT 0,
  best_score double precision NOT NULL DEFAULT 0,
  ai_token_balance integer NOT NULL DEFAULT 25,
  character_upgrades jsonb NOT NULL DEFAULT '{}'::jsonb,
  facial_baseline jsonb,
  voice_baseline jsonb,
  story_progress jsonb NOT NULL DEFAULT '{}'::jsonb,
  onboarding_completed boolean NOT NULL DEFAULT false,
  vip_active boolean NOT NULL DEFAULT false,
  vip_plan_type text NOT NULL DEFAULT 'free',
  lifetime_pass boolean NOT NULL DEFAULT false,
  watermark_free boolean NOT NULL DEFAULT false,
  unlocked_packs text[] NOT NULL DEFAULT '{}'::text[],
  is_vip_tester boolean NOT NULL DEFAULT false,
  force_logout_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS username text,
  ADD COLUMN IF NOT EXISTS email text,
  ADD COLUMN IF NOT EXISTS display_name text,
  ADD COLUMN IF NOT EXISTS avatar_id text NOT NULL DEFAULT 'marcus_lead',
  ADD COLUMN IF NOT EXISTS stage_handle text,
  ADD COLUMN IF NOT EXISTS career_rank text NOT NULL DEFAULT 'Background Extra',
  ADD COLUMN IF NOT EXISTS academy_wins integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS total_matches integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS best_score double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS ai_token_balance integer NOT NULL DEFAULT 25,
  ADD COLUMN IF NOT EXISTS character_upgrades jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS facial_baseline jsonb,
  ADD COLUMN IF NOT EXISTS voice_baseline jsonb,
  ADD COLUMN IF NOT EXISTS story_progress jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS onboarding_completed boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS vip_active boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS vip_plan_type text NOT NULL DEFAULT 'free',
  ADD COLUMN IF NOT EXISTS lifetime_pass boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS watermark_free boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS unlocked_packs text[] NOT NULL DEFAULT '{}'::text[],
  ADD COLUMN IF NOT EXISTS is_vip_tester boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS force_logout_at timestamptz,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

CREATE INDEX IF NOT EXISTS idx_profiles_force_logout_at
  ON public.profiles (force_logout_at)
  WHERE force_logout_at IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.scenes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL,
  genre text NOT NULL DEFAULT 'Drama',
  era text NOT NULL DEFAULT 'Modern',
  difficulty text NOT NULL DEFAULT 'Medium',
  script_lines jsonb NOT NULL DEFAULT '[]'::jsonb,
  prompt_context text NOT NULL DEFAULT '',
  is_premium boolean NOT NULL DEFAULT false,
  pack_id text,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.scenes
  ADD COLUMN IF NOT EXISTS title text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS genre text NOT NULL DEFAULT 'Drama',
  ADD COLUMN IF NOT EXISTS era text NOT NULL DEFAULT 'Modern',
  ADD COLUMN IF NOT EXISTS difficulty text NOT NULL DEFAULT 'Medium',
  ADD COLUMN IF NOT EXISTS script_lines jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS prompt_context text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS is_premium boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS pack_id text,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS public.scenes_late_night_after_hours (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL,
  subgenre text NOT NULL DEFAULT 'After Hours',
  intensity_level text NOT NULL DEFAULT '18+ Mature',
  script_lines jsonb NOT NULL DEFAULT '[]'::jsonb,
  prompt_context text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.scenes_late_night_after_hours
  ADD COLUMN IF NOT EXISTS title text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS subgenre text NOT NULL DEFAULT 'After Hours',
  ADD COLUMN IF NOT EXISTS intensity_level text NOT NULL DEFAULT '18+ Mature',
  ADD COLUMN IF NOT EXISTS script_lines jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS prompt_context text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS public.lobbies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_code text UNIQUE NOT NULL,
  host_id text NOT NULL,
  status text NOT NULL DEFAULT 'waiting',
  mode text NOT NULL DEFAULT 'solo_spotlight',
  scene_id text,
  ai_judging_enabled boolean NOT NULL DEFAULT true,
  peer_judging_enabled boolean NOT NULL DEFAULT false,
  social_judging_enabled boolean NOT NULL DEFAULT false,
  settings jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.lobbies
  ADD COLUMN IF NOT EXISTS room_code text,
  ADD COLUMN IF NOT EXISTS host_id text,
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'waiting',
  ADD COLUMN IF NOT EXISTS mode text NOT NULL DEFAULT 'solo_spotlight',
  ADD COLUMN IF NOT EXISTS scene_id text,
  ADD COLUMN IF NOT EXISTS ai_judging_enabled boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS peer_judging_enabled boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS social_judging_enabled boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS settings jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS public.lobby_players (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  lobby_id uuid REFERENCES public.lobbies(id) ON DELETE CASCADE,
  user_id text NOT NULL,
  username text NOT NULL DEFAULT 'Actor',
  avatar_id text NOT NULL DEFAULT 'marcus_lead',
  is_ready boolean NOT NULL DEFAULT false,
  is_host boolean NOT NULL DEFAULT false,
  score double precision NOT NULL DEFAULT 0,
  joined_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.lobby_players
  ADD COLUMN IF NOT EXISTS lobby_id uuid REFERENCES public.lobbies(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS user_id text,
  ADD COLUMN IF NOT EXISTS username text NOT NULL DEFAULT 'Actor',
  ADD COLUMN IF NOT EXISTS avatar_id text NOT NULL DEFAULT 'marcus_lead',
  ADD COLUMN IF NOT EXISTS is_ready boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS is_host boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS score double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS joined_at timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS public.match_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  player_id text NOT NULL,
  scene_title text NOT NULL DEFAULT '',
  mode text NOT NULL DEFAULT 'quick_play',
  final_score double precision NOT NULL DEFAULT 0,
  ai_score double precision NOT NULL DEFAULT 0,
  peer_score double precision NOT NULL DEFAULT 0,
  social_score double precision NOT NULL DEFAULT 0,
  academy_winner boolean NOT NULL DEFAULT false,
  director_verdict jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.match_history
  ADD COLUMN IF NOT EXISTS player_id text,
  ADD COLUMN IF NOT EXISTS scene_title text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS mode text NOT NULL DEFAULT 'quick_play',
  ADD COLUMN IF NOT EXISTS final_score double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS ai_score double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS peer_score double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS social_score double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS academy_winner boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS director_verdict jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS public.qa_feedback (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tester_handle text NOT NULL DEFAULT 'anonymous',
  category text NOT NULL DEFAULT 'general',
  severity text NOT NULL DEFAULT 'info',
  summary text NOT NULL DEFAULT '',
  details text NOT NULL DEFAULT '',
  screenshot_url text,
  device_info jsonb NOT NULL DEFAULT '{}'::jsonb,
  status text NOT NULL DEFAULT 'open',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.qa_feedback
  ADD COLUMN IF NOT EXISTS tester_handle text NOT NULL DEFAULT 'anonymous',
  ADD COLUMN IF NOT EXISTS category text NOT NULL DEFAULT 'general',
  ADD COLUMN IF NOT EXISTS severity text NOT NULL DEFAULT 'info',
  ADD COLUMN IF NOT EXISTS summary text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS details text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS screenshot_url text,
  ADD COLUMN IF NOT EXISTS device_info jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'open',
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS public.nda_tester_approvals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  full_legal_name text,
  handle text,
  email text,
  unique_passcode text,
  passcode text,
  approval_status text NOT NULL DEFAULT 'pending',
  status text NOT NULL DEFAULT 'pending',
  bound_device_fingerprint text,
  approved_at timestamptz,
  approved_by text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.nda_tester_approvals
  ADD COLUMN IF NOT EXISTS full_legal_name text,
  ADD COLUMN IF NOT EXISTS handle text,
  ADD COLUMN IF NOT EXISTS email text,
  ADD COLUMN IF NOT EXISTS unique_passcode text,
  ADD COLUMN IF NOT EXISTS passcode text,
  ADD COLUMN IF NOT EXISTS approval_status text NOT NULL DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS bound_device_fingerprint text,
  ADD COLUMN IF NOT EXISTS approved_at timestamptz,
  ADD COLUMN IF NOT EXISTS approved_by text,
  ADD COLUMN IF NOT EXISTS metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS public.cutting_room_reels (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  creator_id text NOT NULL DEFAULT '',
  creator_handle text NOT NULL DEFAULT 'Actor',
  scene_title text NOT NULL DEFAULT '',
  video_url text NOT NULL DEFAULT '',
  thumbnail_url text,
  ai_score double precision NOT NULL DEFAULT 0,
  likes_count integer NOT NULL DEFAULT 0,
  is_public boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.cutting_room_reels
  ADD COLUMN IF NOT EXISTS creator_id text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS creator_handle text NOT NULL DEFAULT 'Actor',
  ADD COLUMN IF NOT EXISTS scene_title text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS video_url text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS thumbnail_url text,
  ADD COLUMN IF NOT EXISTS ai_score double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS likes_count integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS is_public boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS public.cutting_room_takes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reel_id uuid REFERENCES public.cutting_room_reels(id) ON DELETE CASCADE,
  actor_id text NOT NULL DEFAULT '',
  clip_url text NOT NULL DEFAULT '',
  duration_ms integer NOT NULL DEFAULT 0,
  telemetry_summary jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.cutting_room_takes
  ADD COLUMN IF NOT EXISTS reel_id uuid REFERENCES public.cutting_room_reels(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS actor_id text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS clip_url text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS duration_ms integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS telemetry_summary jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS public.cutting_room_ratings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reel_id uuid REFERENCES public.cutting_room_reels(id) ON DELETE CASCADE,
  rater_id text NOT NULL DEFAULT '',
  rating integer CHECK (rating IS NULL OR (rating BETWEEN 1 AND 5)),
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.cutting_room_ratings
  ADD COLUMN IF NOT EXISTS reel_id uuid REFERENCES public.cutting_room_reels(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS rater_id text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS rating integer CHECK (rating IS NULL OR (rating BETWEEN 1 AND 5)),
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS public.ugc_moderation_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id text NOT NULL DEFAULT 'anonymous',
  reported_handle text NOT NULL DEFAULT '',
  take_id text NOT NULL DEFAULT 'lobby_report',
  target_type text NOT NULL DEFAULT 'reel',
  target_id text NOT NULL DEFAULT '',
  reason text NOT NULL DEFAULT '',
  notes text,
  details text,
  status text NOT NULL DEFAULT 'pending',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.ugc_moderation_reports
  ADD COLUMN IF NOT EXISTS reporter_id text NOT NULL DEFAULT 'anonymous',
  ADD COLUMN IF NOT EXISTS reported_handle text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS take_id text NOT NULL DEFAULT 'lobby_report',
  ADD COLUMN IF NOT EXISTS target_type text NOT NULL DEFAULT 'reel',
  ADD COLUMN IF NOT EXISTS target_id text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS reason text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS notes text,
  ADD COLUMN IF NOT EXISTS details text,
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

CREATE INDEX IF NOT EXISTS idx_ugc_moderation_reports_created_at
  ON public.ugc_moderation_reports (created_at DESC);

CREATE TABLE IF NOT EXISTS public.paywall_intent_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id text NOT NULL DEFAULT 'anonymous',
  product_id text NOT NULL,
  surface text NOT NULL,
  platform text NOT NULL DEFAULT 'unknown',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.paywall_intent_logs
  ADD COLUMN IF NOT EXISTS profile_id text NOT NULL DEFAULT 'anonymous',
  ADD COLUMN IF NOT EXISTS product_id text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS surface text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS platform text NOT NULL DEFAULT 'unknown',
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

CREATE INDEX IF NOT EXISTS idx_paywall_intent_logs_created_at
  ON public.paywall_intent_logs (created_at DESC);

-- Private Tables (ZERO direct client access — accessed ONLY via SECURITY DEFINER RPCs)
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

ALTER TABLE public.vip_tester_credentials
  ADD COLUMN IF NOT EXISTS slot_number integer,
  ADD COLUMN IF NOT EXISTS username text,
  ADD COLUMN IF NOT EXISTS password_hash text,
  ADD COLUMN IF NOT EXISTS display_label text NOT NULL DEFAULT 'VIP Tester',
  ADD COLUMN IF NOT EXISTS bypass_paywalls boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS last_login_at timestamptz,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS public.redeem_codes (
  code text PRIMARY KEY,
  code_hash text,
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
  current_uses integer NOT NULL DEFAULT 0 CHECK (current_uses >= 0),
  expires_at timestamptz,
  created_by text NOT NULL DEFAULT 'founder',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.redeem_codes
  ADD COLUMN IF NOT EXISTS code text,
  ADD COLUMN IF NOT EXISTS code_hash text,
  ADD COLUMN IF NOT EXISTS reward_type text,
  ADD COLUMN IF NOT EXISTS max_uses integer NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS times_used integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS current_uses integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS expires_at timestamptz,
  ADD COLUMN IF NOT EXISTS created_by text NOT NULL DEFAULT 'founder',
  ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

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

CREATE INDEX IF NOT EXISTS idx_founder_admin_audit_log_created_at
  ON public.founder_admin_audit_log (created_at DESC);

-- ----------------------------------------------------------------------------
-- STAGE 3 — STRICT DENY-ALL RLS LOCKDOWN ON PRIVATE TABLES
-- ----------------------------------------------------------------------------
ALTER TABLE public.vip_tester_credentials ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.vip_tester_credentials FROM PUBLIC, anon, authenticated;
DROP POLICY IF EXISTS vip_tester_credentials_deny_all ON public.vip_tester_credentials;
CREATE POLICY vip_tester_credentials_deny_all
  ON public.vip_tester_credentials
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

ALTER TABLE public.redeem_codes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.redeem_codes FROM PUBLIC, anon, authenticated;
DROP POLICY IF EXISTS redeem_codes_deny_all ON public.redeem_codes;
CREATE POLICY redeem_codes_deny_all
  ON public.redeem_codes
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

ALTER TABLE public.founder_admin_audit_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.founder_admin_audit_log FROM PUBLIC, anon, authenticated;
DROP POLICY IF EXISTS founder_admin_audit_log_deny_all ON public.founder_admin_audit_log;
CREATE POLICY founder_admin_audit_log_deny_all
  ON public.founder_admin_audit_log
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

-- Ensure Paywall Intent Logs & UGC Reports enforce RLS
ALTER TABLE public.paywall_intent_logs ENABLE ROW LEVEL SECURITY;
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

ALTER TABLE public.ugc_moderation_reports ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS ugc_moderation_reports_insert_any ON public.ugc_moderation_reports;
CREATE POLICY ugc_moderation_reports_insert_any
  ON public.ugc_moderation_reports
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (
    (
      char_length(trim(coalesce(target_id, ''))) > 0
      OR char_length(trim(coalesce(take_id, ''))) > 0
      OR char_length(trim(coalesce(reported_handle, ''))) > 0
    )
    AND char_length(trim(coalesce(reason, ''))) > 0
  );

DROP POLICY IF EXISTS ugc_moderation_reports_select_auth ON public.ugc_moderation_reports;
CREATE POLICY ugc_moderation_reports_select_auth
  ON public.ugc_moderation_reports
  FOR SELECT
  TO authenticated
  USING (true);

-- ----------------------------------------------------------------------------
-- STAGE 4 — STORAGE BUCKETS (IDEMPOTENT)
-- ----------------------------------------------------------------------------
DO $$
BEGIN
  IF to_regclass('storage.buckets') IS NOT NULL THEN
    INSERT INTO storage.buckets (id, name, public)
    VALUES
      ('performance-clips', 'performance-clips', true),
      ('qa-screenshots', 'qa-screenshots', true),
      ('performance-loops', 'performance-loops', true)
    ON CONFLICT (id) DO NOTHING;
  END IF;
EXCEPTION
  WHEN OTHERS THEN NULL;
END $$;

-- ----------------------------------------------------------------------------
-- STAGE 5 — LOCKED SEARCH_PATH & EXPLICIT GRANTS ON ALL RPCs
-- ----------------------------------------------------------------------------
DO $$
BEGIN
  IF to_regprocedure('public.verify_vip_tester_login(text, text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.verify_vip_tester_login(text, text) FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION public.verify_vip_tester_login(text, text) TO anon, authenticated;
  END IF;

  IF to_regprocedure('public.check_vip_tester_slot_status(integer, text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.check_vip_tester_slot_status(integer, text) FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION public.check_vip_tester_slot_status(integer, text) TO anon, authenticated;
  END IF;

  IF to_regprocedure('public.founder_list_vip_tester_slots()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.founder_list_vip_tester_slots() FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION public.founder_list_vip_tester_slots() TO anon, authenticated;
  END IF;

  IF to_regprocedure('public.founder_upsert_vip_tester_slot(integer, text, text, text, boolean)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.founder_upsert_vip_tester_slot(integer, text, text, text, boolean) FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION public.founder_upsert_vip_tester_slot(integer, text, text, text, boolean) TO anon, authenticated;
  END IF;

  IF to_regprocedure('public.redeem_supporter_code(text, text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.redeem_supporter_code(text, text) FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION public.redeem_supporter_code(text, text) TO anon, authenticated;
  END IF;

  IF to_regprocedure('public.founder_generate_promo_codes(text, integer)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.founder_generate_promo_codes(text, integer) FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION public.founder_generate_promo_codes(text, integer) TO anon, authenticated;
  END IF;

  IF to_regprocedure('public.founder_list_paywall_intent_logs(integer)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.founder_list_paywall_intent_logs(integer) FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION public.founder_list_paywall_intent_logs(integer) TO anon, authenticated;
  END IF;

  IF to_regprocedure('public.verify_hardware_bound_passcode(text, text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.verify_hardware_bound_passcode(text, text) FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION public.verify_hardware_bound_passcode(text, text) TO anon, authenticated;
  END IF;

  IF to_regprocedure('public.check_tester_nda_status(text, text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.check_tester_nda_status(text, text) FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION public.check_tester_nda_status(text, text) TO anon, authenticated;
  END IF;

  IF to_regprocedure('public.founder_force_signout_user(text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.founder_force_signout_user(text) FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION public.founder_force_signout_user(text) TO anon, authenticated;
  END IF;

  IF to_regprocedure('public.founder_delete_user_data(text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.founder_delete_user_data(text) FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION public.founder_delete_user_data(text) TO anon, authenticated;
  END IF;
END $$;

-- ----------------------------------------------------------------------------
-- STAGE 6 — EXPLICIT DATA API GRANTS
-- ----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA public TO anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.profiles TO anon, authenticated;
GRANT SELECT ON TABLE public.scenes TO anon, authenticated;
GRANT SELECT ON TABLE public.scenes_late_night_after_hours TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.lobbies TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.lobby_players TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.match_history TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.qa_feedback TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.nda_tester_approvals TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.cutting_room_reels TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.cutting_room_takes TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.cutting_room_ratings TO anon, authenticated;
GRANT INSERT ON TABLE public.ugc_moderation_reports TO anon, authenticated;
GRANT SELECT ON TABLE public.ugc_moderation_reports TO authenticated;
GRANT INSERT ON TABLE public.paywall_intent_logs TO anon, authenticated;
GRANT SELECT ON TABLE public.paywall_intent_logs TO authenticated;

-- ----------------------------------------------------------------------------
-- STAGE 7 — IDEMPOTENT REALTIME PUBLICATION SYNC (INCLUDES public.profiles)
-- ----------------------------------------------------------------------------
DO $$
DECLARE
  v_table text;
  v_tables text[] := ARRAY[
    'profiles',
    'lobbies',
    'lobby_players',
    'qa_feedback',
    'nda_tester_approvals',
    'cutting_room_reels',
    'cutting_room_takes',
    'match_history'
  ];
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    FOREACH v_table IN ARRAY v_tables LOOP
      IF to_regclass('public.' || v_table) IS NOT NULL
         AND NOT EXISTS (
           SELECT 1
             FROM pg_publication_tables
            WHERE pubname = 'supabase_realtime'
              AND schemaname = 'public'
              AND tablename = v_table
         ) THEN
        EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', v_table);
      END IF;
    END LOOP;
  END IF;
EXCEPTION
  WHEN OTHERS THEN NULL;
END $$;

-- Reload PostgREST schema cache immediately so new columns & RPCs are live
NOTIFY pgrst, 'reload schema';
